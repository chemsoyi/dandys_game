import unittest
from subprocess import CompletedProcess
from unittest.mock import patch

from pre_commit import godot_check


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
