"""Local, stepwise Garden Guard review. Run with --help for usage."""
import argparse
import base64
import json
import math
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import time
import tomllib
from urllib import request
from uuid import uuid4

ROOT = Path(__file__).resolve().parents[1]
CONFIG = ROOT / "config" / "ai_review.toml"
CATEGORIES = ("gameplay", "content", "usability", "scenes")
CLIPS = ("garden", "phone", "map2", "map3", "map4", "map5")
SHOTS = ("garden/2_select", "garden/2b_maps", "garden/3_gameplay",
         "garden/4_levelup", "phone/13_touch_pause", "phone/15_touch_play",
         "garden/7_jump_guide", "map4/3_gameplay")
PROMPT = """Evaluate Garden Guard as an independent game reviewer.
Score each dimension 1 to 5 in half-point increments.
1 severe barriers; 2 recurring friction; 3 functional with meaningful flaws; 4 polished with minor issues; 5 exceptional across scenarios.
Judge game quality, not recording quality.
Godot scripted play with audio at 15fps (not real FPS); garden is accelerated bosses, automated movement and upgrades, invulnerable test, simulated loss at time cap.
Phone is emulated touch; test profile bypasses locks.
Other clips sample varied characters across maps 2-5.
Game includes 13 unlockable guardians, 6 stages, 3 difficulties, character-specific weapons with evolutions, hazards, upgrades, chests, dashes and stomps.
Judge (gameplay) core gameplay & experience consistency, (content) depth and replay value, (usability) interaction, audiovisuals and usability, (scenes) 3D scenes.
Don't infer player retention or actual device performance.
Return JSON keys gameplay, content, usability, scenes.
Each has score (number), evidence (file and timestamp), strengths, issue, fix (concrete highest-value improvement), confidence (strings).
Keep each field short.
Use 0 for insufficient evidence."""


def settings(path, model=None, cycles=None):
    document = tomllib.loads(path.read_text(encoding="utf-8-sig"))
    cfg = document.get("review")
    counts = ("max_cycles", "max_stalled_cycles", "max_run_minutes", "max_edit_minutes")
    numbers = ("target_score", "max_gemini_cost_usd", "estimated_call_usd")
    if (set(document) != {"review"} or not isinstance(cfg, dict)
            or set(cfg) != {"model", *counts, *numbers}):
        raise ValueError(f"Missing or unknown settings in {path}. See {CONFIG}")
    if model is not None:
        cfg["model"] = model
    if cycles is not None:
        cfg["max_cycles"] = cycles
    if not isinstance(cfg["model"], str) or not re.fullmatch(r"gemini-[A-Za-z0-9_.-]+", cfg["model"]):
        raise ValueError("Use a Gemini model ID without a URL or models/ prefix")
    for key in counts:
        if type(cfg[key]) is not int or cfg[key] < (0 if key == "max_cycles" else 1):
            raise ValueError(f"Invalid integer for {key}")
    for key in numbers:
        n = cfg[key]
        if type(n) not in (int, float) or not math.isfinite(n) or n <= 0:
            raise ValueError(f"Invalid positive number for {key}")
    if not 1 <= cfg["target_score"] <= 5:
        raise ValueError("target_score must be between 1 and 5")
    return cfg


def snapshot(cfg):
    return "[review]\n" + "".join(f"{k} = {json.dumps(v)}\n" for k, v in cfg.items())


def decide(cfg, state, scores, confirmation):
    if not cfg["max_cycles"]:
        return "baseline-only"
    if min(scores) >= cfg["target_score"] and not confirmation:
        state["first"] = scores
        return "confirm"
    if confirmation:
        scores = list(map(min, state.pop("first"), scores))
        if min(scores) >= cfg["target_score"]:
            return "confirmed"
    rank = [min(scores), sum(scores)]
    if rank > state.get("best", []):
        state.update(best=rank, best_commit=state["commit"], stalled=0)
    else:
        state["stalled"] += 1
    if state["stalled"] >= cfg["max_stalled_cycles"]:
        return "stalled"
    if state["cycle"] >= cfg["max_cycles"]:
        return "cycle-limit"
    return "edit"


def payload(source, dest):
    parts = [{"text": PROMPT}]
    for name in [f"{c}-review.mp4" for c in CLIPS] + [f"{s}.png" for s in SHOTS]:
        file = source / name
        if name.endswith(".png") and not file.exists():
            continue
        if file.stat().st_size > 14_000_000:
            raise ValueError("Compress the review clips before submitting")
        data = file.read_bytes()
        target = dest / name
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(data)
        mime = "video/mp4" if name.endswith(".mp4") else "image/png"
        parts.extend([{"text": name}, {"inlineData": {
            "mimeType": mime, "data": base64.b64encode(data).decode()}}])
    body = json.dumps({"contents": [{"parts": parts}], "generationConfig": {
        "responseMimeType": "application/json", "temperature": 0.2,
        "maxOutputTokens": 4500}}).encode()
    if len(body) > 19_000_000:
        raise ValueError("Combined evidence exceeds the request limit")
    return body


def judge(model, body, timeout):
    url = f"https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent"
    req = request.Request(url, body, {"x-goog-api-key": os.environ["GEMINI_API_KEY"],
                                      "Content-Type": "application/json"})
    with request.urlopen(req, timeout=min(150, timeout)) as response:
        return response.read()


def parse(raw):
    parts = json.loads(raw)["candidates"][0]["content"]["parts"]
    result = json.loads("".join(p["text"] for p in parts if not p.get("thought")))
    for key in CATEGORIES:
        item = result[key]
        score = item["score"]
        if type(score) not in (int, float) or not (score == 0 or 1 <= score <= 5):
            raise ValueError("Invalid score")
        for field in ("evidence", "strengths", "issue", "fix", "confidence"):
            if not isinstance(item[field], str) or not item[field].strip():
                raise ValueError(f"Missing {key} {field}")
    return result


def save(run, state):
    temp = run / "state.tmp"
    temp.write_text(json.dumps(state, indent=2), encoding="utf8")
    temp.replace(run / "state.json")
    lines = [f"# Garden Guard | {state['next']}", ""]
    for report in sorted(run.glob("*/report.md")):
        lines.append(f"- [{report.parent.name}]({report.parent.name}/report.md)")
    (run / "summary.md").write_text("\n".join(lines), encoding="utf8")


def step(run, cfg, source, begin):
    path = run / "state.json"
    state = json.loads(path.read_text()) if path.exists() else {
        "next": "baseline", "cycle": 0, "calls": 0, "start": time.time()}
    action = state["next"]
    deadline = state["start"] + 60 * cfg["max_run_minutes"]
    if time.time() >= deadline:
        raise ValueError("Run time exhausted")
    if action not in ("baseline", "review", "confirm", "edit"):
        raise ValueError(f"Run stopped at {action}")
    if (state["calls"] + 1) * cfg["estimated_call_usd"] > cfg["max_gemini_cost_usd"] + 1e-9:
        raise ValueError("Estimated Gemini budget exhausted")
    if begin:
        if action != "edit" or state["cycle"] >= cfg["max_cycles"]:
            raise ValueError(f"Cannot begin an edit during {action}")
        state.update(cycle=state["cycle"] + 1, next="review",
                     edit_until=min(deadline, time.time() + 60 * cfg["max_edit_minutes"]))
        save(run, state)
        return
    if action == "edit":
        raise ValueError("Reserve the edit with --begin-edit first")
    if action == "review" and time.time() > state["edit_until"]:
        raise ValueError("Edit window expired")
    commit = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()
    if action == "confirm" and state["commit"] != commit:
        raise ValueError("Confirmation requires the same commit")
    label = "confirmation" if action == "confirm" else action
    folder = run / f"{state['cycle']:02d}-{label}"
    with tempfile.TemporaryDirectory(dir=run) as scratch:
        evidence = Path(scratch) / "evidence"
        body = payload(source, evidence)
        folder.mkdir()
        evidence.rename(folder / "evidence")
    remaining = deadline - time.time()
    if remaining <= 0:
        raise ValueError("Run time exhausted")
    state.update(next="pending", calls=state["calls"] + 1, commit=commit)
    save(run, state)
    lines = [f"# {folder.name} | {cfg['model']} | {commit}", "[Evidence](evidence/)"]
    try:
        raw = judge(cfg["model"], body, remaining)
        (folder / "response.json").write_bytes(raw)
        result = parse(raw)
        (folder / "scores.json").write_text(json.dumps(result, indent=2), encoding="utf8")
        for key in CATEGORIES:
            lines.append(f"## {key} | {result[key]['score']}/5")
            lines.extend(f"**{k}** {v}" for k, v in result[key].items() if k != "score")
        scores = [result[key]["score"] for key in CATEGORIES]
        state["next"] = decide(cfg, state, scores, action == "confirm")
    except Exception as exc:
        state["next"] = "failed"
        lines.append(f"Review failed ({type(exc).__name__}). No retry attempted.")
        raise ValueError(lines[-1]) from exc
    finally:
        (folder / "report.md").write_text("\n\n".join(lines), encoding="utf8")
        save(run, state)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--model")
    parser.add_argument("--max-cycles", type=int)
    parser.add_argument("--resume", type=Path, help="Existing run directory")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--evidence", type=Path, help="Submit six prepared review clips and optional screenshots")
    mode.add_argument("--begin-edit", action="store_true", help="Reserve the next cycle before editing")
    mode.add_argument("--show-config", action="store_true", help="Print effective settings offline (default)")
    args = parser.parse_args()
    run = args.resume
    if run and (args.model is not None or args.max_cycles is not None):
        parser.error("Resumed runs use their original settings")
    if args.begin_edit and not run:
        parser.error("--begin-edit requires --resume")
    cfg = settings(run / "settings.toml" if run else CONFIG, args.model, args.max_cycles)
    if not args.begin_edit and not args.evidence:
        print(snapshot(cfg))
        return
    if args.evidence and not os.getenv("GEMINI_API_KEY"):
        parser.error("Set GEMINI_API_KEY in the local environment")
    if not run:
        root = Path(os.getenv("LOCALAPPDATA") or Path.home() / ".local/share")
        run = root / "GardenGuard/reviews" / (time.strftime("%Y%m%dT%H%M%SZ-", time.gmtime()) + uuid4().hex[:8])
        run.mkdir(parents=True)
        (run / "settings.toml").write_text(snapshot(cfg), encoding="utf8")
    elif not (run / "state.json").is_file():
        parser.error("Missing run state")
    print(run, flush=True)
    lock = run / ".active"
    lock.touch(exist_ok=False)
    try:
        step(run, cfg, args.evidence, args.begin_edit)
        print(json.loads((run / "state.json").read_text())["next"])
    finally:
        lock.unlink()


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError) as error:
        sys.exit(str(error))
