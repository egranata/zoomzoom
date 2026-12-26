"""Test bridge drive and city resets while the map is open in an isolated release."""
import csv
import math
import os
from pathlib import Path
import shutil
import subprocess
from tempfile import TemporaryDirectory

ROOT = Path(__file__).resolve().parents[2]

def point(row):
    return float(row["x"]),float(row["z"])

with TemporaryDirectory(prefix="Missoula review ") as tmp:
    path = Path(tmp)
    app = path / "release"
    shutil.copytree(ROOT / "dist", app)
    env = dict(os.environ, XDG_DATA_HOME=str(path / "data"),
               XDG_CACHE_HOME=str(path / "cache"), XDG_CONFIG_HOME=str(path / "config"))
    replay, record = path / "commands.txt", path / "telemetry.csv"
    invocation = [app / "Drive","--headless","--fixed-fps","60","--","--missoula",
                  "--replay",replay,"--record",record,"--approach"]

    def run(index, keys):
        replay.write_text("".join(k+"\n" for k in keys))
        result = subprocess.run([*invocation,str(index)],cwd=path,env=env,text=True,
                                stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=90)
        if result.returncode or "ERROR:" in result.stdout:
            raise RuntimeError(result.stdout[:2000])
        with record.open(newline="") as stream:
            rows = list(csv.DictReader(stream))
        assert len(rows)==len(keys)
        return rows

    points={8:(3262,-3459),7:(3404,-3785),9:(3174,-4069),6:(-3257,10099)}
    for index in [8,7,9,6]:
        drive=["M"]+[""]*44+["W"]*(800 if index==8 else 280)
        rows=run(index,drive+["R"]*65+[""]*40)
        assert math.dist(point(rows[-1]),points[index])<1.0
        track=rows[43:len(drive)]
        a,b=map(point,(track[0],track[-1]))
        length=math.dist(a,b)
        print(index,a,b,length,"m",set(r['surface'] for r in track))
        assert math.dist(a,points[index])<1.0
        assert length>(228 if index==8 else 24)
        assert all(row["surface"]=="asphalt" for row in track)
