"""Replay named starts and verify recovery to the chosen start."""
import csv
import math
import os
from pathlib import Path
import shutil
import subprocess
from tempfile import TemporaryDirectory

ROOT=Path(__file__).resolve().parents[2]
LANDMARKS={"limits":(-836.21,423.69),"crossings":(3613.4,-4271.8),"coffee":(2816.35,-4622.14)}

def point(row):
    return float(row["x"]),float(row["z"])

with TemporaryDirectory(prefix="Scenery review ") as tmp:
    path=Path(tmp)
    app=path/"local release"
    shutil.copytree(ROOT/"dist",app)
    env=dict(os.environ,XDG_DATA_HOME=str(path/"data"),XDG_CACHE_HOME=str(path/"cache"),
             XDG_CONFIG_HOME=str(path/"config"))
    replay,record=path/"sequence.txt",path/"telemetry.csv"

    def run(options,keys,reject=False):
        replay.write_text("".join(k+"\n" for k in keys))
        record.unlink(missing_ok=True)
        result=subprocess.run([app/"Drive","--headless","--fixed-fps","60","--","--replay",
                               replay,"--record",record,*options],cwd=path,env=env,
                              text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=90)
        if reject:
            assert result.returncode>0 and "start" in result.stdout.lower(),result.stdout
            return
        if result.returncode or "ERROR:" in result.stdout:
            raise RuntimeError(result.stdout[:1500])
        with record.open(newline="") as stream:
            rows=list(csv.DictReader(stream))
        assert len(rows)==len(keys)
        return rows

    off_road=[]
    for name,target in LANDMARKS.items():
        keys=[""]*35+["W"]*225+["R"]*65+[""]*35+[""]*90
        rows=run(["--missoula","--start",name],keys)
        a,b=point(rows[31]),point(rows[259])
        print(name,a,b,"after recovery",point(rows[359]),"target distance",math.dist(a,target))
        assert math.dist(a,target)<160
        assert math.dist(a,b)>12 and math.dist(point(rows[359]),a)<1.
        off_road.extend((name,r["tick"]) for r in rows[31:260] if r["surface"]!="asphalt")
        assert math.dist(point(rows[405]),a)<2
        assert math.dist(point(rows[-1]),a)<2
    crossing=LANDMARKS["limits"]
    rows=run(["--missoula","--start","limits"],[""]*35+["W"]*690)
    nearest=min(range(len(rows)),key=lambda i:math.dist(point(rows[i]),crossing))
    print("US 93 crossing tick",nearest+1,round(math.dist(point(rows[nearest]),crossing),2),"m")
    assert math.dist(point(rows[nearest]),crossing)<13 and nearest<len(rows)-15
    assert all(row["surface"]=="asphalt" for row in rows[31:nearest+10])
    for bad in [["--start"],["--start","crossing"],["--start","11"],["--start","coffee","--approach","2"]]:
        run(["--missoula",*bad],[""],True)
    rows=run(["--track"],[""]*60)
    assert math.dist(point(rows[-1]),(2.5,0))<.5
    print("Rejected invalid named starts and loaded track")
    assert not off_road,off_road[:10]
