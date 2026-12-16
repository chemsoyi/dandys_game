"""Print the next release version, or an empty line for a non-release push."""
import re
import subprocess
import sys

TAG = re.compile(r"v(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)")
HEADER = re.compile(r"([a-z]+)(?:\([^\n()]+\))?(!)?: \S")


def git(*args):
    return subprocess.check_output(["git", *args], encoding="utf-8", errors="replace")


def bump(message):
    match = HEADER.match(message)
    if not match:
        return 0
    if match[2] or re.search(r"^BREAKING[ -]CHANGE: \S", message, re.M):
        return 3
    return {"feat": 2, "fix": 1}.get(match[1], 0)


def next_version(ref="HEAD", requested=""):
    tags = git("tag", "--merged", ref, "--list", "v*").splitlines()
    versions = {tuple(map(int, m.groups())): tag for tag in tags if (m := TAG.fullmatch(tag))}
    current = max(versions, default=(0, 0, 0))
    if requested:
        tag = "v" + requested.removeprefix("v")
        match = TAG.fullmatch(tag)
        if not match or not tag.isascii():
            raise ValueError("Enter a stable version such as 0.1.0 or v0.1.0")
        if tuple(map(int, match.groups())) <= current:
            raise ValueError(f"Version must exceed {'.'.join(map(str, current))}")
        if git("tag", "--list", tag).strip():
            raise ValueError(f"Tag {tag} already exists")
        return tag[1:]
    history = f"{versions[current]}..{ref}" if versions else ref
    messages = git("log", "-z", "--format=%B", history).split("\0")
    level = max(map(bump, messages))
    if not level:
        return ""
    major, minor, patch = current
    if level == 3:
        return f"{major + 1}.0.0"
    if level == 2:
        return f"{major}.{minor + 1}.0"
    return f"{major}.{minor}.{patch + 1}"


if __name__ == "__main__":
    try:
        print(next_version(requested=sys.argv[1] if len(sys.argv) > 1 else ""))
    except ValueError as error:
        sys.exit(str(error))
