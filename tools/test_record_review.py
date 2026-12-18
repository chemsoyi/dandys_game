from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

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
        for option in ("--autotest=9", "--level=3", "--ui", "--boss", "--review", "--fullsave", "--seconds=50",
                       f"--shots={out / 'map4'}"):
            self.assertIn(option, game)
        self.assertEqual(compress[-1], str(out / "map4-review.mp4"))
        phone, _ = rec.commands("phone", out / "phone.avi", out / "phone")
        self.assertIn("--touch", phone)
        self.assertFalse(any(arg.startswith("--seconds") for arg in phone))
        # The prompt tells the judge the recording rate.
        self.assertIn(f"{rec.FPS} fps", ai.PROMPT)

    def test_phone_window_override_is_temporary(self):
        with tempfile.TemporaryDirectory() as temp, patch.object(rec, "OVERRIDE", Path(temp) / "override.cfg"):
            with rec.window("garden"):
                self.assertFalse(rec.OVERRIDE.exists())
            with self.assertRaises(ValueError), rec.window("phone"):
                self.assertIn("window_width_override=844", rec.OVERRIDE.read_text())
                raise ValueError("recording failed")
            self.assertFalse(rec.OVERRIDE.exists())
            rec.OVERRIDE.write_text("mine")
            with self.assertRaises(RuntimeError), rec.window("phone"):
                pass
            self.assertEqual(rec.OVERRIDE.read_text(), "mine")

    def test_clean_run(self):
        self.assertTrue(rec.clean("AUTOTEST PASS x\nAUTOTEST_DONE\nERROR: 1 resources still in use at exit"))
        self.assertFalse(rec.clean("AUTOTEST PASS x"))
        self.assertFalse(rec.clean("AUTOTEST FAIL x\nAUTOTEST_DONE"))
        self.assertFalse(rec.clean("ERROR: Index p_bus = -5 is out of bounds\nAUTOTEST_DONE"))
        self.assertFalse(rec.clean("SCRIPT ERROR: boom\nAUTOTEST_DONE"))

    def test_every_map_and_no_real_save(self):
        self.assertEqual(sorted(m for _, m, *_ in rec.SCENARIOS.values() if m), [1, 2, 3, 4, 5])
        for name, (_, _, _, _, game) in rec.SCENARIOS.items():
            with self.subTest(name=name):
                self.assertTrue({"--lockview", "--fullsave"} & set(game), "uses a scratch save")

    def test_each_guardian_and_map_differs(self):
        picks = [(g, m) for g, m, *_ in rec.SCENARIOS.values()]
        self.assertEqual(len({g for g, _ in picks}), len(picks))


if __name__ == "__main__":
    unittest.main()
