"""Publish each verified ZIP independently, retrying temporary network failures."""
import os
import re
import subprocess
import time


TRANSIENT = re.compile(
    r"context deadline exceeded|i/o timeout|connection (?:reset|refused)|"
    r"temporary failure in name resolution|TLS handshake timeout|"
    r"too many requests|bad gateway|service unavailable|gateway timeout|"
    r"(?:HTTP(?:/\S+)?|status(?: code)?)[: ]+(?:429|500|502|503|504)\b",
    re.IGNORECASE,
)


def upload(platform, version):
    command = [
        "tools/linux-amd64/butler", "--context-timeout=60", "push",
        f"GardenGuard-{platform}.zip", f"chemsoyi/garden-guard:{platform}",
        "--userversion", version, "--if-changed",
    ]
    delays = (10, 30, 60)
    for attempt in range(len(delays) + 1):
        print(f"Uploading {platform} v{version}, attempt {attempt + 1}", flush=True)
        result = subprocess.run(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                text=True, errors="replace")
        print(result.stdout, flush=True)
        if result.returncode == 0:
            return
        if attempt == len(delays) or not TRANSIENT.search(result.stdout):
            result.check_returncode()
        print(f"::warning::Retrying {platform} in {delays[attempt]} seconds", flush=True)
        time.sleep(delays[attempt])


if __name__ == "__main__":
    for channel in ("windows", "linux", "web"):
        upload(channel, os.environ["VERSION"])
