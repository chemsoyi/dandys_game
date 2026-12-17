import os
from pathlib import Path
import shutil
import subprocess
import sys
import unittest

ROOT = Path(__file__).resolve().parent.parent
DRIVER = ROOT / ".claude/skills/run-garden-guard/driver.py"
WINDOWS_GODOT = Path("C:/Program Files/Godot_v4.8-stable_win64.exe/Godot_v4.8-stable_win64_console.exe")


@unittest.skipUnless(os.environ.get("GODOT_BIN") or shutil.which("godot") or WINDOWS_GODOT.is_file(), "needs Godot")
class DriverTest(unittest.TestCase):
    def drive(self, *commands):
        return subprocess.run([sys.executable, str(DRIVER), "--headless", *commands], timeout=300,
                              capture_output=True, text=True, encoding="utf-8")

    def test_plays_from_the_menu(self):
        run = self.drive("click PLAY", "click NEXT", "click START", "key Space", "check not player.is_on_floor()")
        self.assertEqual(run.returncode, 0, run.stdout + run.stderr)

    def test_a_failed_command_fails_the_run(self):
        self.assertEqual(self.drive("click NO SUCH BUTTON").returncode, 1)


if __name__ == "__main__":
    unittest.main()
