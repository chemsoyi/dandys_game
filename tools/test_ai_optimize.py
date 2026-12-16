import json
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import ai_optimize as ai


def response(score):
    item = dict(score=score, evidence="garden 0:05", strengths="Clear", issue="Flat",
                fix="Add depth", confidence="high")
    feedback = {key: item for key in ai.CATEGORIES}
    return json.dumps({"candidates": [{"content": {"parts": [
        {"text": json.dumps(feedback)}]}}]}).encode()


class ReviewTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.cfg = ai.settings(ai.CONFIG)
        self.path = self.root / "settings.toml"
        for name in ai.CLIPS:
            (self.root / (name + "-review.mp4")).write_bytes(b"test")

    def test_load_and_override(self):
        self.path.write_text(ai.snapshot(dict(self.cfg, model="gemini-test", max_cycles=2)))
        self.assertEqual(ai.settings(self.path)["max_cycles"], 2)
        self.assertEqual(ai.settings(self.path)["model"], "gemini-test")
        self.assertEqual(ai.settings(self.path, cycles=0)["max_cycles"], 0)
        self.assertEqual(ai.settings(self.path, model="gemini-other")["model"], "gemini-other")

    def test_invalid(self):
        for key, value in [("max_cycles", -1), ("max_cycles", 1.5), ("max_cycles", True),
                           ("model", "../gemini"), ("typo", 1), ("target_score", 6),
                           ("max_stalled_cycles", 0), ("estimated_call_usd", -1)]:
            with self.subTest(key=key, value=value), self.assertRaises(ValueError):
                self.path.write_text(ai.snapshot(dict(self.cfg, **{key: value})))
                ai.settings(self.path)

    def test_limits_and_threshold(self):
        cfg = dict(self.cfg, max_cycles=10, max_stalled_cycles=3, target_score=4.5)
        state = dict(cycle=0, commit="abc")
        scores = [5, 5, 5, 4]
        self.assertEqual(ai.decide(dict(cfg, max_cycles=0), state, [5]*4, False), "baseline-only")
        for limit in (3, 5):
            cfg["max_stalled_cycles"] = limit
            state = dict(cycle=0, commit="abc")
            for i in range(limit + 1):
                state["cycle"] = i
                self.assertEqual(ai.decide(cfg, state, scores, False), "edit" if i < limit else "stalled")
        state.update(cycle=10, stalled=0)
        self.assertEqual(ai.decide(cfg, state, [4.5]*4, False), "confirm")
        self.assertEqual(ai.decide(cfg, state, scores, True), "cycle-limit")

    @patch.dict(os.environ, GEMINI_API_KEY="fixture")
    @patch("ai_optimize.request.urlopen")
    def test_model_used_in_request(self, send):
        ai.judge("gemini-example", b"{}", 1)
        req = send.call_args.args[0]
        self.assertTrue(req.full_url.endswith("/gemini-example:generateContent"))
        self.assertNotIn("fixture", req.full_url)

    @patch("ai_optimize.subprocess.check_output", return_value="abc")
    @patch("ai_optimize.judge", side_effect=[response(3), response(5), response(5)])
    def test_run_snapshot_and_confirmation(self, send, git):
        config = self.root / "defaults.toml"
        cfg = dict(self.cfg, model="gemini-first", target_score=4.5, max_cycles=1, max_gemini_cost_usd=10,
                   estimated_call_usd=0.5)
        config.write_text(ai.snapshot(cfg))
        with patch.object(ai, "CONFIG", config), patch.dict(
                os.environ, LOCALAPPDATA=str(self.root), GEMINI_API_KEY="fixture"), patch(
                "sys.argv", ["ai_optimize", "--evidence", str(self.root)]):
            ai.main()
        run, = (self.root / "GardenGuard/reviews").iterdir()
        config.write_text(ai.snapshot(dict(cfg, model="gemini-next")))
        cfg = ai.settings(run / "settings.toml")
        ai.step(run, cfg, None, True)
        with self.assertRaises(ValueError):
            ai.step(run, cfg, None, True)
        ai.step(run, cfg, self.root, False)
        ai.step(run, cfg, self.root, False)
        self.assertEqual([call.args[0] for call in send.call_args_list], ["gemini-first"]*3)
        self.assertEqual(json.loads((run / "state.json").read_text())["next"], "confirmed")
        self.assertEqual(len(list(run.glob("*/report.md"))), 3)

    @patch("ai_optimize.subprocess.check_output", return_value="abc")
    @patch("ai_optimize.judge", return_value=b"{}")
    def test_failed_response_and_budget(self, send, git):
        cfg = dict(self.cfg, estimated_call_usd=1, max_gemini_cost_usd=0.5)
        with self.assertRaisesRegex(ValueError, "budget"):
            ai.step(self.root, cfg, self.root, False)
        send.assert_not_called()
        cfg["max_gemini_cost_usd"] = 1
        with self.assertRaisesRegex(ValueError, "failed"):
            ai.step(self.root, cfg, self.root, False)
        self.assertTrue((self.root / "00-baseline/report.md").exists())
        with self.assertRaisesRegex(ValueError, "stopped"):
            ai.step(self.root, cfg, self.root, False)
        send.assert_called_once()
