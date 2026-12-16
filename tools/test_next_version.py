import unittest
from unittest.mock import patch

from next_version import next_version


class ReleaseTests(unittest.TestCase):
    @patch("next_version.git")
    def test_release_history(self, git):
        for tags, commits, expected in [
            ("", "feat: first game", "0.1.0"),
            ("v1.9.0\nv1.10.2\nv2.0.0-rc", "fix(ui): align", "1.10.3"),
            ("v0.1.1", "fix: typo\0feat(menu): options", "0.2.0"),
            ("v0.1.0", "feat!: new format", "1.0.0"),
            ("v2.1.1", "fix: save\n\nBREAKING CHANGE: reset", "3.0.0"),
            ("v1.0.0", "docs: guide\0chore: tidy\0Merge pull request #5", ""),
            ("v1.0.0", "", ""),
        ]:
            with self.subTest(commits=commits):
                git.side_effect = [tags, commits]
                self.assertEqual(next_version(), expected)
                if expected == "1.10.3":
                    self.assertEqual(git.call_args.args[-1], "v1.10.2..HEAD")
