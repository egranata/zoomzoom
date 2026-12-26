"""Compare identical input trajectories in a cold, relocated release with and without M."""
from pathlib import Path
from tempfile import TemporaryDirectory
import csv
import os
import shutil
import subprocess
import time

ROOT = Path(__file__).resolve().parents[2]
with TemporaryDirectory(prefix="Drive Lolo road review ") as tmp:
    base = Path(tmp)
    shutil.copytree(ROOT / "dist", base / "release")
    env = dict(os.environ, XDG_DATA_HOME=str(base / "data"),
               XDG_CACHE_HOME=str(base / "cache"), XDG_CONFIG_HOME=str(base / "config"))
    def drive(index, show):
        playback = base / "drive.txt"
        record = base / "log.csv"
        playback.write_text(("M" if show else "") + "\n" * 30 + "W\n"*360 + "X\n"*220)
        start = time.monotonic()
        p = subprocess.run([base / "release/Drive", "--headless","--fixed-fps","60",
                            "--","--missoula","--approach",str(index),
                            "--replay", playback,"--record",record], cwd=base, env=env,
                           capture_output=True, text=True, timeout=90)
        if p.returncode or "ERROR:" in p.stdout+p.stderr:
            raise RuntimeError((p.stdout+p.stderr)[:1500])
        with record.open(newline="") as f:
            trace = list(csv.DictReader(f))
        assert len(trace)==610
        assert float(trace[340]["mph"])>10 and trace[80]["surface"]=="asphalt"
        assert float(trace[30]["z"])>(100 if index==5 else 7400)
        print("Approach",index,"map",show,"simulation + startup",round(time.monotonic()-start,2),"s")
        return trace

    for idx in [5,6]:
        seen = drive(idx,True)
        hidden = drive(idx,False)
        for a,b in zip(seen,hidden,strict=True):
            assert all(abs(float(a[k])-float(b[k]))<0.02 for k in ("x","y","z","mph"))
    print("Identical trajectories to 2 cm / .02 mph tolerance")
