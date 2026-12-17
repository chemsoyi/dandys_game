from pathlib import Path
import unittest

import ai_optimize as ai
import record_review as rec


class RecordTests(unittest.TestCase):
    def test_scenarios_match_what_the_judge_receives(self):
        self.assertEqual(tuple(rec.SCENARIOS), ai.CLIPS)
        self.assertTrue({shot.split("/")[0] for shot in ai.SHOTS} <= set(rec.SCENARIOS))

    def test_commands(self):
        out = Path("out")
        record, compress = rec.commands("map4", out / "map4.avi", out / "map4", "godot")
        self.assertEqual(record[record.index("--write-movie") + 1], str(out / "map4.avi"))
        self.assertEqual(record[record.index("--fixed-fps") + 1], str(rec.FPS))
        game = record[record.index("--") + 1:]
        for option in ("--autotest=9", "--level=3", "--ui", "--boss", "--seconds=40", f"--shots={out / 'map4'}"):
            self.assertIn(option, game)
        self.assertEqual(compress[-1], str(out / "map4-review.mp4"))
        phone, _ = rec.commands("phone", out / "phone.avi", out / "phone")
        self.assertLess(phone.index("844x390"), phone.index("--"))
        self.assertIn("--touch", phone)
        self.assertFalse(any(arg.startswith("--seconds") for arg in phone))
        # The prompt tells the judge the recording rate.
        self.assertIn(f"{rec.FPS} fps", ai.PROMPT)

    def test_each_guardian_and_map_differs(self):
        picks = [(g, m) for g, m, *_ in rec.SCENARIOS.values()]
        self.assertEqual(len({g for g, _ in picks}), len(picks))


if __name__ == "__main__":
    unittest.main()
