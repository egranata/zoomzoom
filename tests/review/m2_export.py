"""Independent black-box replay of four starts and in-session map controls."""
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

    def run(index, keys, reject=False):
        replay.write_text("".join(k+"\n" for k in keys))
        result = subprocess.run([*invocation,str(index)],cwd=path,env=env,text=True,
                                stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=90)
        if reject:
            assert result.returncode>0 and "approach" in result.stdout, result.stdout
            return
        if result.returncode or "ERROR:" in result.stdout:
            raise RuntimeError(result.stdout[:2000])
        with record.open(newline="") as stream:
            rows = list(csv.DictReader(stream))
        assert len(rows)==len(keys)
        return rows

    starts=[]
    for index in range(1,5):
        rows=run(index,[""]*45+["W"]*800)
        p=point(rows[42])
        starts.append(p)
        closest=min(range(len(rows)),key=lambda i: math.hypot(*point(rows[i])))
        distance=math.hypot(*point(rows[closest]))
        final=point(rows[-1])
        print(index,p,"closest",distance,"at tick",closest,"finish",final)
        assert math.hypot(*p)>40 and distance<15 and closest<len(rows)-40
        assert p[0]*final[0]+p[1]*final[1]<0
        assert all(r["surface"]=="asphalt" for r in rows[40:closest+20])
    assert all(math.dist(starts[i],starts[j])>40 for i in range(4) for j in range(i))
    rows=run(1,["M"]+[""]*40+["W"]*125+["R"]*65+[""]*40)
    assert math.dist(starts[0],point(rows[-1]))<0.5
    for invalid in ["0","10","2x"]:
        run(invalid,["W"],True)
    print("M2 release review passed")
