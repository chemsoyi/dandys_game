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
from urllib import error, request
from uuid import uuid4

ROOT = Path(__file__).resolve().parents[1]
CONFIG = ROOT / "config" / "ai_review.toml"
KEY_FILE = Path.home() / ".config" / "garden-guard" / ".env"
API = "https://api.openai.com/v1"
MAX_OUTPUT_TOKENS = 16_000  # includes the model's reasoning
# USD per million tokens: input, cached input, cache write, output. Requests above LONG_CONTEXT
# input tokens use the second row. https://developers.openai.com/api/docs/pricing
PRICES = {"gpt-6.3-astra": ((8.0, 0.4, 10.0, 40.0), (16.0, 0.8, 20.0, 60.0))}
LONG_CONTEXT = 272_000
CATEGORIES = ("gameplay", "content", "usability", "scenes")
CLIPS = ("garden", "phone", "map2", "map3", "map4", "map5")
SHOTS = ("garden/2_select", "garden/2b_maps", "garden/3_gameplay",
         "garden/4_levelup", "phone/13_touch_pause", "phone/15_touch_play",
         "garden/7_jump_guide", "map4/3_gameplay")
FIELDS = ("evidence", "strengths", "issue", "fix", "confidence")
PROMPT = """Evaluate Garden Guard as an independent game reviewer.
The file name comes before each video and screenshot.
Inspect every clip from start to end, frames and audio, before scoring.
Use at least 4 frames per second for combat, jumps and bosses, and look closer at anything unclear.
Score each dimension 1 to 5 in half-point increments.
1 severe barriers; 2 recurring friction; 3 functional with meaningful flaws; 4 polished with minor issues; 5 exceptional across scenarios.
Judge game quality, not recording quality.
Godot scripted play with audio at 15fps (not real FPS); garden is accelerated bosses, automated movement and upgrades, invulnerable test, simulated loss at time cap.
Phone is emulated touch; test profile bypasses locks.
Other clips sample varied characters across maps 2-5.
Game includes 13 unlockable guardians, 6 stages, 3 difficulties, character-specific weapons with evolutions, hazards, upgrades, chests, dashes and stomps.
Judge (gameplay) core gameplay & experience consistency, (content) depth and replay value, (usability) interaction, audiovisuals and usability, (scenes) 3D scenes.
Don't infer player retention or actual device performance.
For each dimension give score, evidence (files and timestamps), strengths, issue, fix (concrete highest-value improvement) and confidence.
Be specific: one to four sentences per field.
Use 0 for insufficient evidence."""


def settings(path, model=None, cycles=None):
    document = tomllib.loads(path.read_text(encoding="utf-8-sig"))
    cfg = document.get("review")
    counts = ("max_cycles", "max_stalled_cycles", "max_run_minutes", "max_edit_minutes")
    numbers = ("target_score", "max_judge_cost_usd", "estimated_call_usd")
    if (set(document) != {"review"} or not isinstance(cfg, dict)
            or set(cfg) != {"model", *counts, *numbers}):
        raise ValueError(f"Missing or unknown settings in {path}. See {CONFIG}")
    if model is not None:
        cfg["model"] = model
    if cycles is not None:
        cfg["max_cycles"] = cycles
    if not isinstance(cfg["model"], str) or not re.fullmatch(r"gpt-[A-Za-z0-9_.-]+", cfg["model"]):
        raise ValueError("Use an OpenAI model ID such as gpt-6.3-astra")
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


def collect(source, dest):
    """Copy the evidence into the run folder and return it as (name, bytes)."""
    files = []
    for name in [f"{c}-review.mp4" for c in CLIPS] + [f"{s}.png" for s in SHOTS]:
        file = source / name
        if name.endswith(".png") and not file.exists():
            continue
        if file.stat().st_size > 100_000_000:
            raise ValueError("Compress the review clips before submitting")
        data = file.read_bytes()
        target = dest / name
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(data)
        files.append((name, data))
    return files


def api_key():
    """The key from the environment, or from a private file outside the repository."""
    key = os.getenv("OPENAI_API_KEY", "")
    if not key and KEY_FILE.is_file():
        for line in KEY_FILE.read_text(encoding="utf-8-sig").splitlines():
            name, _, value = line.partition("=")
            if name.strip() == "OPENAI_API_KEY":
                key = value
    return key.strip().strip("\"'")


def call(method, path, body=None, kind="application/json", timeout=120):
    req = request.Request(API + path, body, {"Authorization": f"Bearer {api_key()}", "Content-Type": kind},
                          method=method)
    try:
        with request.urlopen(req, timeout=timeout) as response:
            return response.read()
    except error.HTTPError as exc:
        # Say why, but leave out the text of a rejected key, which quotes part of it.
        reason = "The API key was rejected"
        if exc.code != 401:
            try:
                reason = json.loads(exc.read())["error"]["message"]
            except (ValueError, KeyError, TypeError):
                reason = exc.reason
        raise ConnectionError(f"OpenAI error {exc.code}: {reason}") from None


def upload(name, data, timeout):
    """Upload a clip for the judge. OpenAI deletes it after a day even if we cannot."""
    edge = uuid4().hex
    fields = {"purpose": "user_data", "expires_after[anchor]": "created_at", "expires_after[seconds]": "86400"}
    head = "".join(f'--{edge}\r\nContent-Disposition: form-data; name="{k}"\r\n\r\n{v}\r\n'
                   for k, v in fields.items())
    head += (f'--{edge}\r\nContent-Disposition: form-data; name="file"; filename="{name}"\r\n'
             "Content-Type: video/mp4\r\n\r\n")
    body = head.encode() + data + f"\r\n--{edge}--\r\n".encode()
    return json.loads(call("POST", "/files", body, f"multipart/form-data; boundary={edge}", timeout))["id"]


def schema():
    text = {"type": "string"}
    item = {"type": "object", "additionalProperties": False, "required": ["score", *FIELDS],
            "properties": {"score": {"type": "number"}, **{f: text for f in FIELDS}}}
    return {"type": "object", "additionalProperties": False, "required": list(CATEGORIES),
            "properties": {key: item for key in CATEGORIES}}


def judge(model, files, timeout):
    """Upload the clips, let the model watch them with its video tool, then delete them."""
    deadline = time.time() + timeout
    uploaded = []
    try:
        content = []
        for name, data in files:
            content.append({"type": "input_text", "text": name})
            if name.endswith(".mp4"):
                uploaded.append(upload(name, data, max(1, min(120, deadline - time.time()))))
                content.append({"type": "input_video_reference", "execution": "server", "file_id": uploaded[-1]})
            else:
                content.append({"type": "input_image",
                                "image_url": "data:image/png;base64," + base64.b64encode(data).decode()})
        content.append({"type": "input_text", "text": PROMPT})
        body = {"model": model, "tools": [{"type": "video_read", "execution": "server"}],
                "input": [{"role": "user", "content": content}], "max_output_tokens": MAX_OUTPUT_TOKENS,
                "store": False, "text": {"format": {
                    "type": "json_schema", "name": "game_review", "strict": True, "schema": schema()}}}
        return call("POST", "/responses", json.dumps(body).encode(), timeout=max(1, deadline - time.time()))
    finally:
        for file_id in uploaded:
            try:
                call("DELETE", f"/files/{file_id}", timeout=30)
            except OSError:
                print(f"Could not delete {file_id}; it expires within a day", file=sys.stderr)


def cost(model, raw):
    """Estimated USD for a response, or None when the model's prices are unknown."""
    usage = json.loads(raw).get("usage")
    if model not in PRICES or not usage:
        return None
    total = usage["input_tokens"]
    details = usage.get("input_tokens_details") or {}
    cached, written = details.get("cached_tokens") or 0, details.get("cache_write_tokens") or 0
    fresh, cache, write, output = PRICES[model][total > LONG_CONTEXT]
    return ((total - cached - written) * fresh + cached * cache + written * write
            + usage["output_tokens"] * output) / 1e6


def parse(raw):
    answer = json.loads(raw)
    if answer["status"] != "completed":
        raise ValueError("The model did not finish its answer")
    result = json.loads("".join(
        part["text"] for item in answer["output"] if item["type"] == "message"
        for part in item["content"] if part["type"] == "output_text"))
    for key in CATEGORIES:
        item = result[key]
        score = item["score"]
        if type(score) not in (int, float) or not (score == 0 or 1 <= score <= 5):
            raise ValueError("Invalid score")
        for field in FIELDS:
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
        "next": "baseline", "cycle": 0, "calls": 0, "spent_usd": 0.0, "start": time.time()}
    action = state["next"]
    deadline = state["start"] + 60 * cfg["max_run_minutes"]
    if time.time() >= deadline:
        raise ValueError("Run time exhausted")
    if action not in ("baseline", "review", "confirm", "edit"):
        raise ValueError(f"Run stopped at {action}")
    if state["spent_usd"] + cfg["estimated_call_usd"] > cfg["max_judge_cost_usd"] + 1e-9:
        raise ValueError("Judge budget exhausted")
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
        files = collect(source, evidence)
        folder.mkdir()
        evidence.rename(folder / "evidence")
    remaining = deadline - time.time()
    if remaining <= 0:
        raise ValueError("Run time exhausted")
    # Count the estimate first, so a call that dies halfway still uses up budget.
    before = state["spent_usd"]
    state.update(next="pending", calls=state["calls"] + 1, commit=commit,
                 spent_usd=before + cfg["estimated_call_usd"])
    save(run, state)
    lines = [f"# {folder.name} | {cfg['model']} | {commit}", "[Evidence](evidence/)"]
    try:
        raw = judge(cfg["model"], files, remaining)
        (folder / "response.json").write_bytes(raw)
        spent = cost(cfg["model"], raw)
        if spent is not None:
            state["spent_usd"] = before + spent
            lines.append(f"Estimated cost ${spent:.2f}, run total ${state['spent_usd']:.2f}")
        result = parse(raw)
        (folder / "scores.json").write_text(json.dumps(result, indent=2), encoding="utf8")
        for key in CATEGORIES:
            lines.append(f"## {key} | {result[key]['score']}/5")
            lines.extend(f"**{k}** {v}" for k, v in result[key].items() if k != "score")
        scores = [result[key]["score"] for key in CATEGORIES]
        state["next"] = decide(cfg, state, scores, action == "confirm")
    except Exception as exc:
        state["next"] = "failed"
        lines.append(f"Review failed ({type(exc).__name__}: {exc}). No retry attempted.")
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
    if args.evidence and not api_key():
        parser.error(f"Set OPENAI_API_KEY in {KEY_FILE} or the environment")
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
    except (ValueError, OSError) as problem:
        sys.exit(str(problem))
