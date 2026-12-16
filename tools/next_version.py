"""Print the next release version, or an empty line for a non-release push."""
import re
import subprocess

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


def next_version(ref="HEAD"):
    tags = git("tag", "--merged", ref, "--list", "v*").splitlines()
    versions = {tuple(map(int, m.groups())): tag for tag in tags if (m := TAG.fullmatch(tag))}
    current = max(versions, default=(0, 0, 0))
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
    print(next_version())
