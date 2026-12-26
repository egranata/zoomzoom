"""Replay reviewer-generated commands through installed game and inspect telemetry."""
import csv
import math
import os
from pathlib import Path
import shutil
import subprocess
from tempfile import TemporaryDirectory

ROOT = Path(__file__).resolve().parents[2]
segments = [("", 50), ("W", 170), ("FQC", 12), ("WP", 25), ("W", 45),
            ("P", 1), ("S", 348), ("W", 180), ("XE", 20),
            ("R", 65), ("", 15), ("C", 5), ("", 35)]
keys = [k for k, duration in segments for _ in range(duration)]


def exercise(path, args, env):
    p = subprocess.run(args, env=env, cwd=path, text=True, timeout=35,
                       stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    print(p.stdout)
    if p.returncode or "ERROR:" in p.stdout:
        raise RuntimeError("Unexpected replay failure")
    with (path / "run log.csv").open(newline="") as source:
        rows = list(csv.DictReader(source))
    if len(rows) != len(keys):
        raise AssertionError((len(rows), len(keys)))
    for index, row in enumerate(rows):
        if set(row["keys"]) != set(keys[index]):
            raise AssertionError((index, row, keys[index]))
        for value in ["x", "y", "z", "mph"]:
            assert math.isfinite(float(row[value]))
        if index:
            assert int(row["tick"]) == int(rows[index-1]["tick"]) + 1
    assert float(rows[219]["mph"]) > 10
    assert rows[216]["camera"] != rows[230]["camera"] == rows[365]["camera"]
    assert rows[216]["camera"] == rows[-1]["camera"]
    assert rows[250]["paused"] != rows[310]["paused"]
    assert len({r["z"] for r in rows[236:300]}) == 1
    assert int(rows[226]["cruise_mph"]) > 10
    assert int(rows[306]["cruise_mph"]) == 0
    assert rows[226]["turn"] == "-1" and rows[226]["flash"] == "true"
    assert rows[318]["flash"] == "false"
    assert rows[840]["handbrake"] == "true" and rows[840]["turn"] == "1"
    assert rows[-1]["turn"] == "0" and rows[-1]["handbrake"] == "false"
    braking = rows[303:650]
    rest = next(i for i,r in enumerate(braking) if abs(float(r["mph"])) < 0.8)
    reverse = next(i for i,r in enumerate(braking) if r["gear"] == "-1")
    assert abs(reverse-rest-21) <= 3
    assert float(rows[645]["z"]) > float(braking[rest]["z"]) + 1
    assert abs(float(rows[-1]["z"])) < 0.2
    assert abs(float(rows[-1]["mph"])) < 1
    print("Validated ticks", len(rows))
    return rows


with TemporaryDirectory(prefix="drive installed ") as folder:
    path = Path(folder)
    shutil.copytree(ROOT / "dist", path / "export")
    replay = path / "buttons held.txt"
    replay.write_text("".join(k + "\n" for k in keys))
    env = dict(os.environ, XDG_DATA_HOME=str(path / "data"),
               XDG_CACHE_HOME=str(path / "cache"), XDG_CONFIG_HOME=str(path / "config"))
    cmd = [path / "export/Drive", "--headless", "--fixed-fps", "60", "--",
           "--replay", replay, "--record", path / "run log.csv"]
    first = exercise(path, cmd, env)
    second = exercise(path, cmd, env)
    for a, b in zip(first, second):
        for k in ["x", "y", "z", "mph"]:
            if abs(float(a[k])-float(b[k])) > 0.05:
                raise AssertionError((k, a, b))
    print("Replay stable across fresh and warm launches")
