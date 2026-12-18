#!/usr/bin/env python
"""Local pre-commit hook. Run the lightweight CI checks on the Git index."""
import importlib.util
import os
from pathlib import Path
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory


def godot_check(engine, root, *args, marker=None):
    # Godot can exit successfully after a script error or a failed assertion.
    result = subprocess.run(
        [engine, "--headless", *args], cwd=root, timeout=90,
        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace",
    )
    if result.returncode or "ERROR:" in result.stdout or (marker and marker not in result.stdout):
        print(result.stdout, file=sys.stderr)
        raise RuntimeError(f"Godot check failed: {' '.join(args)}")


def load_review_gate(root):
    """The gate as last committed, so a staged edit cannot judge its own change."""
    committed = subprocess.run(["git", "show", "HEAD:tools/review_gate.py"], capture_output=True, timeout=30)
    source = root / "tools" / "review_gate.py"
    if committed.returncode == 0:
        source = root / ".review_gate_head.py"
        source.write_bytes(committed.stdout)
    spec = importlib.util.spec_from_file_location("review_gate_head", source)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def main():
    common = Path(subprocess.check_output(
        ["git", "rev-parse", "--git-common-dir"], text=True
    ).strip()).resolve()
    linter = common / "guard-lint" / ("Scripts/gdlint.exe" if os.name == "nt" else "bin/gdlint")
    engine = os.environ.get("GODOT_BIN") or shutil.which("godot")
    if not engine and os.name == "nt":
        engine = Path(os.environ["ProgramFiles"]) / "Godot_v4.8-stable_win64.exe/Godot_v4.8-stable_win64_console.exe"
    if not engine or not Path(engine).is_file():
        raise RuntimeError("Set GODOT_BIN to the Godot 4.8 executable path.")
    if not linter.is_file():
        raise RuntimeError("Install gdtoolkit in .git/guard-lint as described in README.md.")

    with TemporaryDirectory(prefix="garden-guard-") as directory:
        root = Path(directory)
        subprocess.run(["git", "checkout-index", "--all", f"--prefix={root.as_posix()}/"], check=True)
        # Use the staged verifier, so a change to it is tested by itself.
        sys.path.insert(0, str(root / "tools"))
        import verify_code  # pylint: disable=import-outside-toplevel
        review_gate = load_review_gate(root)
        if review_gate.applies():
            # Checked against the real repository and the index git is committing.
            print("Pre-commit: review gate for Claude Code", flush=True)
            reason = review_gate.problem()
            if reason:
                print(reason, file=sys.stderr)
                raise RuntimeError("the staged code has not been reviewed")
        print("Pre-commit: secrets, security, references and loops", flush=True)
        findings = verify_code.static_findings(root)
        if findings:
            verify_code.report(findings)
            raise RuntimeError("code verification found problems")
        scripts = sorted(root.rglob("*.gd"))
        print("Pre-commit: GDScript lint", flush=True)
        subprocess.run([linter, "scripts", "tests"], cwd=root, check=True)
        print(f"Pre-commit: importing and checking {len(scripts)} scripts", flush=True)
        godot_check(engine, root, "--import")
        for script in scripts:
            godot_check(engine, root, "--check-only", "--script", script.relative_to(root).as_posix())
        print("Pre-commit: Python and Godot unit tests", flush=True)
        subprocess.run([sys.executable, "-m", "unittest", "discover", "-s", "tools",
                        "-p", "test_*.py"], cwd=root, check=True)
        godot_check(engine, root, "--quit-after", "10", "--script", "tests/test_progress.gd",
                    marker="UNIT_TESTS_PASSED")
        # Last, because it switches the copy to strict typing.
        print("Pre-commit: no new untyped GDScript calls", flush=True)
        problems = verify_code.run_strict(str(engine), root, root, in_place=True)
        if problems:
            print("\n".join(problems), file=sys.stderr)
            raise RuntimeError("new untyped GDScript calls")
        print("Pre-commit checks passed.")


if __name__ == "__main__":
    try:
        main()
    except (OSError, RuntimeError, subprocess.SubprocessError) as error:
        sys.exit(f"Commit blocked: {error}")
