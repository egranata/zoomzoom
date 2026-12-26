"""Measure rendered frame intervals on the three M3.5 routes with local assets."""
import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path

from m35_drives import ROOT, path


def profile(region):
    with tempfile.TemporaryDirectory() as home:
        route = Path(home) / "route.json"
        route.write_text(json.dumps(path(region)))
        command = [
            ROOT / "dist/Drive", "--audio-driver", "Dummy", "--resolution", "960x540",
            "--disable-vsync", "--fixed-fps", "10", "--script", ROOT / "tests/m35_drive.gd",
            "--", "--menu" if region == "seattle" else "--missoula",
            "--profile-stream", "--measure-render", route,
        ]
        result = subprocess.run(command, env=dict(os.environ, XDG_DATA_HOME=home),
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                text=True, timeout=600)
        if result.returncode or "ERROR:" in result.stdout:
            raise RuntimeError(result.stdout[:1000])
        data = json.loads(next(line[7:] for line in result.stdout.splitlines() if line.startswith("RESULT ")))
        del data["samples"]
        print(region, json.dumps(data), flush=True)
        assert data["frames"] and data["video_bytes"] and not data["attempts"]


if __name__ == "__main__":
    for region in sys.argv[1:] or ("seattle", "mission", "bitterroot"):
        profile(region)
