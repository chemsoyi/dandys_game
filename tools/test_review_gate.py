import os
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory
import unittest
import unittest.mock

import review_gate as gate


def run(cwd, *args, env=None):
    subprocess.run(["git", *args], cwd=cwd, check=True, capture_output=True, timeout=60, env=env)


class AppliesTests(unittest.TestCase):
    def test_only_claude_code_sessions_are_gated(self):
        self.assertTrue(gate.applies({"CLAUDECODE": "1"}))
        self.assertFalse(gate.applies({}))
        self.assertFalse(gate.applies({"CLAUDECODE": "0"}))


class GateTests(unittest.TestCase):
    def setUp(self):
        # A git hook exports GIT_DIR, GIT_INDEX_FILE and more; keep them off the temporary repo.
        clean = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
        self.env = unittest.mock.patch.dict(os.environ, clean, clear=True)
        self.env.start()
        self.temp = TemporaryDirectory()
        self.repo = self.temp.name
        run(self.repo, "init", "-q")
        run(self.repo, "config", "user.email", "test@example.invalid")
        run(self.repo, "config", "user.name", "test")
        Path(self.repo, "docs", "reviews").mkdir(parents=True)
        Path(self.repo, "tools").mkdir()

    def tearDown(self):
        self.temp.cleanup()
        self.env.stop()

    def stage(self, name, text, env=None):
        Path(self.repo, name).write_text(text, encoding="utf-8")
        run(self.repo, "add", name, env=env)

    def test_code_is_blocked_until_approved(self):
        self.stage("game.gd", "extends Node\n")
        reason = gate.problem(self.repo)
        self.assertIn("/code-review", reason)
        self.assertIn("/security-review", reason)
        gate.approve(self.repo)
        self.assertIsNone(gate.problem(self.repo))

    def test_changing_the_staged_code_needs_a_new_review(self):
        self.stage("game.gd", "extends Node\n")
        gate.approve(self.repo)
        self.stage("game.gd", "extends Node2D\n")
        self.assertIsNotNone(gate.problem(self.repo))

    def test_a_subdirectory_sees_the_whole_repository(self):
        self.stage("game.gd", "extends Node\n")
        subdir = str(Path(self.repo, "tools"))
        self.assertIsNotNone(gate.problem(subdir))
        gate.approve(subdir)
        self.assertIsNone(gate.problem(self.repo))

    def test_markdown_and_reports_pass_but_code_in_docs_does_not(self):
        self.stage("README.md", "# hi\n")
        self.stage("docs/reviews/state.json", "{}\n")
        self.assertIsNone(gate.problem(self.repo))
        self.stage("docs/build.sh", "echo hi\n")
        self.assertIsNotNone(gate.problem(self.repo))

    def test_code_hidden_among_reports_is_reviewed(self):
        self.stage("docs/reviews/run.py", "print(1)\n")
        self.assertIsNotNone(gate.problem(self.repo))

    def test_an_external_diff_tool_cannot_hide_changes(self):
        self.stage("game.gd", "extends Node\n")
        with unittest.mock.patch.dict(os.environ, {"GIT_EXTERNAL_DIFF": "true"}):
            self.assertIsNotNone(gate.fingerprint(self.repo))

    def test_another_index_is_checked_on_its_own(self):
        # `git commit -a` and file arguments give the hook a different GIT_INDEX_FILE.
        self.stage("game.gd", "extends Node\n")
        gate.approve(self.repo)
        alt = {**os.environ, "GIT_INDEX_FILE": str(Path(self.repo, ".git", "alt-index"))}
        self.stage("other.gd", "extends Node2D\n", env=alt)
        with unittest.mock.patch.dict(os.environ, alt):
            self.assertIsNotNone(gate.problem(self.repo))
        self.assertIsNone(gate.problem(self.repo))

    def test_a_real_commit_through_the_hook_path(self):
        self.stage("game.gd", "extends Node\n")
        gate.approve(self.repo)
        run(self.repo, "commit", "-q", "-m", "reviewed")
        self.assertIsNone(gate.problem(self.repo))


if __name__ == "__main__":
    unittest.main()
