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
REVIEWS = ROOT / "docs" / "reviews"  # its .gitignore keeps clips and raw responses out of Git
KEY_FILE = Path.home() / ".config" / "garden-guard" / ".env"
API = "https://api.openai.com/v1"
MAX_OUTPUT_TOKENS = 16_000  # includes the model's reasoning
# USD per million tokens: input, cached input, cache write, output. Requests above LONG_CONTEXT
# input tokens use the second row. https://developers.openai.com/api/docs/pricing
PRICES = {"gpt-6.3-astra": ((8.0, 0.4, 10.0, 40.0), (16.0, 0.8, 20.0, 60.0))}
LONG_CONTEXT = 272_000
CATEGORIES = ("gameplay", "content", "usability", "scenes")
CLIPS = ("garden", "phone", "map2", "map3", "map4", "map5", "map6")
SHOTS = ("garden/2_select", "garden/2b_maps", "garden/3_gameplay",
         "garden/4_levelup", "phone/13_touch_pause", "phone/15_touch_play",
         "garden/7_jump_guide", "map4/3_gameplay")
# OpenAI refuses a request over 1500 images. 366 s of clips and 8 screenshots made 1507,
# so plan for a little over four frames a second and keep a margin.
FRAMES_PER_SECOND = 4.2
MAX_IMAGES = 1450
# A new review needs a change in at least one of these since the last one.
GAME_PATHS = ("audio", "scenes", "scripts", "project.godot", "export_presets.cfg")
TEXT_FIELDS = ("evidence", "strengths", "plan", "verification", "confidence")
ISSUE_FIELDS = ("issue", "impact", "fix")
STATUSES = ("resolved", "improved", "unchanged", "worse", "not visible")
MEMORY = """EARLIER FINDINGS AND CHANGES
The developer reviewed an earlier build. Its findings and the changes the developer made since
then follow. Earlier scores are withheld. For each earlier finding, check the new footage and
report in follow_up whether it is resolved, improved, unchanged, worse or not visible, with
evidence. Score this build only on what you observe. Do not reward effort or the number of
changes, and report new problems as fully as earlier ones.

"""
MAX_CHANGES = 4000  # characters of commit notes sent to the judge
PROMPT = """Review Garden Guard independently. Help the developer decide what to improve next
and how to tell whether players benefit. Score only the build shown.

Inspect every named clip from start to finish, including audio, and examine the screenshots.
Sample combat, jumps and boss attacks at least four times per second. Revisit unclear moments.
These are 30 fps recordings from Godot's movie mode on Medium difficulty. In every gameplay
clip a bot plays: it moves, picks up crystals, stomps enemies that come close, keeps away from
crowds, fights bosses from just outside their reach and steps out of marked danger. It takes real damage and can fall. Bosses arrive
early, from 0:20 and then every 20 seconds, about nine times earlier than in real play, so their
health is cut to about a third to match the weaker guardian. Level-up picks rotate through cards.
The garden clip starts from a fresh save, showing the first-visit guardian choice and locks, and
its weapon starts one level below evolving. Other clips use a save with every guardian unlocked
and sample different guardians on maps 2 to 6. The map6 clip weakens its bosses to show a victory.
A clip that reaches its time limit simply stops during play; the results screen appears only at
a victory or when the guardian falls. Touch is emulated in the phone clip, which runs the touch
control checks. Account for those conditions. Avoid claims about real device performance,
retention or unseen play.
The design includes 13 guardians, 6 stages, 3 difficulties, evolving weapons, hazards, upgrades,
chests, dashes and stomps. Use this context to interpret the footage. Verify features before
recommending them and distinguish an unseen feature from a missing one.

Evaluate each category independently.
- gameplay covers control, combat feedback, fairness and consistency across encounters.
- content covers meaningful choices, progression, encounter variety and reasons to replay.
- usability covers touch and desktop interaction, HUD legibility, visual cues and sound.
- scenes covers 3D depth, navigation, camera framing, occlusion and biome identity.

Use half-point steps from 1 to 5. Give the highest level whose description fully fits.
- 1: Severe barriers stop the player from understanding or enjoying the game.
- 2: Friction recurs in most clips.
- 3: Functional, with at least one meaningful flaw that affects play in several moments.
- 3.5: Mostly solid, with one meaningful flaw limited to particular moments or maps.
- 4: Polished. The remaining issues are minor, but a player would notice several of them.
- 4.5: Polished in every clip, with distinctive strengths. Only isolated minor issues remain.
- 5: Exceptional in every clip, with no issue that a player would notice.
Use 1.5 and 2.5 for play between two levels. Base the score on observed events, so that the issues
you report explain why it is not higher. Score before considering any proposed changes.

Give comprehensive feedback that would let the developer plan the next round of work, not one
small tweak. For every category fill the required fields.
- evidence: Cite filenames and timestamps or screenshots and describe the observable events.
- strengths: Identify the player benefits worth preserving.
- issues: List every meaningful observed problem, most consequential first, up to five. For each,
  explain its effect on the player (impact) and give a concrete fix. If no defect is evident,
  return an empty list. Do not invent problems to justify recommendations.
- plan: Describe what it would take for this category to reach the next score level. Look beyond
  the listed fixes to larger changes in systems, content, pacing or presentation, explain why each
  would help players and label speculative ideas as experiments.
- verification: Describe repeatable playtests with actions and observable success criteria for
  the main fixes and the plan, including checks that the strengths are preserved.
- confidence: Give high, medium or low and explain the main evidence limitation.
Then rank the most valuable changes across all categories in priorities, highest value first,
up to eight. Avoid repeating the same advice across categories.

If evidence is insufficient for a category, score it 0. Identify the gap, mark unsupported
findings as unknown and use plan and verification to specify what to capture and inspect.
Return an empty follow_up list unless earlier findings are provided."""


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


def clip_seconds(file):
    """Length of a clip in seconds, read with ffprobe."""
    out = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", str(file)],
                         capture_output=True, text=True, check=True).stdout
    return float(out.strip())


def images(source):
    """How many images the evidence becomes: the video tool samples clips at about four frames a second."""
    frames = sum(math.ceil(clip_seconds(source / f"{c}-review.mp4") * FRAMES_PER_SECOND) for c in CLIPS)
    return frames + sum((source / f"{s}.png").exists() for s in SHOTS)


def collect(source, dest):
    """Copy the evidence into the run folder and return it as (name, bytes)."""
    count = images(source)
    if count > MAX_IMAGES:
        raise ValueError(f"The evidence becomes about {count} images; the limit is {MAX_IMAGES}. Shorten the clips")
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


def move(source, target, tries=5):
    """Rename, retrying while Windows briefly locks a new folder (indexing, antivirus, editors)."""
    for attempt in range(tries):
        try:
            return source.rename(target)
        except PermissionError:
            if attempt == tries - 1:
                raise
            time.sleep(0.5 * (attempt + 1))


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


def obj(properties):
    return {"type": "object", "additionalProperties": False, "required": list(properties),
            "properties": properties}


def schema():
    text = {"type": "string"}
    issue = obj({f: text for f in ISSUE_FIELDS})
    item = obj({"score": {"type": "number"}, "evidence": text, "strengths": text,
                "issues": {"type": "array", "items": issue},
                **{f: text for f in TEXT_FIELDS if f not in ("evidence", "strengths")}})
    follow = obj({"finding": text, "status": {"type": "string", "enum": list(STATUSES)}, "evidence": text})
    return obj({**{key: item for key in CATEGORIES},
                "priorities": {"type": "array", "items": text},
                "follow_up": {"type": "array", "items": follow}})


def changes_since(old, new):
    """The developer's notes on game changes between two commits, from their commit messages."""
    log = subprocess.check_output(["git", "log", "--reverse", "--format=%s%n%b%x00", f"{old}..{new}", "--",
                                   *GAME_PATHS], cwd=ROOT, text=True, encoding="utf8")
    notes = []
    for line in log.replace("\x00", "").splitlines():
        text = line.strip()
        if not text or text.startswith(("Co-Authored-By:", "Changes from")):
            continue
        if line[:1].isspace() and notes:
            notes[-1] += " " + text
        else:
            notes.append(text)
    return "\n".join(notes)[:MAX_CHANGES]


def history(run, state, commit):
    """Text for the judge: the last successful review's findings, without scores, and later changes."""
    done = [r for r in state.get("reviews", []) if r["scores"]]
    if not done:
        return None
    last = json.loads((run / done[-1]["name"] / "scores.json").read_text(encoding="utf8"))
    lines = [MEMORY + "Earlier findings:"]
    for key in CATEGORIES:
        item = last[key]
        # Reviews from before the comprehensive format had one issue and fix per category.
        for found in item.get("issues") or [{"issue": item.get("issue", ""), "fix": item.get("fix", "")}]:
            if found["issue"].strip():
                lines.append(f"- {key}: {found['issue']} Proposed fix: {found['fix']}")
    lines += ["", "Developer's changes since then:", changes_since(done[-1]["commit"], commit) or "(none listed)"]
    return "\n".join(lines)


def judge(model, files, timeout, memory=None):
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
        if memory:
            content.append({"type": "input_text", "text": memory})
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
        for field in TEXT_FIELDS:
            if not isinstance(item.get(field), str) or not item[field].strip():
                raise ValueError(f"Missing {key} {field}")
        if not isinstance(item.get("issues"), list):
            raise ValueError(f"Missing {key} issues")
        for found in item["issues"]:
            if any(not isinstance(found.get(f), str) or not found[f].strip() for f in ISSUE_FIELDS):
                raise ValueError(f"Incomplete {key} issue")
    for field in ("priorities", "follow_up"):
        if not isinstance(result.get(field), list):
            raise ValueError(f"Missing {field}")
    return result


def report(result):
    """The readable part of report.md."""
    lines = []
    for key in CATEGORIES:
        item = result[key]
        lines += [f"## {key} | {item['score']}/5", f"**Evidence** {item['evidence']}",
                  f"**Strengths** {item['strengths']}", "**Issues**"]
        lines.append("\n".join(f"{n}. {i['issue']} *Impact:* {i['impact']} *Fix:* {i['fix']}"
                               for n, i in enumerate(item["issues"], 1)) or "None observed.")
        lines += [f"**Plan** {item['plan']}", f"**Verification** {item['verification']}",
                  f"**Confidence** {item['confidence']}"]
    lines += ["## Priorities", "\n".join(f"{n}. {p}" for n, p in enumerate(result["priorities"], 1))]
    if result["follow_up"]:
        lines += ["## Earlier findings", "\n".join(
            f"- **{f['status']}** {f['finding']} {f['evidence']}" for f in result["follow_up"])]
    return lines


def save(run, state):
    temp = run / "state.tmp"
    temp.write_text(json.dumps(state, indent=2), encoding="utf8")
    temp.replace(run / "state.json")
    lines = [f"# Garden Guard | {state['next']}", "",
             f"| Review | Commit | {' | '.join(c.capitalize() for c in CATEGORIES)} | Cost |",
             "| --- " * (len(CATEGORIES) + 3) + "|"]
    for review in state.get("reviews", []):
        scores = review["scores"] or ["failed"] * len(CATEGORIES)
        lines.append(f"| [{review['name']}]({review['name']}/report.md) | {review['commit'][:7]} "
                     f"| {' | '.join(map(str, scores))} | ${review['usd']:.2f} |")
    lines += ["", f"Estimated total ${state['spent_usd']:.2f}", ""]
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
    if action == "review" and not subprocess.check_output(
            ["git", "diff", "--name-only", state["commit"], commit, "--", *GAME_PATHS], cwd=ROOT, text=True).strip():
        raise ValueError("The game has not changed since the last review. Commit an improvement first")
    label = "confirmation" if action == "confirm" else action
    folder = run / f"{state['cycle']:02d}-{label}"
    with tempfile.TemporaryDirectory(dir=run) as scratch:
        evidence = Path(scratch) / "evidence"
        files = collect(source, evidence)
        folder.mkdir()
        try:
            move(evidence, folder / "evidence")
        except OSError:
            folder.rmdir()
            raise
    remaining = deadline - time.time()
    if remaining <= 0:
        raise ValueError("Run time exhausted")
    # Count the estimate first, so a call that dies halfway still uses up budget.
    before = state["spent_usd"]
    state.update(next="pending", calls=state["calls"] + 1, commit=commit,
                 spent_usd=before + cfg["estimated_call_usd"])
    save(run, state)
    lines = [f"# {folder.name} | {cfg['model']} | {commit}", "Evidence is in `evidence/` on the computer that ran the review."]
    scores = None
    # Edited builds get the last findings to check. Baselines and confirmations judge with no history.
    memory = history(run, state, commit) if action == "review" else None
    if memory:
        (folder / "memory.md").write_text(memory + "\n", encoding="utf8")
        lines.append("The judge also received [earlier findings and changes](memory.md).")
    try:
        raw = judge(cfg["model"], files, remaining, memory)
        (folder / "response.json").write_bytes(raw)
        spent = cost(cfg["model"], raw)
        if spent is not None:
            state["spent_usd"] = before + spent
            lines.append(f"Estimated cost ${spent:.2f}, run total ${state['spent_usd']:.2f}")
        result = parse(raw)
        (folder / "scores.json").write_text(json.dumps(result, indent=2), encoding="utf8")
        lines += report(result)
        scores = [result[key]["score"] for key in CATEGORIES]
        state["next"] = decide(cfg, state, scores, action == "confirm")
    except Exception as exc:
        state["next"] = "failed"
        lines.append(f"Review failed ({type(exc).__name__}: {exc}). No retry attempted.")
        raise ValueError(lines[-1]) from exc
    finally:
        (folder / "report.md").write_text("\n\n".join(lines) + "\n", encoding="utf8")
        state.setdefault("reviews", []).append(
            {"name": folder.name, "commit": commit, "scores": scores, "usd": state["spent_usd"] - before})
        save(run, state)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--model")
    parser.add_argument("--max-cycles", type=int)
    parser.add_argument("--resume", type=Path, help="Existing run directory")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--evidence", type=Path, help="Submit the prepared review clips and optional screenshots")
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
        run = REVIEWS / (time.strftime("%Y%m%dT%H%M%SZ-", time.gmtime()) + uuid4().hex[:8])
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
