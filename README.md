# Garden Guard

A 3D survivor-like made in **Godot 4.8** (GDScript). Pick one of four garden guardians and hold off waves of the Blight until the Rot King appears, then defeat it.

## Run

Open `project.godot` in Godot 4.8 and press **F5**, or from a terminal:

```
"C:\Program Files\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64.exe" --path .
```

## Controls

| Action | Keyboard | Gamepad |
|---|---|---|
| Move | WASD / Arrow keys | Left stick |
| Jump (land on enemies to stomp them) | Space | A |
| Pause | Esc / P | Start |
| Pick a level-up card | Click, or 1 / 2 / 3 | A |

## Guardians

| Guardian | Role | Weapon → evolution |
|---|---|---|
| Thistle | Bruiser | Thorn Whirl → Bramble Storm (orbiting thorns) |
| Glim | Sharpshooter | Spark Shot → Starfall (homing sparks) |
| Cobble | Tank | Quake Pulse → Earthshaker (area pulses) |
| Lilypip | Jumper | Lily Disc → Lotus Cyclone (piercing discs); biggest stomps |

Weapons evolve when they reach level 5. The Rot King arrives at 3:00; jump to dodge its ground slam.

## Project layout

- `scenes/main.tscn` – entry scene
- `scripts/main.gd` – menus, HUD, overlays, automated test mode
- `scripts/game_world.gd` – a run: spawning, XP, upgrades, boss, effects
- `scripts/player.gd`, `enemy.gd`, `weapon.gd`, `projectile.gd`, `gem.gd` – gameplay
- `scripts/character_model.gd` – all character/enemy models, built from primitive meshes
- `scripts/scenery.gd` – sky, light, island
- `scripts/game_data.gd` – title, guardian stats, weapon names

## Automated test mode

```
# Headless simulated run (guardian 0-3), boss forced at 0:20
Godot_v4.8-stable_win64_console.exe --headless --path . --fixed-fps 60 -- --autotest=0 --seconds=120 --boss

# Also walk through the menus, and save screenshots (needs a window, so no --headless)
Godot_v4.8-stable_win64_console.exe --path . --fixed-fps 60 -- --autotest=0 --seconds=50 --boss --ui --shots=C:/some/folder
```

Extra test flags (after `--`):

| Flag | What it tests |
|---|---|
| `--mortal` | Bot can die (default is invincible) |
| `--frail` | Bot has 1 HP – exercises the death / game-over path |
| `--weakboss` | Boss has 150 HP – exercises the victory path |
| `--hearts` | Drops a heart next to the hurt bot and checks it heals |
| `--keys` | Drives movement/jump through real input actions; presses Esc to pause/unpause; picks level-ups with the `1` key and a mouse click |
| `--crowd` | Starts with ~170 enemies; run without `--headless` and without `--fixed-fps` to measure real FPS |
