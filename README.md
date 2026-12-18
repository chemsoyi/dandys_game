# Garden Guard

A 3D survivor-like made in **Godot 4.8** (GDScript). Start with one of two starter guardians, unlock eleven more and hold off waves of the Blight until the map boss appears, then defeat it.

Most of the game code was written with [Claude Code](https://claude.com/claude-code), working within the
rules in [AGENTS.md](AGENTS.md): tests, verification, a review gate and a commit for every change.

## Growing your garden

On the map screen, press **Mode** to cycle through three ways to play.

| Mode | Goal | Progress |
| --- | --- | --- |
| Survival | Defeat the map's bosses | Unlock guardians and plant one flower for each distinct map and difficulty cleared, up to 18 |
| Boss Rush | Defeat three bosses starting with your selected map and following map order, wrapping after map six | Fastest clear per map and difficulty. Between fights you heal up to 15 HP and earn a blessing |
| Endless | Survive waves and recurring bosses | Longest survival per map and difficulty |

Every defeated enemy leaves a flower. Each **Bloom** at 15 more defeats heals up to 5 HP and slows nearby ordinary enemies for two seconds. The home garden on the title screen reflects Survival victories, including earlier saves.

Bosses change phase at 70% and 35% health. Watch the boss bar for the damage multiplier and seconds left to attack. Blessings earned during a slam or charge wait until after the opening.

Pair blessings in either order to unlock an extra effect for that run.

| Pair | Effect |
| --- | --- |
| Stomp damage and max health | Root Mend heals 5 HP on every third consecutive stomp |
| Jump height and ground pound | Cold Snap slows ordinary enemies caught in a pound for two seconds |
| Move speed and dash | Slipstream extends pickup reach to at least nine metres while dashing |

Pause and tap **Music** or **SFX** to cycle that volume in 25% steps. The game remembers both settings.

## Local pre-commit checks

The hook checks a temporary copy of the staged files. It runs code
verification, GDScript lint, Godot import and type checks, Python and Godot unit
tests, and a check for new untyped GDScript calls. CI repeats these checks and
also runs gameplay simulations, browser tests and exports.

Code verification ([`tools/verify_code.py`](tools/verify_code.py)) blocks a commit that adds:

- **Secrets:** API keys, tokens, private keys, passwords written into code, or files like `.env`.
- **Risky calls:** shell commands, `eval`, unsafe deserialization, turned-off TLS checks,
  `${{ }}` inside workflow `run:` scripts.
- **Hallucinated references:** Python imports, functions and `res://` paths that do not exist, tool
  paths in docs and workflows that do not exist, and more untyped GDScript calls than
  [`tools/strict_baseline.json`](tools/strict_baseline.json) allows. Godot can only check that a
  method exists when the value has a type.
- **Possible infinite loops:** `while` loops that never change their condition, and network calls
  without a timeout.

If a finding is intended, add `verify: allow <reason>` in a comment on that line. After removing
untyped calls, run `python tools/verify_code.py --update-baseline` to lower the allowed counts.
Run `python tools/verify_code.py --strict` to check without committing.

Commits made from Claude Code (where `CLAUDECODE=1`) also pass a review gate
([`tools/review_gate.py`](tools/review_gate.py)). The hook blocks code that has not been reviewed
with `/code-review` and `/security-review` and then approved with
`python tools/review_gate.py approve`. Changing the staged code needs a new review. Your own
commits outside Claude Code are not affected.

For a fresh Windows clone with Python and Godot 4.8 installed, run in PowerShell
from the repository root. Set `GODOT_BIN` to the full console executable path
if Godot is outside Program Files and unavailable as `godot` on PATH.

```powershell
python -m venv .git/guard-lint
& .git/guard-lint/Scripts/python.exe -m pip install gdtoolkit==4.8.0
Copy-Item tools/pre_commit.py .git/hooks/pre-commit
git hook run pre-commit
```

The hook is local to this clone. Repeat the copy step after updating the script.

## Builds and releases

In GitHub **Actions**, choose a workflow and click **Run workflow**.

- **CI** tests and builds the selected branch without publishing.
- **CD** runs from `main` only. Leave the version blank for the usual commit rules,
  or enter a new version such as `0.1.0` to publish even without a feature or fix.
  Explicit versions must exceed the current version and use an unused tag.
  A successful release publishes to both GitHub and itch.io.

[CI](https://github.com/chemsoyi/dandys_game/actions/workflows/ci.yml) runs on pull requests
to `main`. It lints GDScript, checks each script with Godot, tests version selection and
saved progress, runs the unlock suite and simulates 15 seconds of gameplay. It then
exports Windows, Linux and Web ZIPs. CI extracts the web ZIP and uses Chromium
to choose a guardian and map, start a run, pause and resume, first with a keyboard and
mouse, then with several fingers on an emulated iPhone, Android phone and iPad.
For desktop, extract the whole platform ZIP and keep the executable beside its PCK file.

[CD](https://github.com/chemsoyi/dandys_game/actions/workflows/cd.yml) runs after every
push to `main`, including merges. It repeats CI on the actual commit before publishing.
Use Conventional Commits, including the final commit title when squash merging.
The largest change since the highest reachable stable `vX.Y.Z` tag wins, starting at `0.0.0`.

- `fix: correct collisions` bumps the patch version.
- `feat(menu): add map selection` bumps the minor version.
- `feat!: change saves` or a `BREAKING CHANGE:` footer bumps the major version.
- Other commits, including `docs:` and `ci:`, do not trigger a release alone.

Run `python tools/next_version.py` to preview the version. Empty output skips publishing.
GitHub creates the tag automatically when the release is published.

The workflow displays the version on the title screen, attaches all three ZIPs to a
GitHub Release, then uses the Actions secret `BUTLER_API_KEY` to update the
`windows`, `linux` and `web` channels on [itch.io](https://chemsoyi.itch.io/garden-guard).
Set the page visibility on itch.io when ready for players. If GitHub published the
release but itch.io deployment failed, go to **Actions → CD → Run workflow** on
`main`. Select **Upload the latest existing GitHub Release to itch.io only** and
leave the version blank. This downloads and verifies all three ZIPs from the latest
published release, skips building and tagging, and uploads them with the original version.

## Play in a browser

After the first Web upload, open **Edit game** on itch.io. Set **Kind of project**
to **HTML**, mark the `web` upload as **This file will be played in the browser**,
and leave Windows and Linux as downloads. Use a 1280 × 720 embed with fullscreen
enabled. Tick **Mobile friendly** and set its orientation to **Landscape** so phones
and tablets can play. Save and try **Run game** on the project page. Later releases update the
same channel. See [Butler's HTML instructions](https://itch.io/docs/butler/pushing.html).

The single-threaded build needs WebGL 2 and a touch screen, keyboard or gamepad. It uses the
Compatibility renderer with shadows, glow, SSAO and MSAA disabled. For a local
preview, install Godot 4.8 export templates, create `build/web` and an empty
`build/.gdignore`, then run these commands and visit <http://127.0.0.1:8000/>.

```sh
godot --headless --export-release Web build/web/index.html
python -m http.server 8000 --bind 127.0.0.1 --directory build/web
```

### Phones and tablets

The same Web build plays on iPad, iPhone and Android browsers, held sideways. Touch
controls appear on the first touch and hide when a key, mouse or gamepad is used. Small
screens get larger text and compact menus. The 3D picture is drawn at about 1280x720 to
stay fast, and a little lower if the frame rate drops. Switching apps pauses the game.
iPhones have no full-screen button because Safari doesn't offer it there. Progress is
saved in each browser separately.

To try it on your own device before releasing, put both on the same Wi-Fi, run the server
above with `--bind 0.0.0.0` and open `http://<your computer's IP address>:8000/`.

## Run

Open `project.godot` in Godot 4.8 and press **F5**, or from a terminal:

```
"C:\Program Files\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64.exe" --path .
```

## Controls

| Action | Keyboard | Gamepad | Touch |
|---|---|---|---|
| Move | WASD / Arrow keys | Left stick | Left thumb, anywhere on the left side |
| Jump (land on enemies to stomp them) | Space / Enter | A | JUMP |
| Ground pound (while in the air) | Space / Enter | A | JUMP |
| Fly – Glim, Buzzby and Plume (hold in the air) | Hold Space / Enter | Hold A | Hold JUMP |
| Dash (brief invulnerability, hits enemies) | Shift / K | B | DASH |
| Rotate camera 45° | Q / E | LB / RB | Swipe the right side |
| Pause | Esc / P | Start | Pause button |
| Music on/off | M | | Pause menu |
| Pick a level-up card | Click, or 1 / 2 / 3 | A | Tap |

## Guardians

| Guardian | Role | Weapon → evolution | Skill |
|---|---|---|---|
| Wriggle (worm) | Digger | Mud Burst → Mudslide (mud erupts under the nearest enemy, one at a time; cracks Barkback armour) | – |
| Munch (caterpillar) | Spinner | Silk Shot → Cocoon Storm (sticky silk that slows enemies to half speed) | – |
| Thistle | Bruiser | Thorn Whirl → Bramble Storm (orbiting thorns) | – |
| Glim | Sharpshooter | Spark Shot → Starfall (homing sparks) | **Flight** – hold Jump in mid-air to fly, up to 10 s (let go to drop; meter recharges on the ground) |
| Cobble | Tank | Quake Pulse → Earthshaker (area pulses) | – |
| Lilypip | Jumper | Lily Disc → Lotus Cyclone (piercing discs) | Biggest jumps and stomps. **Gobble** – every 10 s, automatically snaps up the nearest enemy with its long tongue and heals 10 HP (not bosses) |
| Puffcap | Alchemist | Toxic Cloud → Plague Garden (lingering poison clouds) | **Regrowth** – slowly regenerates HP |
| Zephyr | Skyrunner | Gust Twister → Hurricane (tornadoes that drag enemies in) | **Updraft** – double jump |
| Prickle | Defender | Needle Burst → Cactus Bloom (needles in every direction) | **Spiny** – enemies that touch it get pricked; 25% less contact damage |
| Buzzby | Pollinator | Pollen Zap → Hive Storm (zaps that chain from enemy to enemy) | **Nectar Sense** – 2.5× pickup range and +25% XP. **Flight** like Glim (hold Jump, up to 10 s). **Sting** – when an enemy comes inside the dashed yellow ring (2.5 m) around Buzzby, it is stung and defeated at once; recharges in 15 s (not bosses) |
| Sprig | Skirmisher | Maple Key → Autumn Gale (spinning seeds that fly out and come back) | **Quickstep** – dash recharges twice as fast and hits a wider path |
| Gourdon | Bombardier | Seed Bomb → Pumpkin Barrage (lobbed bombs that explode on landing) | **Second Bloom** – once per run, survives a fatal hit with half HP and a blast |
| Plume (robin) | Sentinel | Feather Fan → Feather Tempest (fans of piercing feathers) | 260 HP, the most of anyone. **Flight** like Glim, but up to 30 s. **Peck** – every 3 s, pecks an enemy inside the small dashed red ring (1.5 m), defeating it at once; bosses can be pecked too but only take 70 damage |

### Unlocking guardians

Both starters are available immediately. Select a locked card to see its goal. Wins and losses
in all modes count toward personal challenges. Map challenges require Survival wins on any
difficulty. Restarting or leaving a run early does not count. Existing unlocks and map clears carry over.

| Guardian | How to unlock |
|---|---|
| Wriggle / Munch | Available immediately |
| Thistle | Survive 60 seconds in one run |
| Glim | Clear Sunny Garden |
| Cobble | Defeat 100 enemies across runs |
| Lilypip | Stomp 20 enemies across runs |
| Puffcap | Clear Moonlit Grove |
| Zephyr | Clear Frosty Peaks |
| Prickle | Clear Sunset Dunes |
| Buzzby | Survive 60 seconds in two runs as Glim |
| Sprig | Clear three different maps |
| Gourdon | Clear Ember Volcano |
| Plume | Clear all six maps |

Progress is saved in `user://progress.cfg`; delete it to start over.

For Glim, Buzzby and Plume, a quick tap of Jump in mid-air is the ground pound (holding it flies). For Zephyr, a further Jump press after the double jump is the ground pound.

## Maps and difficulty

After choosing a guardian you pick a map and a difficulty (**Easy / Medium / Hard** – enemy health, damage, spawn rate and your HP all change). Clears are counted per map and difficulty (they unlock guardians), and winning offers **Next Map**.

| # | Map | Hazard | Boss(es) |
|---|---|---|---|
| 1 | Sunny Garden | – | Rot King |
| 2 | Frosty Peaks | Slippery ice; blizzard gusts shove you downwind (shelter behind a pillar) | Frost Golem (ice boulder volleys + slam) |
| 3 | Sunset Dunes | Quicksand pits slow you; Sand Burrowers open the map | Magma Beetle (telegraphed charges, fire trail) |
| 4 | Moonlit Grove | Night; bounce mushrooms; a wandering moonbeam gives +40% damage inside it | Luna Moth |
| 5 | Ember Volcano | Lava pools, meteor showers, and three vents that erupt in turn (lure Blight onto them) | Magma Beetle |
| 6 | Blight Core | Meteor showers; three Blight Pylons call in Blight until broken (the last drops a chest) | Blight Eye |

Sidestep the Dune Scorpion’s line of stings. Stay inside the Luna Moth’s hollow ring or move outside it.
Against the Blight Eye, move between the arms of the cross. The next cross rotates 45 degrees.
Endless cycles through all six bosses starting on the selected map.

Weapons evolve when they reach level 5. Swarms are announced (horn + on-screen warning) at 0:40, 1:20, 2:00 and 2:40. Bosses arrive at 3:00 (Blight Core starts at 2:30); solid red circles and lanes on the ground warn of their attacks. Thrown shots (spores, ice boulders) are marked by a dashed ring in their own colour, with a reticle that closes in as they fall.

While airborne, a dotted arc shows your jump and a cross marks the landing spot – it turns gold when you're about to stomp an enemy, red when you'd land in an attack. The gold ring and yellow arrow always mark your guardian; the ring points at your centre (the point attacks test) and flashes red while you stand inside a warned attack.

### Moves and tricks

- **Stomp combos** – chain stomps without touching the ground. Damage grows (up to 3×), every 3rd stomp drops bonus crystals, every 5th sends out a shockwave, and landing pays out bonus XP.
- **Ground pound** – press jump in mid-air to slam down. The higher you fall, the bigger the shockwave.
- **Bounce mushrooms** – land on the red toadstools to launch high into the air. Ground-pound onto one for a *super bounce*.
- **Pillars** – climb the grassy stone pillars to get above the crowd (Spore Spitters will still lob bombs at you).
- **Treasure chests** – dropped by Bramble Ogres (22.5%), Barkbacks (7.5%), Spitters (3.75%), and by each Blight Core boss except the last. Each one is a gamble:
  - 60%: a 10-second power-up – **Frenzy** (2.5× attack speed), **Magnet** (all crystals fly to you), **Giant** (grow and crush everything), **Swift** (run 60% faster), **Shield** (a bubble blocks all damage) or **Lucky** (crystals give double XP).
  - 40%: an 8-second curse – **Sluggish** (move at 60% speed), **Jammed** (weapon attacks at half speed), **Fragile** (take 50% more damage), **Tired** (can't dash), **Heavy** (jumps are about half as high) or **Swarmed** (enemies spawn twice as fast).

### The Blight

| Enemy | Notes |
|---|---|
| Blightling | Basic slime |
| Thorn Beetle | Fast |
| Spore Spitter | Keeps its distance, swells with a "!" and lobs bombs – watch for the dashed green landing ring |
| Bramble Ogre | Elite with a green aura; tough, may drop a chest |
| Puffbomb | Runs at you, lights its fuse (red circle) and explodes – the blast hurts other Blight too |
| Barkback | Armoured turtle: weapons do 25% damage, but stomps, pounds and dashes hit fully |
| Gloomwisp | Flying ghost; floats through pillars and rises to reach you on top of them |
| Gloop | Big slime that splits into three Blightlings when popped |
| Sand Burrower | Tunnels toward you as a mound (can't be hit), erupts out of a red circle, then stays out to be hit or stomped |
| Blight Pylon | Stationary crystal on the Blight Core that calls in more Blight until broken |

Which enemies appear (and when) depends on the map – the map screen lists them.

## Audio

All music and sound effects are original and synthesised by [tools/gen_audio.py](tools/gen_audio.py) (Python standard library only). To regenerate `audio/`:

```
python tools/gen_audio.py
```

## Project layout

See [docs/architecture.md](docs/architecture.md) for how the pieces fit together and the
development workflow.

- `scenes/main.tscn` – entry scene
- `scripts/main.gd` – menus, HUD, overlays, automated test mode
- `scripts/game_world.gd` – a run: spawning, crowds, XP, upgrades, bosses, effects, camera
- `scripts/player.gd`, `weapon.gd`, `guardian_power.gd` – the guardian, its weapon and its CAST ability
- `scripts/enemy.gd`, `enemy_shot.gd`, `crowd_nav.gd` – Blight and bosses, thrown shots, steering round platforms
- `scripts/map_events.gd` – each map's opening wave and its own problem (gusts, moonbeam, vents, pylons)
- `scripts/zone.gd`, `projectile.gd`, `gem.gd`, `chest.gd` – lingering areas, weapon shots, pickups, chests
- `scripts/character_model.gd` – all character/enemy models, built from primitive meshes
- `scripts/hero_anim.gd` – per-guardian walk / idle / flight animation
- `scripts/scenery.gd`, `ground_detail.gd`, `arena_layout.gd` – sky, island and themes; floor detail and platform edges; per-map platform plans and landmarks
- `scripts/touch_controls.gd`, `run_ui.gd`, `boss_marker.gd`, `message_queue.gd` – touch controls, blessing art and coach, off-screen boss arrow, centre messages
- `scripts/audio.gd` – sound effects and music (`Sfx.play(...)`, `Sfx.music(...)`)
- `scripts/game_data.gd` – guardians, unlock rules, weapons, difficulties and maps
- `scripts/progress.gd` – saved clears, unlocks and mastery
- `scripts/autoplay.gd` – the review bot and test-mode options
- `audio/` – generated music loops and sound effects (`tools/gen_audio.py`)
- `tests/` – Godot unit tests; `tools/` – build, release, review and pre-commit tooling with their tests

## Automated test mode

```
# Headless simulated run (guardian 0-12), boss forced at 0:20
Godot_v4.8-stable_win64_console.exe --headless --path . --fixed-fps 60 -- --autotest=0 --seconds=120 --boss

# Also walk through the menus, and save screenshots (needs a window, so no --headless)
Godot_v4.8-stable_win64_console.exe --path . --fixed-fps 60 -- --autotest=0 --seconds=50 --boss --ui --shots=C:/some/folder
```

Extra test flags (after `--`):

| Flag | What it tests |
|---|---|
| `--mortal` | Bot can die (default is invincible) |
| `--frail` | Bot has 1 HP – exercises the death / game-over path |
| `--weakboss` | Boss has 80 HP for victory testing |
| `--rush` or `--endless` | Run the selected alternative mode with `--autotest` |
| `--hearts` | Drops a heart next to the hurt bot and checks it heals |
| `--keys` | Drives movement/jump through real input actions; presses Esc to pause/unpause; picks level-ups with the `1` key and a mouse click |
| `--touch` | Plays with simulated fingers: joystick, JUMP, DASH, camera swipe, pause button, level-up cards, losing focus, switching to a key and back |
| `--phone` | Scales the screen as a phone browser would; with `--touch --ui` also checks that the card strip scrolls. Add `--resolution 844x390` before `--` to see it |
| `--flyhold` | Holds / taps the real Jump action to check hold-to-fly and tap-to-pound (use with Glim `3`, Buzzby `9` or Plume `12`) |
| `--chesttest` | Applies every chest buff and curse in turn and checks each one works |
| `--unlocktest` | Runs the unlock rules on a scratch save and checks each one (no game is played) |
| `--lockview` | Menus use a blank scratch save, so `--ui` shows the first-visit starter screen and locks |
| `--crowd` | Starts with ~170 enemies; run without `--headless` and without `--fixed-fps` to measure real FPS |
| `--stomper` | Bot chases enemies and stomps them, to exercise combos, chests and power-ups |
| `--level=N` | Map 0–5 (default 0) |
| `--difficulty=easy\|medium\|hard` | Difficulty (default medium) |

`--autotest=N` picks the guardian (0–12, in select-screen order; test runs ignore locks). With `--boss`, a map's bosses arrive at 0:20, 0:40, 1:00.
