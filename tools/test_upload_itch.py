import subprocess
import unittest
from unittest.mock import call, patch

from upload_itch import upload


def failure(message):
    return subprocess.CompletedProcess(["butler"], 1, message)


@patch("builtins.print")
@patch("upload_itch.time.sleep")
@patch("upload_itch.subprocess.run")
class UploadTests(unittest.TestCase):
    def test_timeout_retries_same_release_and_channel(self, run, sleep, _print):
        run.side_effect = [
            failure('creating build on remote server: Post "https://api.itch.io/wharf/builds": context deadline exceeded'),
            subprocess.CompletedProcess(["butler"], 0, "success"),
        ]
        upload("web", "0.3.0")
        sleep.assert_called_once_with(10)
        first, second = run.call_args_list
        self.assertEqual(first, second)
        command = first.args[0]
        self.assertIn("chemsoyi/garden-guard:web", command)
        self.assertEqual(command[command.index("--userversion") + 1], "0.3.0")
        self.assertIn("--if-changed", command)

    def test_auth_failure_stops_immediately(self, run, sleep, _print):
        run.return_value = failure("HTTP 401 Unauthorized")
        with self.assertRaises(subprocess.CalledProcessError):
            upload("linux", "0.3.0")
        sleep.assert_not_called()
        run.assert_called_once()

    def test_outage_stops_after_four_attempts(self, run, sleep, _print):
        run.return_value = failure("HTTP 503 Service Unavailable")
        with self.assertRaises(subprocess.CalledProcessError):
            upload("windows", "0.3.0")
        self.assertEqual(run.call_count, 4)
        self.assertEqual(sleep.call_args_list, [call(10), call(30), call(60)])
