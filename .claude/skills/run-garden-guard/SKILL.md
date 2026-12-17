---
name: run-garden-guard
description: Run, start, play, drive, screenshot and test Garden Guard, the Godot 4.8 game in this repo. Use when asked to launch the game, see a change working, take a screenshot of a menu, map, guardian or boss, check phone or touch layout, run its tests, or build the web version.
---

Garden Guard is a Godot 4.8 game. Drive it with
`.claude/skills/run-garden-guard/driver.py`: it starts the real game, sends real key, mouse
and touch events from a list of commands, saves screenshots and reports pass or fail.
Run everything from the repo root. Verified on Windows 11 with Python 3.12, in Git Bash.

## Prerequisites

Godot 4.8 and Python 3 (standard library only). The driver looks for `GODOT_BIN`, then
`godot` on PATH, then `C:\Program Files\Godot_v4.8-stable_win64.exe\`. There is no build
step; on a fresh clone the driver imports the project first.

## Run (agent path)

Play from the title screen to a level-up (about 11 s):

```bash
python .claude/skills/run-garden-guard/driver.py "click PLAY" "click Munch" "click NEXT" \
  "click Easy" "click START" "key D 1.5" "key Space" "check not player.is_on_floor()" "ss play" \
  "until 60 world.awaiting_choice" "ss levelup" "key 1" state
```

Jump straight to any guardian, map and difficulty, here for a boss:

```bash
python .claude/skills/run-garden-guard/driver.py "start plume 2 easy" \
  "eval world.compress_bosses(2.0)" "until 10 world._alive_boss() != null" "wait 2" "ss boss"
```

Phone layout with several fingers:

```bash
python .claude/skills/run-garden-guard/driver.py --phone "tap PLAY" "tap NEXT" "tap START" \
  "wait 0.3" "finger 0 down stick" "finger 0 move 220 330" "wait 0.6" "finger 1 down jump" \
  "ss phone-play" "finger 1 up" "finger 2 down pause" "check paused_overlay"
```

Logic only, no window (about 1 s):

```bash
python .claude/skills/run-garden-guard/driver.py --headless "start glim 5 hard" \
  "eval player.set('god_mode', true)" "down Space" "wait 1.2" "check player.flying" "up Space" state
```

Screenshots go to `<temp>/garden-guard-driver/shots/` (the full path is printed); change it with
`--out DIR`. **Open them and look.** Exit code 0 means every command worked and Godot printed no
errors. The first failing command stops the run and prints the state.

| command | what it does |
|---|---|
| `click TEXT` / `tap TEXT` | Press the first enabled button containing TEXT, with the mouse / a finger |
| `key NAME [SECONDS]` | Press a key, optionally holding it: `key D 1.5`, `key Space`, `key Escape` |
| `down NAME` / `up NAME` | Hold and release a key across other commands |
| `finger ID down stick\|jump\|dash\|pause` | Put a finger on an on-screen control |
| `finger ID down\|move\|up X Y` | Finger anywhere, in game units; `finger ID up` is enough to lift |
| `start GUARDIAN [MAP 1-6] [DIFFICULTY]` | Start a run, skipping menus and locks |
| `wait SECONDS` | Wait in game time |
| `until SECONDS EXPR` | Wait for EXPR to become true, or fail |
| `check EXPR` / `eval EXPR` | Fail unless EXPR is true / print its value |
| `state` | Screen name, visible buttons, and the run's HP, position, kills, level |
| `ss NAME` | Screenshot |

EXPR is a Godot `Expression` that sees `main`, `world` and `player`, so any method in
`scripts/main.gd`, `game_world.gd` or `player.gd` can be called directly, e.g.
`eval world.give_powerup('shield')` or `eval world.add_xp(50)`.

Options: `--headless`, `--phone`, `--size 1024x768`, `--keep-save`, `--timeout N`. With no
commands, they are read from stdin, one per line.

## Run (human path)

```bash
"/c/Program Files/Godot_v4.8-stable_win64.exe/Godot_v4.8-stable_win64_console.exe" --path .
```

Opens the game window and blocks until it is closed. This uses the player's real save.

## Test

```bash
git hook run pre-commit
```

Lint, type checks and unit tests on the **staged** files (setup is in README.md). The game also
has its own simulated runs, which must print `AUTOTEST_DONE` and no `AUTOTEST FAIL`:

```bash
G="/c/Program Files/Godot_v4.8-stable_win64.exe/Godot_v4.8-stable_win64_console.exe"
"$G" --headless --path . --fixed-fps 60 -- --autotest=0 --touch
"$G" --headless --path . --fixed-fps 60 -- --unlocktest
```

Other flags (`--chesttest`, `--flyhold`, `--crowd`...) are in README.md, "Automated test mode".
The browser build and its Playwright test are in `.github/workflows/ci.yml` and `tools/test_web.cjs`.

## Gotchas

- **A fresh save locks 11 of 13 guardians.** The driver uses its own save and clears it each time,
  so `click Glim` then `click NEXT` fails. Use `start glim`.
- **Maps are random.** A bounce mushroom or enemy can land where you walk. For exact movement
  checks run `eval main._empty_arena()` right after `start`; it removes enemies and obstacles.
- **Expressions can't assign.** Use `eval player.set('god_mode', true)`, not `=`.
- **Level-ups pause the game** and swallow keys. After one, use `key 1` or check `world.awaiting_choice`.
- **On touch, level-up cards ignore taps for 0.4 s** on purpose: `wait 0.5` before `tap`.
- **The game follows the last input used.** Any `key` or `click` hides the touch controls.
- **`project.godot` often shows changes you didn't make.** An open Godot editor (.NET version) adds a
  `[dotnet]` section and drops the `.web` renderer line. Don't commit that.

## Troubleshooting

- **`Screenshots need a window: drop --headless`**: headless Godot draws nothing.
- **`No enabled button contains '...'`**: the printed `STATE` line lists the visible buttons;
  `(disabled)` marks ones that can't be pressed, such as NEXT on a locked guardian.
