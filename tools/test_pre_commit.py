import unittest
from subprocess import CompletedProcess
from unittest.mock import patch

from pathlib import Path
from tempfile import TemporaryDirectory

from pre_commit import godot_check, load_review_gate


class GodotCheckTests(unittest.TestCase):
    @patch("pre_commit.subprocess.run")
    def test_fails_on_script_error_even_with_zero_exit(self, run):
        run.return_value = CompletedProcess([], 0, "SCRIPT ERROR: Parse Error")
        with patch("sys.stderr"), self.assertRaises(RuntimeError):
            godot_check("godot", ".", "--check-only")

    @patch("pre_commit.subprocess.run")
    def test_requires_unit_test_completion(self, run):
        run.return_value = CompletedProcess([], 0, "Godot Engine")
        with patch("sys.stderr"), self.assertRaises(RuntimeError):
            godot_check("godot", ".", marker="UNIT_TESTS_PASSED")


class ReviewGateLoadTests(unittest.TestCase):
    @patch("pre_commit.subprocess.run")
    def test_runs_the_committed_gate_not_the_staged_one(self, run):
        run.return_value = CompletedProcess([], 0, b"def applies():\n    return 'head'\n")
        with TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "tools").mkdir()
            (root / "tools" / "review_gate.py").write_text("def applies():\n    return 'staged'\n")
            self.assertEqual(load_review_gate(root).applies(), "head")

    @patch("pre_commit.subprocess.run")
    def test_falls_back_to_the_staged_gate_before_it_is_committed(self, run):
        run.return_value = CompletedProcess([], 128, b"")
        with TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "tools").mkdir()
            (root / "tools" / "review_gate.py").write_text("def applies():\n    return 'staged'\n")
            self.assertEqual(load_review_gate(root).applies(), "staged")
