"""Drive Garden Guard from a list of commands. See SKILL.md beside this file.

python driver.py [--headless] [--phone] [--size WxH] [--keep-save] [--out DIR] "command" ...

Each command is one quoted argument; with none, commands are read from stdin, one per line.
Exits 0 only if every command worked and Godot printed no errors.
"""
import argparse
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
WORK = Path(tempfile.gettempdir()) / "garden-guard-driver"


def find_godot():
    found = os.environ.get("GODOT_BIN") or shutil.which("godot")
    if not found and os.name == "nt":
        found = Path(os.environ["ProgramFiles"]) / "Godot_v4.8-stable_win64.exe/Godot_v4.8-stable_win64_console.exe"
    if not found or not Path(found).is_file():
        sys.exit("Set GODOT_BIN to the Godot 4.8 executable (the _console one on Windows).")
    return str(found)


def main():
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--headless", action="store_true", help="no window; faster, but no screenshots")
    ap.add_argument("--phone", action="store_true", help="phone-sized window and scaling")
    ap.add_argument("--size", help="window size, default 1280x720 (844x390 with --phone)")
    ap.add_argument("--keep-save", action="store_true", help="keep progress from the last driver run")
    ap.add_argument("--out", type=Path, default=WORK / "shots", help="screenshot folder")
    ap.add_argument("--timeout", type=int, default=110, help="real seconds before giving up")
    ap.add_argument("commands", nargs="*")
    a = ap.parse_args()
    commands = a.commands or [s.strip() for s in sys.stdin if s.strip() and not s.startswith("#")]

    # Godot keeps user:// under these folders, so the player's own save is never touched.
    data = WORK / "data"
    data.mkdir(parents=True, exist_ok=True)
    a.out.mkdir(parents=True, exist_ok=True)
    env = dict(os.environ, APPDATA=str(data), XDG_DATA_HOME=str(data))
    if not a.keep_save:
        for save in data.rglob("*.cfg"):
            save.unlink()

    godot = find_godot()
    if not (ROOT / ".godot/global_script_class_cache.cfg").is_file():
        print("First run: importing the project", flush=True)
        subprocess.run([godot, "--headless", "--path", str(ROOT), "--import"], env=env, timeout=300,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    size = a.size or ("844x390" if a.phone else "1280x720")
    cmd = [godot, "--path", str(ROOT), "--fixed-fps", "60", "--resolution", size]
    cmd += ["--headless"] if a.headless else ["--disable-vsync"]
    cmd += ["-s", (HERE / "driver.gd").as_posix(), "--",
            a.out.resolve().as_posix(), "phone" if a.phone else "desktop", *commands]
    try:
        run = subprocess.run(cmd, env=env, timeout=a.timeout, stdout=subprocess.PIPE,
                             stderr=subprocess.STDOUT, text=True, encoding="utf-8", errors="replace")
    except subprocess.TimeoutExpired as late:
        print((late.stdout or b"").decode("utf-8", "replace"))
        sys.exit(f"Timed out after {a.timeout} s")
    print(run.stdout)
    sys.exit(0 if run.returncode == 0 and "DRIVER_DONE" in run.stdout and "ERROR:" not in run.stdout else 1)


if __name__ == "__main__":
    main()
