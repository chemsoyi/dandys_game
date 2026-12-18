"""Record the clips and screenshots that ai_optimize.py sends to the judge.

Usage: python tools/record_review.py OUTPUT_DIR
Needs a desktop session (Godot opens a window), Godot 4.8 and ffmpeg. Takes about five minutes.
"""
import os
from contextlib import contextmanager
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
FPS = 30
# The bot plays like a person (--review): it can be hurt, collects crystals, stomps close enemies
# and steps out of danger. Bosses still arrive early (--boss). Saves are scratch copies.
PLAY = ["--review", "--boss"]
# name: (guardian index, map index, seconds of play, Godot options, game options)
SCENARIOS = {
    # A new player's first visit: starter choice, locked guardians, and a weapon about to evolve.
    "garden": (0, 0, 75, [], [*PLAY, "--lockview", "--evolve"]),
    "phone": (1, 0, 0, [], ["--touch", "--phone", "--fullsave"]),
    "map2": (3, 1, 50, [], [*PLAY, "--fullsave"]),
    "map3": (5, 2, 50, [], [*PLAY, "--fullsave"]),
    "map4": (9, 3, 50, [], [*PLAY, "--fullsave"]),
    "map5": (12, 4, 50, [], [*PLAY, "--fullsave"]),
    # All three bosses in turn, weakened so the run ends in a victory.
    "map6": (10, 5, 75, [], [*PLAY, "--fullsave", "--weakboss"]),
}
# The movie writer records at the project's window size, ignoring --resolution, so a phone-shaped
# recording needs a window override. Godot reads override.cfg from the project folder.
WINDOWS = {"phone": (844, 390)}
OVERRIDE = ROOT / "override.cfg"


@contextmanager
def window(name):
    size = WINDOWS.get(name)
    if size is None:
        yield
        return
    if OVERRIDE.exists():
        raise RuntimeError(f"Remove {OVERRIDE} first; the phone recording needs its own")
    OVERRIDE.write_text("[display]\n\nwindow/size/window_width_override=%d\nwindow/size/window_height_override=%d\n"
                        % size, encoding="utf8")
    try:
        yield
    finally:
        OVERRIDE.unlink()


def godot():
    engine = os.environ.get("GODOT_BIN") or shutil.which("godot")
    if not engine and os.name == "nt":
        engine = Path(os.environ["ProgramFiles"]) / "Godot_v4.8-stable_win64.exe/Godot_v4.8-stable_win64_console.exe"
    if not engine or not Path(engine).is_file():
        raise RuntimeError("Set GODOT_BIN to the Godot 4.8 executable path.")
    return str(engine)


def commands(name, movie, shots, engine="godot"):
    guardian, level, seconds, engine_args, game_args = SCENARIOS[name]
    play = [f"--seconds={seconds}"] if seconds else []
    record = [engine, "--path", str(ROOT), *engine_args, "--write-movie", str(movie), "--fixed-fps", str(FPS),
              "--", f"--autotest={guardian}", f"--level={level}", "--ui", *game_args, *play, f"--shots={shots}"]
    clip = movie.parent / f"{name}-review.mp4"
    compress = ["ffmpeg", "-v", "error", "-y", "-i", str(movie), "-c:v", "libx264", "-preset", "medium",
                "-crf", "26", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "96k", "-movflags", "+faststart",
                str(clip)]
    return record, compress


def clean(log):
    """The run finished, every check passed and Godot logged no error while it played.

    Godot reports leaked resources at exit, after AUTOTEST_DONE, so only the run itself counts."""
    run, done, _ = log.partition("AUTOTEST_DONE")
    return bool(done) and "AUTOTEST FAIL" not in run and "ERROR" not in run


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    out = Path(sys.argv[1]).resolve()
    out.mkdir(parents=True, exist_ok=True)
    engine = godot()
    with tempfile.TemporaryDirectory() as scratch:
        for name in SCENARIOS:
            movie = out / f"{name}.avi"
            record, compress = commands(name, movie, out / name, engine)
            print(f"Recording {name}", flush=True)
            log = Path(scratch) / f"{name}.log"
            with log.open("w", encoding="utf8") as file, window(name):
                subprocess.run(record, stdout=file, stderr=subprocess.STDOUT, check=True, timeout=600)
            text = log.read_text(encoding="utf8", errors="replace")
            if not clean(text):
                print(text, file=sys.stderr)
                raise RuntimeError(f"The {name} run did not finish cleanly")
            subprocess.run(compress, check=True, timeout=600)
            movie.unlink()
    print(out)


if __name__ == "__main__":
    try:
        main()
    except (OSError, RuntimeError, subprocess.SubprocessError) as error:
        sys.exit(f"Recording failed: {error}")
