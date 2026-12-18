# Garden Guard — AI review and optimization

**Current implementation** — The [local command](../tools/ai_optimize.py) loads configuration, submits prepared evidence to GPT-6.3 Astra and tracks review steps. The diagrams describe the broader design. Automatic game capture, Claude Code editing, test execution and rollback remain separate from this command. CI and releases are unchanged.

The goal is a game that scores **at least 4 out of 5 in every category** on two consecutive evaluations of the same build. Every judge response gets its own report. The default limit is **10 cycles** per run, and a run can finish below target.

## Architecture

The laptop runs the game, collects evidence, enforces limits, applies edits and stores reports. GPT-6.3 Astra evaluates recorded play through the paid OpenAI API. Claude Code edits the game locally using its existing Claude sign-in. Both models use cloud inference. Only the local controller decides whether another cycle may start.

```mermaid
flowchart LR
    subgraph Local["Windows laptop"]
        Settings["Run settings"] --> Controller["Local controller"]
        Controller --> Game["Godot and Playwright"]
        Game --> Evidence["Clips, screenshots, metrics"]
        Controller --> Store[("Local reports and run state")]
        Controller --> Editor["Claude Code in isolated Git worktree"]
        Editor --> Tests["Lint, type checks and tests"]
        Tests --> Controller
    end
    subgraph Models["Cloud inference"]
        Judge["GPT-6.3 Astra judge"]
        Claude["Claude model"]
    end
    Evidence -->|"Selected game evidence and fixed rubric"| Judge
    Judge -->|"Scores and feedback"| Controller
    Editor <-->|"Game code and approved findings"| Claude
    Controller --> Summary["Best tested commit and comparison report"]
    Summary --> Review["Developer review"]
    Review -->|"Approved changes"| PR["GitHub PR and existing CI"]
    PR -->|"Merge into main"| CD["Existing CD and release rules"]
```

The judge gets evidence and the rubric, without previous scores or the target. After an edit it also gets the previous findings and the developer's changes (see [Memory between reviews](#memory-between-reviews)). It has no repository access. The editor receives findings as data and may change game code, assets and relevant tests. It cannot change the rubric, reports, limits, evaluation scenarios, Git hooks or release workflows. The controller checks the diff before accepting a change.

## Workflow

Start with a baseline review of the selected commit. Then allow up to ten **optimize and review** cycles. A passing review triggers one independent confirmation on fresh gameplay from the same build. Confirmation never edits the game or recursively requests another confirmation.

```mermaid
flowchart TD
    Start["Validate settings and create run record"] --> Base["Test and capture baseline"]
    Base --> Judge["Request Astra review"]
    Judge --> Save["Save response and report before any edits"]
    Save --> Valid{"Valid evidence and scores?"}
    Valid -->|No| Stop["Stop and record reason"]
    Valid -->|Yes| Pass{"All four scores at least 4 and checks pass?"}
    Pass -->|Yes| Confirm["Capture fresh play on same build and confirm once"]
    Confirm --> Report["Save separate confirmation report"]
    Report --> Result{"Confirmation result"}
    Result -->|Pass| Success["Target confirmed"]
    Result -->|Invalid| Stop
    Result -->|Below target| Limit
    Pass -->|No| Limit{"Another cycle allowed?"}
    Limit -->|No| Stop
    Limit -->|Yes| Reserve["Persist cycle number and select findings"]
    Reserve --> Edit["One bounded Claude Code edit session"]
    Edit --> Check{"Diff, tests and performance acceptable?"}
    Check -->|No| Reject["Record failure and return to best tested commit"]
    Reject --> Limit
    Check -->|Yes| Commit["Commit candidate and capture gameplay"]
    Commit --> Judge
    Success --> End["Write summary and leave changes for review"]
    Stop --> End
```

The diagram shows the normal decisions. At every stage, cancellation, a deadline, an exhausted budget or a failed report write stops further work. A failed confirmation supplies the next findings. A failed edit uses one cycle even if no judge call follows.

## Limits and configuration

Edit [config/ai_review.toml](../config/ai_review.toml) before a new run. Python 3.11 or later is required. Save the API key outside the repository, in `%USERPROFILE%\.config\garden-guard\.env`, as `OPENAI_API_KEY=...`. An `OPENAI_API_KEY` environment variable takes priority over the file. API usage is billed separately from a ChatGPT subscription and needs prepaid credit.

```toml
[review]
model = "gpt-6.3-astra"
max_cycles = 10
target_score = 4.0
max_stalled_cycles = 5
max_run_minutes = 300
max_edit_minutes = 60
max_judge_cost_usd = 20.00
estimated_call_usd = 2.00
```

Run `python tools/ai_optimize.py --show-config` to inspect effective settings offline. New runs accept `--max-cycles 3` and `--model gpt-6.3-astra` overrides. Zero cycles means baseline only. The model must support the `video_read` tool and structured output. In December 2026, GPT-6.3 Astra is the only OpenAI model that does.

Each request first reserves `estimated_call_usd`. The response's token usage then replaces the reservation, using the `PRICES` table in the command. For a model missing from that table, the estimate is kept. A request starts only if the amount spent plus one estimate fits within `max_judge_cost_usd`, so $20 allows about ten reviews at the default estimate. The estimate has not been measured on full game footage yet. Correct it after the first baseline. Actual charges can differ, and one request can exceed its estimate.

### How Astra reads the evidence

1. The command uploads each clip to the OpenAI Files API with a one-day expiry. Screenshots go inside the request.
2. Astra chooses which parts of each clip to inspect, with frames, audio or both. The prompt asks for full coverage and at least 4 frames per second during action. The saved `response.json` lists every read, so check it when a score looks wrong.
3. The command deletes the uploaded clips, including after a failed review.

### Local review steps

Record the evidence with `python tools/record_review.py <folder>` from the commit to be reviewed. The clips are 30 fps. In each one a bot (`--review` in [autoplay.gd](../scripts/autoplay.gd)) plays like a person: it can be hurt, collects crystals, stomps close enemies, keeps away from crowds, fights bosses from just outside their reach, and steps out of marked danger. Bosses still arrive early. A clip that reaches its time limit just stops; the results screen appears only at a real victory or defeat. The garden clip starts from a blank save and a weapon about to evolve; the others use a scratch save with every guardian unlocked, and map6 weakens the bosses to reach a victory. The player's own save is never touched. The video tool turns each second of video into about four images, and OpenAI refuses a request over 1,500 images, so the clips together must stay under about five and a half minutes. The tool counts this with `ffprobe` before it spends anything. It needs a desktop session, Godot 4.8 and ffmpeg, opens a game window and takes about six minutes. Keep the folder outside the repository, for example `%LOCALAPPDATA%\GardenGuard\evidence\<commit>`.

Start from the commit used to record the evidence. Each submission sends seven clips named `garden-review.mp4`, `phone-review.mp4`, and `map2-review.mp4` through `map6-review.mp4`, plus any matching screenshots listed in `SHOTS`. Use only the intended game captures. The command records the current Git HEAD and cannot verify the origin of the clips.

```powershell
python tools/ai_optimize.py --evidence .\baseline\evidence
# Set $run to the run directory printed above.
python tools/ai_optimize.py --resume $run --begin-edit
# Apply changes, run tests, commit and capture the new build.
python tools/ai_optimize.py --resume $run --evidence .\candidate\evidence
```

The command never edits the game. Someone, or a coding agent, reads `report.md`, makes the changes and commits them.

Use `--begin-edit` only when the command prints `edit`. The edit window includes validation and recording. After an edit, the command refuses to pay for another review until a commit changes the game itself (`GAME_PATHS`). Changes to documents, tests or tools do not count. It compares commits, not clips, so record new clips each time. When it prints `confirm`, submit fresh evidence from the same commit without starting another edit. Stop on a terminal status. Each run keeps its own settings snapshot. Resuming uses that snapshot and rejects overrides. A failed or pending request cannot be replayed automatically.

### Design targets for unattended operation

| Control | Enforcement |
| --- | --- |
| Cycle count | Reserve a numbered cycle on disk **before** starting Claude Code. At 10, finish evaluating the last candidate and stop before starting cycle 11. |
| Judge calls | One baseline plus at most one review per edit and one confirmation per passing build. With 10 cycles, at most 11 ordinary reviews and 11 confirmations. No automatic retries. The cost limit usually stops a run earlier. |
| Time and cost | Bound every process and API call by the remaining wall time. Limit output tokens. Before a judge call, reserve its estimated maximum cost using configured model rates. Stop if the estimate is unavailable or exceeds the remaining allowance. Track actual usage separately. This estimate excludes Claude Code usage. |
| Stalled progress | Stop after the configured number of consecutive cycles without a better eligible build (default 5), including rejected edits. Record why each attempt failed. |
| Restart | One process per run. Persist settings, counters and pending requests before work. Resume with the same limits. Never reset counters or silently repeat an interrupted API request. |
| Review gate | No autonomous merge, release or upload. Push nothing automatically. Present the best tested commit for review, even if the goal is missed. |

**Example:** If the baseline fails and cycle 3 reaches the target, confirm cycle 3 once. If it passes, the run ends with three edit cycles and five reports. If cycle 10 passes but confirmation cannot run within budget, mark it **unconfirmed** and stop.

## Evidence and scoring

Use the same judge model, rubric revision, capture settings and scenario list throughout a run. Compare candidates against the baseline using fixed seeds where supported. Reserve different seeds or routes for confirmation. Keep the same hardware and graphics settings for performance comparisons.

| Category | What the judge evaluates | Evidence to collect |
| --- | --- | --- |
| Core Gameplay & Experience Consistency | Movement, combat readability, difficulty spikes, feedback and fairness | Early play, crowded combat, boss fights, input traces, damage and survival data |
| Content Depth & Replay Value | Meaningful differences in builds, progression, strategy and repeat runs | Contrasting guardians, upgrades, unlock paths, all six maps and repeated runs |
| Interaction, Audiovisuals & Usability | Controls, menu clarity, music, sound cues, HUD readability and accessibility | Audio-enabled clips, screenshots, keyboard and touch sessions, pause and rotation tests |
| 3D Scenes | Composition, lighting, depth, character silhouettes, camera obstruction and visual clarity | Matched desktop and Web camera views, movement across maps and crowded scenes |

Reuse Godot's `--autotest`, `--boss`, `--touch`, `--phone`, `--crowd`, `--level` and `--shots` options and the existing Playwright tests. Add rendered video with game audio. Record real-time frame measurements separately from fixed-FPS simulations. Label simulated devices and distinguish accelerated scenarios from ordinary play.

Score each category from 1 to 5 in half points. The judge gives the highest level that fully fits. The exact wording is in `PROMPT` in the [command](../tools/ai_optimize.py).

| Score | Meaning |
| --- | --- |
| 1 | Severe barriers |
| 2 | Friction in most clips |
| 3 | Functional, with a meaningful flaw in several moments |
| 3.5 | Mostly solid, with a meaningful flaw in particular moments or maps |
| 4 | Polished, with several minor issues a player would notice |
| 4.5 | Polished in every clip, with distinctive strengths and only isolated minor issues |
| 5 | Exceptional in every clip, with no noticeable issue |

For each category the judge returns evidence, strengths, up to five issues (each with its impact on the player and a fix), a plan for reaching the next score level, playtests to verify the changes, and its confidence. It also ranks up to eight priorities across all categories. Scores from different versions of the prompt are not comparable.

### Memory between reviews

Each API request is stateless, so the command supplies the memory itself. A review after an edit also receives:

- the issues and fixes from the last successful review, **without its scores**, and
- the developer's changes since then: the subject and body of each commit that touched `GAME_PATHS`, without `Co-Authored-By` lines, cut to 4,000 characters.

The judge reports on each earlier finding in `follow_up`, as resolved, improved, unchanged, worse or not visible, with evidence. It is told to score only what it observes and not to reward effort. The text it received is saved as `memory.md` next to the report. Baselines and confirmations get no history, so they stay independent checks. Write commit messages that describe what changed for players, because the judge reads them.

A finding must cite a clip timestamp, screenshot or metric. Missing evidence is marked **insufficient** and prevents a pass. Recorded play can reveal repetition or confusing feedback, but cannot establish long-term player enjoyment.

Use the lowest category score first and the four-category mean second to rank eligible builds. For confirmed or contested builds, use the lower score in each category across both reviews. Keep the earlier build on ties. Reject critical defects, failing tests and performance regressions beyond the agreed tolerance. Record trade-offs when one category improves while another falls.

## Reports and audit trail

Each run is stored in [docs/reviews/](reviews/), in a folder named `<UTC-time>-<run-id>`. Its [.gitignore](reviews/.gitignore) lets Git commit only `summary.md`, `report.md`, `scores.json` and `settings.toml`. Clips, screenshots, raw responses and `state.json` stay on the computer that ran the review, and `git clean -x` would delete them. `docs/.gdignore` keeps Godot from importing or exporting anything here.

Commit the reports **after the run ends**. A confirmation must use the same commit as the review before it, so a commit in between blocks it. The repository is public, so pushed reports are too.

Use unique, immutable filenames for each review. Keep the raw response, validated JSON and a readable Markdown report together. Write reports before giving feedback to Claude Code. Never overwrite an earlier evaluation.

```text
<run-id>/
  settings.toml
  state.json
  00-baseline/
    evidence/
    response.json
    scores.json
    report.md
  01-review/
    evidence/
    response.json
    scores.json
    report.md
    changes.md
  01-confirmation/
    evidence/
    response.json
    scores.json
    report.md
  summary.md
```

Each **report.md** includes the run and cycle IDs, timestamp, commit and build hash, model, rubric version, platform, evidence links, four scores, rationale, strengths, prioritized findings, proposed fixes, confidence, missing evidence, test results, token usage and estimated spend. The controller adds deltas against the baseline and previous candidate after scoring. A confirmation gets a full report of its own.

If the judge returns malformed or incomplete feedback, keep the response and produce an error report without inventing scores. If the API fails before responding, record the failure and request ID when available. For a rejected edit, save test logs and the reason even when no review was requested.

The **summary.md** currently shows the status, the scores, commit and cost of each review, and links to the reports. The full design also maps findings to changes and conventional Git commits, compares scores by cycle, identifies the best tested revision, and records the stop reason and remaining issues. Keep this summary current after each cycle so interrupted runs remain reviewable.

## Access and rollout

- Use the local `OPENAI_API_KEY` only in the judge client. Do not set it system-wide, where other tools could spend the credit. Exclude secrets, personal saves, microphone audio and unrelated desktop content from captures and reports. Use scratch profiles for gameplay.
- Use the existing local Claude Code sign-in for edits. Validate availability of the chosen judge model, quota, pricing and capture tools before starting. Record the selected model ID in the run settings.
- First run a baseline-only evaluation to inspect the evidence and report. Next run one cycle to verify editing, testing, rollback and report persistence. Then enable the default 10-cycle allowance.
- Before unattended use, test budget exhaustion, cancellation and resume, malformed feedback, a failed confirmation at the cycle limit, and a rejected edit. Verify that the controller cannot start an eleventh edit with the default settings.
