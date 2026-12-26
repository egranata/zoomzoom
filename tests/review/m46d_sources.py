"""Verify the installed corridors against the local full-state extracts."""
from collections import defaultdict
import gzip
from hashlib import sha256
import json
import math
import os
from pathlib import Path
import subprocess
import tempfile
import xml.etree.ElementTree as ET

TUNNELS = set("""
160640896 106927268 548597249 171121268 4810379 42856600 635718966 96260963
548597250 635718965 486260017 1383924412 98733141 481403971 14382125 621898623
668520065 668520066 426055964 123889275 123889282 4744267
""".split())
PASSAGES = set("""
608799188 223565743 1217909729 1217909730 124940362 1217909731 1217909732 1217909736
""".split())
BOUNDARIES = set("679646110 986179115 6337786 746395735".split())
CHECK = TUNNELS | PASSAGES | BOUNDARIES
PATHS = [
    "344287120 160640896 160640906",
    "96260967 106927268 171121251",
    "428227916 171121268 1383924412 623536802",
    "486260017 1383924412",
    "4810376 4810379 481403971 98733142",
    "4744267 123889275 98733141 481403971",
    "4744267 123889275 123889282",
    "531647128 42856600 14382125 1493558953",
    "621898623 14382125",
    "635713741 635718966 668520065 635718965 548597249 243738295",
    "668520066 668520065 635718965 548597250",
    "96260970 96260963 426055964 6453040",
    "608799189 608799188 1217909729 124940362 1217909731 1217909736 426055964",
    "1217909730 1217909729 124940362 1217909732 1217909736",
    "679646110 1029251075",
    "428239630 986179115",
    "174582796 746395735",
    "6337786 428064426",
]
PRIVATE = set("5801206 1541091922 98239862 223565743 223565744".split())
ROOT = Path("game/m3")
chosen = set(" ".join(PATHS).split())|PRIVATE
assert CHECK.issubset(chosen)
ways = {}
copies = defaultdict(int)
for region in ("pack","seattle"):
    folder = ROOT/region
    catalog = (folder/"catalog.json").read_bytes()
    assert sha256(catalog).hexdigest() == (folder/"catalog.sha256").read_text().strip()
    chart = json.loads(catalog)
    for key,spec in chart["bands"].items():
        blob = (folder/(key+".bin")).read_bytes()
        assert sha256(blob).hexdigest()==spec["sha"]
        band = json.loads(gzip.decompress(blob) if "raw_size" in spec else blob)
        for r in band["roads"]:
            if r["id"] in chosen:
                assert ways.setdefault(r["id"],r)==r, r["id"]
                copies[r["id"]]+=1
assert chosen == ways.keys(), chosen-ways.keys()
for key in ["5801206","223565744"]:
    assert ways[key]["tags"]["access"]=="private"
cells = set(map(tuple,chart["cells"]))
origin = chart["origin"]
env = dict(os.environ, LD_LIBRARY_PATH=".deps/usr/lib64")
raw = subprocess.check_output([".deps/usr/bin/osmium","getid",".deps/geo/washington-latest.osm.pbf",
                               "-r","-f","osm",*("w"+key for key in CHECK)],env=env)
data = ET.fromstring(raw)
points = {n.get("id"): ((float(n.get("lon"))-origin["lon"])*origin["east_per_degree"],
                        (origin["lat"]-float(n.get("lat")))*origin["north_per_degree"])
          for n in data.findall("node")}
assert {w.get("id") for w in data.findall("way")} == CHECK
worst = 0.
for w in data.findall("way"):
    key = w.get("id")
    r = ways[key]
    nodes = [n.get("ref") for n in w.findall("nd")]
    tags = {u.get("k"):u.get("v") for u in w.findall("tag")}
    assert not set(tags).intersection({"access","motor_vehicle","motorcar","vehicle"})
    assert tags.get("oneway") == "yes" and r["forward"] and not r["backward"]
    assert r["nodes"] == nodes and len(nodes)==len(r["points"])
    worst = max(worst, *(math.dist(points[n],p) for n,p in zip(nodes,r["points"])))
    if key in BOUNDARIES:
        assert not r.get("covered")
    else:
        assert tags["tunnel"] == ("yes" if key in TUNNELS else "building_passage")
        assert r["tags"]["tunnel"] == tags["tunnel"] and r["covered"] and r["bore"]
    for a,b in zip(r["points"],r["points"][1:]):
        count=math.ceil(math.dist(a,b)/5)
        for j in range(count+1):
            x,z=(u+(v-u)*j/count for u,v in zip(a,b))
            assert (x//250,z//250) in cells,(key,x,z)
assert worst<.001
# Include every neighboring street touching an endpoint, even when a
# neighboring street passes straight through on an interior node.
ends = {ways[key]["nodes"][i] for key in CHECK for i in (0,-1)}
neighbors = {}
for key in chart["bands"]:
    raw = gzip.decompress((folder/(key+".bin")).read_bytes())
    for r in json.loads(raw)["roads"]:
        if not ends.isdisjoint(r["nodes"]):
            neighbors[r["id"]] = r
print(len(CHECK),"links",sum(copies[k] for k in CHECK),"copies",len(points),"nodes",worst,"m max error",flush=True)
with tempfile.TemporaryDirectory() as tmp:
    fixture = Path(tmp)/"ways.json"
    fixture.write_text(json.dumps(dict(paths=[p.split() for p in PATHS],ways=ways,private=sorted(PRIVATE),
                                       ends=sorted(ends),neighbors=neighbors,terrain=chart["terrain"])))
    subprocess.run([".deps/godot","--headless","--path","game","--script",
                    str(Path(__file__).resolve().with_name("m46d_routes.gd"))],
                   env=dict(os.environ,XDG_DATA_HOME=tmp,M46D=str(fixture)),check=True,timeout=75)
