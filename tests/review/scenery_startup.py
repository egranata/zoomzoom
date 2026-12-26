"""Benchmark short direct-start replays. Use with a retained comparison export."""
import csv
import os
from pathlib import Path
import resource
import statistics
import subprocess
import sys
import tempfile
import time

def cpu():
    child = resource.getrusage(resource.RUSAGE_CHILDREN)
    return child.ru_utime+child.ru_stime

def bench(app, start):
    with tempfile.TemporaryDirectory(prefix="start review ") as tmp:
        directory=Path(tmp)
        playback=directory/"keys.txt"
        record=directory/"output.csv"
        playback.write_text("\n"*30)
        env=dict(os.environ, XDG_DATA_HOME=str(directory/"data"),
                 XDG_CONFIG_HOME=str(directory/"config"), XDG_CACHE_HOME=str(directory/"cache"))
        args=[app,"--headless","--fixed-fps","60","--","--missoula","--approach",str(start),
              "--replay",playback,"--record",record]
        before=cpu()
        begin=time.perf_counter()
        result=subprocess.run(args,cwd=tmp,env=env,capture_output=True,text=True,timeout=90)
        wall=time.perf_counter()-begin
        work=cpu()-before
        if result.returncode or "ERROR:" in result.stderr+result.stdout:
            raise RuntimeError((result.stdout+result.stderr)[:1400])
        with record.open() as stream:
            rows=list(csv.DictReader(stream))
        assert len(rows)==30 and rows[-1]["surface"]=="asphalt"
        print(app,start,"wall",round(wall,3),"cpu",round(work,3),flush=True)
        return wall,work

apps=[Path(a).resolve()/"Drive" for a in sys.argv[1:] or ["dist"]]
totals={app:[] for app in apps}
for i in [1,8,6]:
    for app in apps if i!=8 else reversed(apps):
        totals[app].append(bench(app,i))
for app,values in totals.items():
    print(app,"median wall and CPU s",*(round(statistics.median(samples),3) for samples in zip(*values)))
