"""Replay wheel and collision probes over each additional Seattle corridor."""
import argparse
from collections import Counter
import json
import os
from pathlib import Path
import subprocess
import tempfile

SITES = {
    "existing": [(1030,-2210), (12125,4745)],
    "edges": [(11200,-13200), (11200,-12900), (700,15000), (700,15200)],
    "island": [(2570,3680), (2930,3670), (3290,3680), (3610,3680),
               (6470,3625), (6800,3490), (7150,3480), (8150,4190)],
    "city": [(392,1020), (350,1350), (350,1680), (-900,5690)],
    "north": [(-660,235), (-659,600), (-571,975), (-430,1325)],
    "south": [(-246,1654), (-96,1965), (-8,2304), (16,2684), (37,3040), (57,3270)],
}
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("area", choices=SITES)
parser.add_argument("project", type=Path)
parser.add_argument("save", type=Path)
parser.add_argument("--compare", type=Path)
args = parser.parse_args()
source = Path(__file__).with_name("m46c_compare.gd").read_text()
if args.area != "existing":
    sites = ",".join(f"Vector2({x},{z})" for x,z in SITES[args.area])
    start = source.index("const SITES=")
    end = source.index("\n", start)
    source = source[:start]+f"const SITES=[{sites}]"+source[end:]
    assert source.count(">310.") == source.count("<320.") == source.count('code:="') == 1
    source = source.replace(">310.",">235.").replace("<320.","<250.")
    # Include focus in each key to retain both samples where districts overlap.
    source = source.replace('code:="','code:=str(site)+"/"+"')
with tempfile.TemporaryDirectory() as temp:
    script = Path(temp)/"probe.gd"
    script.write_text(source)
    env = dict(os.environ, XDG_DATA_HOME=temp, M46C_OUTPUT=str(args.save.resolve()))
    subprocess.run([".deps/godot", "--headless", "--path", args.project, "--fixed-fps", "60",
                    "--script", script], env=env, timeout=360, check=True)
new = json.loads(args.save.read_text())
if args.compare:
    old = json.loads(args.compare.read_text())
    added = new["flags"].keys()-old["flags"].keys()
    removed = old["flags"].keys()-new["flags"].keys()
    print("Added",len(added),"resolved",len(removed),"retained",len(new["flags"])-len(added))
    for road,n in Counter(k.split("/")[-6] for k in added).most_common():
        hits = sorted(k for k in added if k.split("/")[-6]==road)
        print(road,n,Counter(k.split("/")[-1] for k in hits),hits[0],new["flags"][hits[0]])
    assert not set(old["ways"])-set(new["ways"]), sorted(set(old["ways"])-set(new["ways"]))
    assert new["samples"] >= old["samples"] > 0
    for kind,tolerance in (("grade",.02),("low",.05)):
        retained = old["flags"].keys() & new["flags"].keys()
        changed = [k for k in retained if k.endswith("/"+kind)
                   and abs(new["flags"][k][-1]-old["flags"][k][-1]) > tolerance]
        assert not changed, changed[:10]
    assert not added
    if args.area == "existing":
        assert not new["flags"]
