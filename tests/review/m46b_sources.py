"""Compare the newly covered ramps directly to the Seattle source XML."""
from pathlib import Path
from hashlib import sha256
from collections import defaultdict
import gzip
import json
import math
import re
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[2]
DATA = ROOT / "game/m3/seattle"
IDS = {"4722412","4722415","30617899","966771537","4810356","621898610","160634187"}
raw = (ROOT / ".deps/geo/seattle.osm").read_bytes()
assert sha256(raw).hexdigest() == "7d129fd9536d8ea18373978b81d0157b9fcb0db53fe0b69627b2be1754bab2c0"
catalog = json.loads((DATA / "catalog.json").read_bytes())
origin = catalog["origin"]
seen = {}
for m in re.finditer(rb'<way id="(' + "|".join(sorted(IDS)).encode() + rb')".*?</way>', raw, re.S):
    way = ET.fromstring(m.group())
    tags = {t.get("k"): t.get("v") for t in way.findall("tag")}
    assert tags["oneway"] == "yes" and tags["tunnel"] == "yes" and tags["layer"] == "-1"
    assert tags["highway"] == "motorway_link" and tags["bicycle"] == "no"
    assert not any(k.startswith(("access", "vehicle", "motor_vehicle", "motorcar")) for k in tags), tags
    seen[way.get("id")] = [n.get("ref") for n in way.findall("nd")]
assert seen.keys() == IDS
nodes = {u for refs in seen.values() for u in refs}
coords = {}
for m in re.finditer(rb'<node id="(\d+)"[^>]*?lat="([^"]+)" lon="([^"]+)"', raw):
    u = m[1].decode()
    if u in nodes:
        coords[u] = ((float(m[3])-origin["lon"])*origin["east_per_degree"],
                     (origin["lat"]-float(m[2]))*origin["north_per_degree"])
assert coords.keys() == nodes
copies = defaultdict(list)
neighbors = defaultdict(set)
for key,spec in catalog["bands"].items():
    blob = (DATA / (key+".bin")).read_bytes()
    assert sha256(blob).hexdigest() == spec["sha"]
    for way in json.loads(gzip.decompress(blob))["roads"]:
        if way["id"] in IDS:
            copies[way["id"]].append(way)
        for u in way["nodes"]:
            if u in nodes:
                neighbors[u].add(way["id"])
assert copies.keys() == IDS
worst = 0.
for key,refs in seen.items():
    r = copies[key][0]
    assert all(row == r for row in copies[key])
    assert refs == r["nodes"] and len(refs) == len(r["points"])
    assert r["forward"] and not r["backward"] and r["covered"] and r["bore"]
    assert r["tags"]["oneway"] == "yes" and r["tags"]["tunnel"] == "yes"
    assert all(len(neighbors[u]) >= 2 for u in (refs[0], refs[-1]))
    assert all(neighbors[u] == {key} for u in refs[1:-1])
    worst = max(worst, *(math.dist(coords[u],p) for u,p in zip(refs,r["points"])))
print(len(copies),"ways",sum(map(len,copies.values())),"copies",len(nodes),"nodes","max error",worst)
assert worst < .001
