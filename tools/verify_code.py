#!/usr/bin/env python
"""Code verification run before every commit and in CI.

Four groups of checks, all on the files Git tracks:

* secrets     - API keys, tokens, private keys and credential files
* security    - risky calls in Python, GDScript and GitHub workflows
* references  - "hallucinated" tools: imports, res:// paths and tool paths
                that do not exist, plus a ratchet on untyped GDScript calls
* loops       - `while` loops that can never end, and network calls with no
                timeout

A finding on a line can be accepted on purpose by putting
`verify: allow <reason>` in a comment on that line or the line above it.

Usage:
    python tools/verify_code.py                  static checks on this repo
    python tools/verify_code.py --strict         also the GDScript ratchet
    python tools/verify_code.py --update-baseline   record the ratchet counts
"""
import argparse
import ast
import importlib.util
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory

ALLOW = re.compile(r"verify:\s*allow", re.IGNORECASE)
BASELINE = Path("tools/strict_baseline.json")
SKIP_DIRS = {".git", ".godot", "__pycache__", "node_modules", "build"}
MAX_BYTES = 1_000_000

# --- secrets ---------------------------------------------------------------

SECRET_PATTERNS = [
    ("OpenAI or Anthropic API key", re.compile(r"\bsk-(?:ant-|proj-|svcacct-|admin-)?[A-Za-z0-9_-]{20,}")),
    ("GitHub token", re.compile(r"\b(?:gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{30,})")),
    ("AWS access key", re.compile(r"\b(?:AKIA|ASIA)[0-9A-Z]{16}\b")),
    ("Google API key", re.compile(r"\bAIza[0-9A-Za-z_-]{35}\b")),
    ("Slack token", re.compile(r"\bxox[abprs]-[A-Za-z0-9-]{10,}")),
    ("private key", re.compile(r"-----BEGIN [A-Z ]*PRIVATE KEY-----")),
]
ASSIGNED_SECRET = re.compile(
    r"(?i)[\w-]*(?:api[_-]?key|secret|token|passw(?:or)?d)[\w-]*[\"']?\s*[:=]\s*[\"']([^\"'\s]{12,})[\"']")
PLACEHOLDER = re.compile(r"(?i)\$\{|\{\{|<|your|example|xxxx|changeme|dummy|fake|placeholder")
SECRET_FILES = re.compile(
    r"(?i)^(?:\.env(?:\.(?!example$|sample$|template$).+)?|.*\.(?:pem|key|p12|pfx|keystore|jks)"
    r"|credentials.*\.json|settings\.local\.json|id_(?:rsa|dsa|ecdsa|ed25519))$")


def scan_secrets(path, text):
    findings = []
    if SECRET_FILES.match(Path(path).name):
        findings.append((path, 0, "secret", "file type that usually holds credentials; keep it out of Git"))
    for number, line in enumerate(text.splitlines(), 1):
        for name, pattern in SECRET_PATTERNS:
            if pattern.search(line):
                findings.append((path, number, "secret", f"looks like a {name}"))
        match = ASSIGNED_SECRET.search(line)
        if match and _looks_secret(match.group(1)):
            findings.append((path, number, "secret", "a key, token or password is written into the code"))
    return findings


def _looks_secret(value):
    if PLACEHOLDER.search(value) or re.fullmatch(r"[A-Z0-9_]+", value) or len(set(value)) < 5:
        return False
    return bool(re.search(r"[A-Za-z]", value) and re.search(r"\d", value))


# --- security --------------------------------------------------------------

PY_RISKY = {
    "eval": "eval() runs arbitrary code",
    "exec": "exec() runs arbitrary code",
    "os.system": "os.system() runs a shell; use subprocess with a list",
    "os.popen": "os.popen() runs a shell; use subprocess with a list",
    "pickle.load": "pickle can run code from the file it loads",
    "pickle.loads": "pickle can run code from the data it loads",
    "marshal.loads": "marshal data is not safe to load from outside",
    "tempfile.mktemp": "tempfile.mktemp() is racy; use mkstemp or TemporaryDirectory",
}
PY_NETWORK = {"urlopen", "request.urlopen", "urllib.request.urlopen", "requests.get", "requests.post",
              "requests.put", "requests.delete", "requests.patch", "requests.request", "httpx.get", "httpx.post"}
GD_RISKY = [
    (re.compile(r"\bOS\.(?:execute|execute_with_pipe|create_process|create_instance|shell_open)\s*\("),
     "starts another program or opens a URL"),
    (re.compile(r"\bExpression\.new\s*\("), "Expression runs code built from text"),
    (re.compile(r"\bJavaScriptBridge\.eval\s*\("), "runs JavaScript in the browser"),
    (re.compile(r"\b(?:str_to_var|bytes_to_var_with_objects)\s*\("), "can create objects from outside data"),
    (re.compile(r"\bget_var\s*\(\s*true"), "can create objects from outside data"),
]
WORKFLOW_RISKY = [
    (re.compile(r"^\s*pull_request_target\s*:"), "pull_request_target runs fork code with repository secrets"),
    (re.compile(r"permissions\s*:\s*write-all"), "write-all permissions; grant only what the job needs"),
]


def call_name(node):
    func = node.func
    parts = []
    while isinstance(func, ast.Attribute):
        parts.append(func.attr)
        func = func.value
    if isinstance(func, ast.Name):
        parts.append(func.id)
    return ".".join(reversed(parts))


def _keyword(node, name):
    return next((k.value for k in node.keywords if k.arg == name), None)


def scan_python_security(path, tree):
    findings = []
    for node in ast.walk(tree):
        if not isinstance(node, ast.Call):
            continue
        name = call_name(node)
        if name in PY_RISKY:
            findings.append((path, node.lineno, "security", PY_RISKY[name]))
        shell = _keyword(node, "shell")
        if name.startswith("subprocess.") and isinstance(shell, ast.Constant) and shell.value is True:
            findings.append((path, node.lineno, "security", "subprocess with shell=True; pass a list instead"))
        verify = _keyword(node, "verify")
        if isinstance(verify, ast.Constant) and verify.value is False:
            findings.append((path, node.lineno, "security", "TLS certificate checks are turned off"))
        if name.endswith("yaml.load") and _keyword(node, "Loader") is None:
            findings.append((path, node.lineno, "security", "yaml.load without a safe Loader"))
        if name in PY_NETWORK and _keyword(node, "timeout") is None:
            findings.append((path, node.lineno, "loop", "network call with no timeout can hang forever"))
    return findings


def scan_gdscript_security(path, text):
    findings = []
    for number, line in enumerate(text.splitlines(), 1):
        code = line.split("#", 1)[0]
        for pattern, why in GD_RISKY:
            if pattern.search(code):
                findings.append((path, number, "security", why))
    return findings


def scan_workflow(path, text):
    findings = []
    lines = text.splitlines()
    run_indent = None
    for number, line in enumerate(lines, 1):
        indent = len(line) - len(line.lstrip())
        if run_indent is not None and line.strip() and indent <= run_indent:
            run_indent = None
        for pattern, why in WORKFLOW_RISKY:
            if pattern.search(line):
                findings.append((path, number, "security", why))
        match = re.match(r"^(\s*)(?:-\s*)?run:\s*(.*)$", line)
        script = None
        if match:
            run_indent = len(match.group(1))
            script = match.group(2)
        elif run_indent is not None:
            script = line
        if script and "${{" in script:
            findings.append((path, number, "security",
                             "${{ }} inside a run script can inject shell code; pass it through env:"))
    return findings


# --- infinite loops --------------------------------------------------------

GD_KEYWORDS = {"and", "or", "not", "in", "is", "true", "false", "null", "self", "as"}


def scan_gdscript_loops(path, text):
    findings = []
    lines = text.splitlines()
    for number, line in enumerate(lines, 1):
        match = re.match(r"^(\s*)while\s+(.+?):\s*(?:#.*)?$", line)
        if not match:
            continue
        indent, condition = _indent(line), match.group(2)
        body = []
        for later in lines[number:]:
            if later.strip() and not later.lstrip().startswith("#") and _indent(later) <= indent:
                break
            body.append(later.split("#", 1)[0])
        if not _gd_loop_ends(condition, "\n".join(body)):
            findings.append((path, number, "loop",
                             "while loop never changes its condition and has no break or return"))
    return findings


def _indent(line):
    expanded = line.expandtabs(4)
    return len(expanded) - len(expanded.lstrip())


def _gd_loop_ends(condition, body):
    if re.search(r"\b(?:break|return)\b", body):
        return True
    if re.fullmatch(r"\s*(?:true|1)\s*", condition):
        return False
    if re.search(r"\w\s*\(", condition):
        return True  # depends on a call, so on state the loop cannot see
    names = set(re.findall(r"(?<![.\w])[A-Za-z_]\w*", condition)) - GD_KEYWORDS
    for name in names:
        assigned = rf"\b{name}\b(?:\.\w+|\[[^\]]*\])*\s*(?:[-+*/%]|\*\*|<<|>>|&|\||\^)?=(?!=)"
        mutated = rf"\b{name}\.\w+\s*\("
        if re.search(assigned, body) or re.search(mutated, body):
            return True
    return False


def scan_python_loops(path, tree):
    findings = []
    for node in ast.walk(tree):
        if isinstance(node, ast.While) and not _py_loop_ends(node):
            findings.append((path, node.lineno, "loop",
                             "while loop never changes its condition and has no break, return or raise"))
    return findings


def _py_loop_ends(loop):
    exits = [n for n in _walk_body(loop.body) if isinstance(n, (ast.Return, ast.Raise))]
    exits += [n for n in _walk_body(loop.body, stop_at_loops=True) if isinstance(n, ast.Break)]
    if exits:
        return True
    if isinstance(loop.test, ast.Constant):
        return not loop.test.value
    if any(isinstance(n, ast.Call) for n in ast.walk(loop.test)):
        return True
    names = {n.id for n in ast.walk(loop.test) if isinstance(n, ast.Name)}
    for node in _walk_body(loop.body):
        targets = []
        if isinstance(node, (ast.Assign, ast.AugAssign, ast.AnnAssign, ast.For)):
            targets = node.targets if isinstance(node, ast.Assign) else [node.target]
        elif isinstance(node, ast.Call) and isinstance(node.func, ast.Attribute):
            targets = [node.func.value]
        for target in targets:
            if names & {n.id for n in ast.walk(target) if isinstance(n, ast.Name)}:
                return True
    return False


def _walk_body(body, stop_at_loops=False):
    pending = list(body)
    while pending:
        node = pending.pop()
        yield node
        if isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef, ast.ClassDef, ast.Lambda)):
            continue
        if stop_at_loops and isinstance(node, (ast.For, ast.While, ast.AsyncFor)):
            continue
        pending.extend(ast.iter_child_nodes(node))


# --- references ("hallucinated" tools) -------------------------------------

# Third-party packages this repo really uses, by import name. CI does not
# install all of them, so they are listed here; add a new one on purpose.
KNOWN_PACKAGES = {"__future__", "PIL", "gdtoolkit"}
RES_PATH = re.compile(r"res://([^\"'\s)]*)")
FORMAT_SLOT = re.compile(r"%[-+0-9.]*[sdifv]|\{[^}]*\}")
DOC_PATH = re.compile(
    r"(?<![\w/.-])((?:tools|tests|scripts|config|docs|\.github)/[\w./-]+\."
    r"(?:py|gd|cjs|mjs|js|toml|yml|yaml|json|md|tscn))\b")


def scan_res_paths(root, path, text):
    findings = []
    for number, line in enumerate(text.splitlines(), 1):
        for match in RES_PATH.finditer(line):
            target = FORMAT_SLOT.sub("*", match.group(1))
            if re.match(r"[\"']\s*\+", line[match.end():]):
                target += "*"  # a prefix joined to a name at run time
            if not target or "*" not in target and (root / target).exists():
                continue
            if "*" in target and next(root.glob(target), None):
                continue
            findings.append((path, number, "reference", f"res://{match.group(1)} does not exist"))
    return findings


def scan_doc_paths(root, path, text):
    findings = []
    for number, line in enumerate(text.splitlines(), 1):
        for match in DOC_PATH.finditer(line):
            if not (root / match.group(1)).exists():
                findings.append((path, number, "reference", f"{match.group(1)} does not exist"))
    return findings


def scan_python_imports(root, path, tree):
    findings = []
    folder = (root / path).parent
    optional = set()
    for node in ast.walk(tree):
        if isinstance(node, ast.Try) and any(_catches_import_error(h) for h in node.handlers):
            optional.update(id(n) for b in node.body for n in ast.walk(b))
    local_imports = {}
    for node in ast.walk(tree):
        if id(node) in optional:
            continue
        if isinstance(node, ast.Import):
            for alias in node.names:
                top = alias.name.split(".")[0]
                problem = _module_problem(folder, top)
                if problem:
                    findings.append((path, node.lineno, "reference", problem))
                elif _local_module(folder, top) and "." not in alias.name:
                    local_imports[alias.asname or top] = top
        elif isinstance(node, ast.ImportFrom) and node.module and not node.level:
            top = node.module.split(".")[0]
            problem = _module_problem(folder, top)
            if problem:
                findings.append((path, node.lineno, "reference", problem))
            elif _local_module(folder, top) and "." not in node.module:
                names = _module_names(_local_module(folder, top))
                for alias in node.names:
                    if alias.name != "*" and alias.name not in names:
                        findings.append((path, node.lineno, "reference",
                                         f"{node.module} has no {alias.name}"))
    for node in ast.walk(tree):
        if (isinstance(node, ast.Attribute) and isinstance(node.value, ast.Name)
                and node.value.id in local_imports):
            module = local_imports[node.value.id]
            if node.attr not in _module_names(_local_module(folder, module)):
                findings.append((path, node.lineno, "reference", f"{module} has no {node.attr}"))
    return findings


def _catches_import_error(handler):
    if handler.type is None:
        return True
    names = {getattr(n, "id", getattr(n, "attr", "")) for n in ast.walk(handler.type)}
    return bool(names & {"ImportError", "ModuleNotFoundError"})


def _local_module(folder, name):
    for candidate in (folder / f"{name}.py", folder / name / "__init__.py"):
        if candidate.is_file():
            return candidate
    return None


def _module_problem(folder, name):
    if name in sys.stdlib_module_names or name in KNOWN_PACKAGES or _local_module(folder, name):
        return None
    try:
        if importlib.util.find_spec(name):
            return None
    except (ImportError, ValueError):
        pass
    return f"import {name} cannot be found (not installed, or it does not exist)"


def _module_names(module_path):
    tree = ast.parse(module_path.read_text(encoding="utf-8"))
    names = {"__file__", "__name__", "__doc__"}
    for node in tree.body:
        if isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef, ast.ClassDef)):
            names.add(node.name)
        elif isinstance(node, (ast.Assign, ast.AnnAssign, ast.AugAssign)):
            targets = node.targets if isinstance(node, ast.Assign) else [node.target]
            names.update(n.id for t in targets for n in ast.walk(t) if isinstance(n, ast.Name))
        elif isinstance(node, (ast.Import, ast.ImportFrom)):
            names.update((a.asname or a.name).split(".")[0] for a in node.names)
        elif isinstance(node, (ast.If, ast.Try)):
            for inner in ast.walk(node):
                if isinstance(inner, (ast.FunctionDef, ast.ClassDef)):
                    names.add(inner.name)
                elif isinstance(inner, (ast.Import, ast.ImportFrom)):
                    names.update((a.asname or a.name).split(".")[0] for a in inner.names)
                elif isinstance(inner, ast.Assign):
                    names.update(n.id for t in inner.targets for n in ast.walk(t) if isinstance(n, ast.Name))
    return names


# --- running the static checks ---------------------------------------------

def tracked_files(root):
    if (root / ".git").exists():
        listed = subprocess.check_output(["git", "ls-files", "-z"], cwd=root, timeout=60)
        names = [n for n in listed.decode("utf-8").split("\0") if n]
    else:
        names = [p.relative_to(root).as_posix() for p in root.rglob("*")
                 if p.is_file() and not SKIP_DIRS & set(p.relative_to(root).parts)]
    return sorted(n for n in names if (root / n).is_file())


def read_text(file):
    if file.stat().st_size > MAX_BYTES:
        return None
    data = file.read_bytes()
    if b"\0" in data[:4096]:
        return None
    return data.decode("utf-8", errors="replace")


def scan_file(root, path):
    file = root / path
    text = read_text(file)
    if text is None:
        return scan_secrets(path, "")
    findings = scan_secrets(path, text)
    suffix = file.suffix.lower()
    if suffix == ".py":
        try:
            tree = ast.parse(text)
        except SyntaxError as error:
            return findings + [(path, error.lineno or 0, "reference", f"Python syntax error: {error.msg}")]
        findings += scan_python_security(path, tree)
        findings += scan_python_loops(path, tree)
        findings += scan_python_imports(root, path, tree)
    elif suffix == ".gd":
        findings += scan_gdscript_security(path, text)
        findings += scan_gdscript_loops(path, text)
    if suffix in (".gd", ".tscn", ".tres", ".godot", ".cfg"):
        findings += scan_res_paths(root, path, text)
    if path.startswith(".github/workflows/") and suffix in (".yml", ".yaml"):
        findings += scan_workflow(path, text)
    if (suffix in (".md", ".yml", ".yaml") or path == "tools/pre_commit.py") and not path.startswith("docs/reviews/"):
        findings += scan_doc_paths(root, path, text)
    lines = text.splitlines()
    return [f for f in findings if not _allowed(lines, f[1])]


def _allowed(lines, number):
    nearby = lines[max(number - 2, 0):number] if number else []
    return any(ALLOW.search(line) for line in nearby)


def static_findings(root):
    root = Path(root)
    findings = []
    for path in tracked_files(root):
        findings += scan_file(root, path)
    return findings


# --- strict GDScript ratchet -----------------------------------------------

STRICT_WARNINGS = ("unsafe_method_access", "unsafe_property_access")
STRICT_ERROR = re.compile(r"SCRIPT ERROR: Parse Error: (.*) \(Warning treated as error\.\)")
STRICT_AT = re.compile(r"\(res://([^:]+):(\d+)\)")


def make_strict(project_text):
    keys = "".join(f"gdscript/warnings/{w}=2\n" for w in STRICT_WARNINGS)
    if re.search(r"^\[debug\]\s*$", project_text, re.MULTILINE):
        return re.sub(r"^\[debug\]\s*$\n?", "[debug]\n\n" + keys, project_text, count=1, flags=re.MULTILINE)
    return project_text.rstrip("\n") + "\n\n[debug]\n\n" + keys


def parse_strict(output):
    found = set()
    lines = output.splitlines()
    for index, line in enumerate(lines):
        error = STRICT_ERROR.search(line)
        if error and index + 1 < len(lines):
            at = STRICT_AT.search(lines[index + 1])
            if at:
                found.add((at.group(1), int(at.group(2)), error.group(1)))
    return found


def strict_untyped_calls(engine, root, in_place=False):
    """Count untyped method and property uses per script, Godot's own check."""
    with TemporaryDirectory(prefix="garden-guard-strict-") as directory:
        work = Path(root)
        if not in_place:
            work = Path(directory) / "project"
            shutil.copytree(root, work, ignore=shutil.ignore_patterns(".git", "build", "node_modules"))
        project = work / "project.godot"
        project.write_text(make_strict(project.read_text(encoding="utf-8")), encoding="utf-8")
        subprocess.run([engine, "--headless", "--import"], cwd=work, timeout=300,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        found = set()
        for script in sorted(p.relative_to(work).as_posix() for p in work.rglob("*.gd")
                             if not SKIP_DIRS & set(p.relative_to(work).parts)):
            result = subprocess.run([engine, "--headless", "--check-only", "--script", script], cwd=work,
                                    timeout=90, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                    text=True, errors="replace")
            found |= parse_strict(result.stdout)
    return found


def compare_strict(found, baseline):
    counts = {}
    for path, _line, _message in found:
        counts[path] = counts.get(path, 0) + 1
    problems, notes = [], []
    for path in sorted(set(counts) | set(baseline)):
        now, before = counts.get(path, 0), baseline.get(path, 0)
        if now > before:
            lines = sorted((line, message) for p, line, message in found if p == path)
            detail = "\n".join(f"    {path}:{line}: {message}" for line, message in lines[:30])
            problems.append(f"{path}: untyped calls went from {before} to {now}. Give the value a type "
                            f"so Godot can check the method exists:\n{detail}")
        elif now < before:
            notes.append(f"{path}: untyped calls dropped from {before} to {now}")
    return counts, problems, notes


def find_godot():
    engine = os.environ.get("GODOT_BIN") or shutil.which("godot")
    if not engine and os.name == "nt":
        engine = Path(os.environ["ProgramFiles"]) / "Godot_v4.8-stable_win64.exe/Godot_v4.8-stable_win64_console.exe"
    if not engine or not Path(engine).is_file():
        raise RuntimeError("Set GODOT_BIN to the Godot 4.8 executable path.")
    return str(engine)


def run_strict(engine, root, baseline_root, in_place=False, update=False):
    found = strict_untyped_calls(engine, root, in_place)
    baseline_file = Path(baseline_root) / BASELINE
    baseline = json.loads(baseline_file.read_text(encoding="utf-8")) if baseline_file.is_file() else {}
    counts, problems, notes = compare_strict(found, baseline)
    if update:
        baseline_file.write_text(json.dumps(dict(sorted(counts.items())), indent=2) + "\n", encoding="utf-8")
        print(f"Recorded {sum(counts.values())} untyped calls in {BASELINE.as_posix()}")
        return []
    for note in notes:
        print(f"  {note}. Run tools/verify_code.py --update-baseline to lock that in.")
    return problems


def report(findings):
    for path, line, kind, message in findings:
        print(f"{path}:{line}: [{kind}] {message}", file=sys.stderr)
    if findings:
        print("Fix these, or add `verify: allow <reason>` in a comment on the line if it is intended.",
              file=sys.stderr)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--root", default=Path(__file__).resolve().parent.parent, type=Path)
    parser.add_argument("--strict", action="store_true", help="also run the untyped GDScript ratchet")
    parser.add_argument("--update-baseline", action="store_true", help="record the current ratchet counts")
    args = parser.parse_args(argv)
    findings = static_findings(args.root)
    report(findings)
    problems = []
    if args.strict or args.update_baseline:
        problems = run_strict(find_godot(), args.root, args.root, update=args.update_baseline)
        for problem in problems:
            print(problem, file=sys.stderr)
    if findings or problems:
        return 1
    print("Code verification passed.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
