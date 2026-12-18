#!/usr/bin/env python
"""Review gate: Claude Code may not commit code until /code-review and /security-review ran.

The git pre-commit hook (tools/pre_commit.py) calls `problem()` when the
commit comes from a Claude Code shell (CLAUDECODE=1). It takes a fingerprint
of exactly what git is about to commit, using the index git gives the hook,
so `git commit -a`, file arguments and other indexes are all covered. The
commit goes ahead only if that fingerprint was approved, which Claude does
after both reviews with:

    python tools/review_gate.py approve

Any later change to the staged code changes the fingerprint, so the fixed
version is reviewed again. Commits of only Markdown files or judge reports in
docs/reviews/ pass freely. Commits made outside Claude Code are not affected.
The approval lives in .git and is never committed. The hook runs the gate from
the last commit, so a staged edit of this file cannot switch it off.

This is a guard rail for an agent that follows the rules, not a sandbox:
`approve` trusts that the reviews ran, `--no-verify` or an unset CLAUDECODE
skips the hook, and merges, cherry-picks and rebases do not run it.
"""
import hashlib
import os
from pathlib import Path
import subprocess
import sys

NOT_CODE = (":(top,exclude,glob)**/*.md", ":(top,exclude,glob)docs/reviews/**/*.json",
            ":(top,exclude,glob)docs/reviews/**/*.toml")
GIT_TIMEOUT = 30
MARKER = "claude-review-approved"
HOW_TO = ("Before committing:\n"
          "1. Run /code-review and /security-review on the staged changes.\n"
          "2. Fix the real findings, re-stage, and review again if the fixes were substantial.\n"
          "3. Stage with `git add`, run `python tools/review_gate.py approve`, then commit with a plain\n"
          "   `git commit` (no -a and no file names, so the commit matches what was approved).\n"
          "Tell the user what the reviews found and what was fixed.")


def applies(env=None):
    """The gate is for Claude Code sessions only."""
    return (os.environ if env is None else env).get("CLAUDECODE") == "1"


def git(*args, cwd=None):
    return subprocess.run(["git", *args], cwd=cwd, capture_output=True, timeout=GIT_TIMEOUT,
                          check=True).stdout


def fingerprint(cwd=None):
    """SHA-256 of the staged code diff of the whole repository, or None when no code is staged.

    Git's own environment (such as GIT_INDEX_FILE inside a hook) decides which index is read.
    """
    diff = git("diff", "--cached", "--binary", "--no-color", "--no-ext-diff", "--no-textconv", "--no-renames",
               "--full-index", "--", ":(top)", *NOT_CODE, cwd=cwd)
    return hashlib.sha256(diff).hexdigest() if diff.strip() else None


def marker_path(cwd=None):
    common = git("rev-parse", "--path-format=absolute", "--git-common-dir", cwd=cwd)
    return Path(common.decode("utf-8", "replace").strip()) / MARKER


def problem(cwd=None):
    """Why this commit may not go ahead, or None."""
    current = fingerprint(cwd)
    if current is None:
        return None
    marker = marker_path(cwd)
    if marker.is_file() and marker.read_text(encoding="utf-8").strip() == current:
        return None
    return "Review gate: the code in this commit has not been reviewed.\n" + HOW_TO


def approve(cwd=None):
    current = fingerprint(cwd)
    if current is None:
        print("No staged code changes; nothing to approve.")
        return 0
    marker_path(cwd).write_text(current + "\n", encoding="utf-8")
    print(f"Approved the staged code changes ({current[:12]}) for commit.")
    return 0


def main(argv=None):
    args = sys.argv[1:] if argv is None else argv
    if args == ["hook"]:
        return 0  # an older Claude Code hook setup; the git pre-commit hook does the checking now
    if args == ["approve"]:
        return approve()
    if args == ["check"]:
        reason = problem()
        print(reason or "The staged code changes are approved (or there are none).")
        return 1 if reason else 0
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main())
