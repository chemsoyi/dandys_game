import io
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch
from urllib.error import HTTPError

import ai_optimize as ai


def response(score, follow_up=(), **overrides):
    item = dict(score=score, evidence="garden 0:05", strengths="Clear",
                issues=[dict(issue="Flat", impact="Hard to judge height", fix="Vary the platform heights.")],
                plan="Add a vertical route through each map.", confidence="high",
                verification="Jump at dusk and check that the landing stays visible.")
    item.update(overrides)
    feedback = {key: item for key in ai.CATEGORIES}
    feedback.update(priorities=["Vary the platform heights."], follow_up=list(follow_up))
    return json.dumps({"status": "completed", "usage": {"input_tokens": 100_000, "output_tokens": 5_000},
                       "output": [{"type": "reasoning"}, {"type": "message", "content": [
                           {"type": "output_text", "text": json.dumps(feedback)}]}]}).encode()


class ReviewTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.cfg = ai.settings(ai.CONFIG)
        self.path = self.root / "settings.toml"
        for name in ai.CLIPS:
            (self.root / (name + "-review.mp4")).write_bytes(b"test")
        # The fake clips are not real videos; call them 10 s long unless a test says otherwise.
        seconds = patch.object(ai, "clip_seconds", return_value=10.0)
        seconds.start()
        self.addCleanup(seconds.stop)

    def test_too_many_images_stops_before_any_upload(self):
        dest = self.root / "copy"
        with patch.object(ai, "clip_seconds", return_value=60.0):
            self.assertGreater(ai.images(self.root), ai.MAX_IMAGES)
            with self.assertRaisesRegex(ValueError, "Shorten the clips"):
                ai.collect(self.root, dest)
        self.assertFalse(dest.exists())
        self.assertEqual(ai.images(self.root), len(ai.CLIPS) * 42)

    def test_the_rejected_evidence_counts_over_the_limit(self):
        # 366 s of clips and 8 screenshots were refused as 1507 images.
        with patch.object(ai, "clip_seconds", return_value=366 / len(ai.CLIPS)):
            self.assertGreater(ai.images(self.root), 1500 - 8 - 20)
            self.assertGreater(ai.images(self.root), ai.MAX_IMAGES)

    def init_repo(self, repo):
        # Git hooks set GIT_* variables that would point these commands at the real repository.
        clean = patch.dict(os.environ)
        clean.start()
        self.addCleanup(clean.stop)
        for name in [n for n in os.environ if n.startswith("GIT_")]:
            del os.environ[name]
        repo.mkdir()
        subprocess.run(["git", "init", "-q"], cwd=repo, check=True)

    def test_only_readable_reports_reach_git(self):
        repo = self.root / "repo"
        self.init_repo(repo)
        keep = {".gitignore", "run/summary.md", "run/settings.toml", "run/00-baseline/report.md",
                "run/00-baseline/scores.json", "run/01-review/memory.md"}
        local = {"run/state.json", "run/state.tmp", "run/.active", "run/00-baseline/response.json",
                 "run/00-baseline/evidence/garden-review.mp4", "run/00-baseline/evidence/garden/2_select.png",
                 "run/00-baseline/evidence/report.md"}
        for name in keep | local:
            file = repo / name
            file.parent.mkdir(parents=True, exist_ok=True)
            file.write_text("x")
        (repo / ".gitignore").write_bytes((ai.REVIEWS / ".gitignore").read_bytes())
        subprocess.run(["git", "add", "."], cwd=repo, check=True, capture_output=True)
        staged = subprocess.check_output(["git", "ls-files"], cwd=repo, text=True).split()
        self.assertEqual(set(staged), keep)
        # Godot must not import the screenshots or put them in the exported game.
        self.assertTrue((ai.REVIEWS.parent / ".gdignore").is_file())

    @patch("ai_optimize.time.sleep")
    def test_move_retries_a_locked_folder(self, sleep):
        source, target = self.root / "a", self.root / "b"
        source.mkdir()
        real = Path.rename
        failures = iter([PermissionError("locked")])

        def rename(path, to):
            for error in failures:
                raise error
            return real(path, to)

        with patch.object(Path, "rename", rename):
            ai.move(source, target)
        self.assertTrue(target.is_dir())
        sleep.assert_called_once()
        with patch.object(Path, "rename", side_effect=PermissionError("locked")), self.assertRaises(PermissionError):
            ai.move(target, source)
        self.assertEqual(sleep.call_count, 5)

    def test_load_and_override(self):
        self.path.write_text(ai.snapshot(dict(self.cfg, model="gpt-test", max_cycles=2)))
        self.assertEqual(ai.settings(self.path)["max_cycles"], 2)
        self.assertEqual(ai.settings(self.path)["model"], "gpt-test")
        self.assertEqual(ai.settings(self.path, cycles=0)["max_cycles"], 0)
        self.assertEqual(ai.settings(self.path, model="gpt-other")["model"], "gpt-other")

    def test_invalid(self):
        for key, value in [("max_cycles", -1), ("max_cycles", 1.5), ("max_cycles", True),
                           ("model", "../gpt"), ("model", "gemini-3.5-flash"), ("typo", 1), ("target_score", 6),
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

    @patch.dict(os.environ, OPENAI_API_KEY="fixture")
    @patch("ai_optimize.request.urlopen")
    def test_judge_uploads_asks_and_deletes(self, send):
        replies = send.return_value.__enter__.return_value.read
        replies.side_effect = [b'{"id": "file-1"}', b"answer", b"{}"]
        raw = ai.judge("gpt-example", [("garden-review.mp4", b"clip"), ("garden/2_select.png", b"shot")], 60)
        self.assertEqual(raw, b"answer")
        sent = [call.args[0] for call in send.call_args_list]
        self.assertEqual([(r.method, r.full_url.removeprefix(ai.API)) for r in sent],
                         [("POST", "/files"), ("POST", "/responses"), ("DELETE", "/files/file-1")])
        self.assertIn(b"clip", sent[0].data)
        body = json.loads(sent[1].data)
        self.assertEqual((body["model"], body["tools"][0]["type"]), ("gpt-example", "video_read"))
        content = body["input"][0]["content"]
        self.assertEqual([c["type"] for c in content],
                         ["input_text", "input_video_reference", "input_text", "input_image", "input_text"])
        self.assertEqual(content[1]["file_id"], "file-1")
        self.assertEqual(content[-1]["text"], ai.PROMPT)
        schema = body["text"]["format"]["schema"]
        for category in ai.CATEGORIES:
            for field in ("issues", "plan", "verification"):
                self.assertIn(field, schema["properties"][category]["required"])
        self.assertEqual(schema["required"][-2:], ["priorities", "follow_up"])
        self.assertNotIn(b"fixture", sent[1].data)

    def test_actionable_feedback_required_even_at_full_score(self):
        for field in ("plan", "verification"):
            with self.subTest(field=field), self.assertRaisesRegex(ValueError, f"Missing gameplay {field}"):
                ai.parse(response(5, **{field: "  "}))
        with self.assertRaisesRegex(ValueError, "Incomplete gameplay issue"):
            ai.parse(response(5, issues=[dict(issue="Flat", impact=" ", fix="Fix")]))
        self.assertEqual(ai.parse(response(5, issues=[]))["gameplay"]["issues"], [])

    @patch.dict(os.environ, OPENAI_API_KEY="fixture")
    @patch("ai_optimize.request.urlopen")
    def test_memory_goes_before_the_prompt(self, send):
        send.return_value.__enter__.return_value.read.side_effect = [b"answer"]
        ai.judge("gpt-example", [("garden/2_select.png", b"shot")], 60, "EARLIER FINDINGS")
        content = json.loads(send.call_args.args[0].data)["input"][0]["content"]
        self.assertEqual([c.get("text") for c in content[-2:]], ["EARLIER FINDINGS", ai.PROMPT])

    @patch.dict(os.environ, OPENAI_API_KEY="fixture")
    @patch("ai_optimize.request.urlopen")
    def test_clips_are_deleted_when_the_review_fails(self, send):
        send.return_value.__enter__.return_value.read.side_effect = [b'{"id": "file-1"}', OSError("down"), b"{}"]
        with self.assertRaises(OSError):
            ai.judge("gpt-example", [("garden-review.mp4", b"clip")], 60)
        self.assertEqual(send.call_args.args[0].method, "DELETE")

    @patch.dict(os.environ, OPENAI_API_KEY="fixture")
    def test_api_errors_explain_without_quoting_the_key(self):
        for code, expected in [(429, "no credit"), (401, "key was rejected")]:
            body = io.BytesIO(b'{"error": {"message": "no credit fixture"}}')
            failure = HTTPError(ai.API, code, "x", {}, body)
            with patch("ai_optimize.request.urlopen", side_effect=failure), self.assertRaisesRegex(OSError, expected):
                ai.call("GET", "/models")

    def test_key_file(self):
        self.path.write_text('OTHER=1\nOPENAI_API_KEY="from-file"\n')
        with patch.object(ai, "KEY_FILE", self.path), patch.dict(os.environ):
            os.environ.pop("OPENAI_API_KEY", None)
            self.assertEqual(ai.api_key(), "from-file")
            os.environ["OPENAI_API_KEY"] = "from-env"
            self.assertEqual(ai.api_key(), "from-env")

    def test_cost(self):
        def raw(**usage):
            return json.dumps({"usage": usage}).encode()
        self.assertAlmostEqual(ai.cost("gpt-6.3-astra", raw(input_tokens=100_000, output_tokens=5_000)), 1.0)
        self.assertAlmostEqual(ai.cost("gpt-6.3-astra", raw(
            input_tokens=200_000, output_tokens=0, input_tokens_details={"cached_tokens": 100_000})), 0.84)
        self.assertAlmostEqual(ai.cost("gpt-6.3-astra", raw(input_tokens=300_000, output_tokens=0)), 4.8)
        self.assertIsNone(ai.cost("gpt-unknown", raw(input_tokens=1, output_tokens=1)))

    def test_unfinished_answer_is_rejected(self):
        with self.assertRaises(ValueError):
            ai.parse(b'{"status": "incomplete", "output": []}')

    @patch("ai_optimize.subprocess.check_output", return_value="abc")
    @patch("ai_optimize.judge", side_effect=[response(3), response(5), response(5)])
    def test_run_snapshot_and_confirmation(self, send, git):
        config = self.root / "defaults.toml"
        cfg = dict(self.cfg, model="gpt-first", target_score=4.5, max_cycles=1, max_judge_cost_usd=10,
                   estimated_call_usd=0.5)
        config.write_text(ai.snapshot(cfg))
        with patch.object(ai, "CONFIG", config), patch.object(ai, "REVIEWS", self.root / "reviews"), patch.dict(
                os.environ, OPENAI_API_KEY="fixture"), patch(
                "sys.argv", ["ai_optimize", "--evidence", str(self.root)]):
            ai.main()
        run, = (self.root / "reviews").iterdir()
        config.write_text(ai.snapshot(dict(cfg, model="gpt-next")))
        cfg = ai.settings(run / "settings.toml")
        ai.step(run, cfg, None, True)
        with self.assertRaises(ValueError):
            ai.step(run, cfg, None, True)
        ai.step(run, cfg, self.root, False)
        ai.step(run, cfg, self.root, False)
        self.assertEqual([call.args[0] for call in send.call_args_list], ["gpt-first"]*3)
        baseline, review, confirmation = [call.args[3] for call in send.call_args_list]
        self.assertIsNone(baseline)
        self.assertIsNone(confirmation)
        self.assertIn("Earlier scores are withheld", review)
        self.assertIn("- gameplay: Flat Proposed fix: Vary the platform heights.", review)
        self.assertNotIn("3", review.split("Earlier findings:")[1].split("Developer")[0])
        self.assertEqual((run / "01-review/memory.md").read_text(encoding="utf8"), review + "\n")
        self.assertEqual(json.loads((run / "state.json").read_text())["next"], "confirmed")
        self.assertEqual(len(list(run.glob("*/report.md"))), 3)
        report = (run / "00-baseline/report.md").read_text(encoding="utf8")
        self.assertEqual(report.count("1. Flat *Impact:* Hard to judge height *Fix:* Vary the platform heights."), 4)
        self.assertEqual(report.count("**Plan** Add a vertical route"), 4)
        self.assertEqual(report.count("**Verification** Jump at dusk"), 4)
        self.assertIn("## Priorities\n\n1. Vary the platform heights.", report)
        summary = (run / "summary.md").read_text(encoding="utf8")
        self.assertIn("| [00-baseline](00-baseline/report.md) | abc | 3 | 3 | 3 | 3 | $0.50 |", summary)
        self.assertIn("| [01-confirmation](01-confirmation/report.md) | abc | 5 | 5 | 5 | 5 | $0.50 |", summary)
        self.assertIn("Estimated total $1.50", summary)

    @patch("ai_optimize.judge", side_effect=[response(3), response(4)])
    def test_unchanged_game_is_not_reviewed_again(self, send):
        # Both scores stay below the target, whatever the local config says.
        self.cfg = dict(self.cfg, target_score=4.5)
        repo = self.root / "repo"

        def commit(name):
            file = repo / name
            file.parent.mkdir(exist_ok=True)
            file.write_text("x")
            for args in (["add", "."], ["-c", "user.name=t", "-c", "user.email=t@example.com",
                                        "-c", "core.hooksPath=none", "commit", "-qm", name]):
                subprocess.run(["git", *args], cwd=repo, check=True, capture_output=True)

        self.init_repo(repo)
        commit("scripts/a.gd")
        run = self.root / "run"
        run.mkdir()
        with patch.object(ai, "ROOT", repo):
            ai.step(run, self.cfg, self.root, False)
            ai.step(run, self.cfg, None, True)
            for change in (None, "docs/notes.md"):
                if change:
                    commit(change)
                with self.subTest(change=change), self.assertRaisesRegex(ValueError, "has not changed"):
                    ai.step(run, self.cfg, self.root, False)
            send.assert_called_once()
            commit("scripts/b.gd")
            ai.step(run, self.cfg, self.root, False)
        self.assertEqual(send.call_count, 2)
        self.assertEqual(json.loads((run / "state.json").read_text())["next"], "edit")
        # Only commits that changed the game reach the judge, without their trailers.
        memory = send.call_args.args[3]
        self.assertIn("scripts/b.gd", memory)
        self.assertNotIn("docs/notes.md", memory)

    def test_follow_up_appears_in_the_report(self):
        result = ai.parse(response(4, follow_up=[dict(finding="Flat", status="resolved", evidence="map2 0:10")]))
        self.assertIn("- **resolved** Flat map2 0:10", "\n".join(ai.report(result)))

    def test_history_reads_the_older_format(self):
        run = self.root / "old"
        (run / "00-baseline").mkdir(parents=True)
        old = {key: dict(score=3, issue="Dim", fix="Brighten") for key in ai.CATEGORIES}
        (run / "00-baseline/scores.json").write_text(json.dumps(old))
        state = {"reviews": [{"name": "00-baseline", "commit": "a", "scores": [3] * 4}]}
        with patch("ai_optimize.changes_since", return_value="- Brighter lamps"):
            text = ai.history(run, state, "b")
        self.assertIn("- scenes: Dim Proposed fix: Brighten", text)
        self.assertIn("- Brighter lamps", text)
        self.assertIsNone(ai.history(run, {"reviews": []}, "b"))

    def test_game_paths_exist(self):
        for path in ai.GAME_PATHS:
            self.assertTrue((ai.ROOT / path).exists(), path)

    def test_prompt_defines_levels_without_the_target(self):
        for level in ("3", "3.5", "4", "4.5", "5"):
            self.assertIn(f"\n- {level}: ", ai.PROMPT)
        self.assertNotIn("target", ai.PROMPT.lower())

    @patch("ai_optimize.subprocess.check_output", return_value="abc")
    @patch("ai_optimize.judge", return_value=b"{}")
    def test_failed_response_and_budget(self, send, git):
        cfg = dict(self.cfg, estimated_call_usd=1, max_judge_cost_usd=0.5)
        with self.assertRaisesRegex(ValueError, "budget"):
            ai.step(self.root, cfg, self.root, False)
        send.assert_not_called()
        cfg["max_judge_cost_usd"] = 1
        with self.assertRaisesRegex(ValueError, "failed"):
            ai.step(self.root, cfg, self.root, False)
        self.assertTrue((self.root / "00-baseline/report.md").exists())
        self.assertIn("| failed | failed | failed | failed | $1.00 |", (self.root / "summary.md").read_text())
        with self.assertRaisesRegex(ValueError, "stopped"):
            ai.step(self.root, cfg, self.root, False)
        send.assert_called_once()
