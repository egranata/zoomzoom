"""Launch Elko in a clean cache and mutate only test-local files."""
import hashlib
import math
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT=Path(__file__).resolve().parents[2]
PACK=ROOT/"game/m3/elko"
catalog=json.loads((PACK/"catalog.json").read_bytes())
sha=catalog["bands"]["-1_0"]["sha"]
good=(PACK/"-1_0.bin").read_bytes()
assert hashlib.sha256(good).hexdigest()==sha
assert all(f'{x//16}_{z//16}' in catalog['bands'] for x,z in catalog['cells'])
cells=set(map(tuple,catalog["cells"]))
for azimuth in range(3600):
    angle=math.radians(azimuth/10)
    for distance in [0,8046.72,16093.44]:
        cell=(math.floor(math.cos(angle)*distance/250),math.floor(math.sin(angle)*distance/250))
        assert cell in cells,cell
for band,spec in catalog["bands"].items():
    path=PACK/(band+".bin")
    assert path.stat().st_size==spec["size"] and hashlib.sha256(path.read_bytes()).hexdigest()==spec["sha"],band
with tempfile.TemporaryDirectory() as path:
    exe=[ROOT/'dist/Drive'] if '--release' in sys.argv else [ROOT/'.deps/godot','--path',ROOT/'game']
    for flags in [[],["0"],["5"],["east"]]:
        p=subprocess.run([*exe,"--headless","--fixed-fps","60","--","--elko","--approach",*flags],
                         env=dict(os.environ,XDG_DATA_HOME=path),text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=15)
        assert p.returncode==1 and "Select Elko approach" in p.stdout,p.stdout
    def probe(*args):
        p=subprocess.run([*exe,'--headless','--fixed-fps','60','--script',Path(__file__).with_suffix('.gd').resolve(),
                          '--','--elko','--approach','4',*args],env=dict(os.environ,XDG_DATA_HOME=path),
                         text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=100)
        assert json.loads((PACK/"catalog.json").read_bytes())==catalog,"Pack changed during test"
        print(args,p.stdout[-700:],flush=True)
        assert p.returncode==0 and 'Cache review failures 0' in p.stdout and 'ERROR:' not in p.stdout
    probe('--offline-cache','--missing')
    probe()
    cached,=Path(path).rglob(sha+'.bin')
    assert cached.read_bytes()==good
    probe('--offline-cache','--warm')
    cached.write_bytes(good[:-1]+bytes([good[-1]^1]))
    print("damaged",sha,cached,flush=True)
    probe('--offline-cache','--missing')
    probe('--repaired')
    assert cached.read_bytes()==good
