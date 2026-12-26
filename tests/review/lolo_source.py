"""Trace the road using the original Montana PBF, independently of pack code."""
import collections
import json
import math
import os
from pathlib import Path
import subprocess
import tempfile
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[2]
STATE = ROOT / ".deps/geo/montana-latest.osm.pbf"
OSMIUM = ROOT / ".deps/usr/bin/osmium"
ENV = dict(os.environ, LD_LIBRARY_PATH=str(ROOT / ".deps/usr/lib64"))
START = "7579296340"
LOLO = "150950805"


def trace():
    nodes, ways = {}, {}
    with tempfile.TemporaryDirectory() as tmp:
        source = Path(tmp) / "roads.osm"
        subprocess.run([OSMIUM, "tags-filter", STATE, "w/highway=trunk,primary",
                        "n/name=Lolo", "-o", source], env=ENV, check=True)
        for _, item in ET.iterparse(source):
            if item.tag=="node":
                lon,lat = float(item.get("lon")), float(item.get("lat"))
                if -114.14<lon<-114.03 and 46.715<lat<46.84:
                    nodes[item.get("id")] = (lon,lat)
            if item.tag=="way":
                tags = {t.get("k"):t.get("v") for t in item.findall("tag")}
                if tags.get("name")=="Brooks Street" or "US 93" in tags.get("ref",""):
                    ids = [e.get("ref") for e in item.findall("nd")]
                    if any(i in nodes for i in ids):
                        ways[item.get("id")] = (ids, tags.get("oneway"))
            if item.tag in {"node","way"}:
                item.clear()
    links = collections.defaultdict(dict)
    for road,(ids,oneway) in ways.items():
        for a,b in zip(ids,ids[1:]):
            if a in nodes and b in nodes:
                if oneway!="-1":
                    links[a][b] = road
                if oneway not in ("yes","1","true"):
                    links[b][a] = road
    # Find continuous directed path beyond Lolo's town center.
    parents = {START:None}
    pending = collections.deque([START])
    while pending:
        here = pending.popleft()
        if nodes[here][1]<46.730:
            break
        for next_id in links[here]:
            if next_id not in parents:
                parents[next_id] = here
                pending.append(next_id)
    assert nodes[here][1]<46.730
    route = []
    while here:
        route.append(here)
        here = parents[here]
    route.reverse()
    ordered = list(dict.fromkeys(links[a][b] for a,b in zip(route,route[1:])))
    print("Directed US 93 trace through Lolo",len(route),"nodes",len(ordered),"ways to",nodes[route[-1]])
    return nodes,links,route,ordered


def compare():
    nodes,links,route,ways = trace()
    pack = json.loads((ROOT/"game/corridor.json").read_text())
    origin = pack.get("origin") or json.loads((ROOT/"game/missoula.json").read_text())["origin"]
    def xy(ref):
        lon,lat = nodes[ref]
        return ((lon-nodes[START][0])*origin["east_per_degree"],
                (nodes[START][1]-lat)*origin["north_per_degree"])
    assert ways == pack["route_roads"]
    assert all(math.dist(xy(n),p)<0.1 for n,p in zip(route,pack["route"],strict=True))
    lolo=xy(LOLO)
    assert math.dist(lolo,pack["coverage"]["lolo"])<0.25
    expected = set(ways)
    roads = {r["id"]:r for r in pack["roads"]}
    missing = expected - roads.keys()
    assert not missing, missing
    length = 0
    for a,b in zip(route,route[1:]):
        road = roads[links[a][b]]
        ia,ib = road["nodes"].index(a),road["nodes"].index(b)
        assert abs(ia-ib)==1 and road["forward" if ia<ib else "backward"]>0
        assert math.dist(road["points"][ia],xy(a))<0.25
        length += math.dist(xy(a),xy(b))
    print("Continuous directed geometry",round(length/1000,3),"km to >3 km south of Lolo")
    assert min(math.dist(lolo,p) for p in pack["route"]) < 80
    assert pack["route"][-1][1]>11000


if __name__=="__main__":
    compare()
