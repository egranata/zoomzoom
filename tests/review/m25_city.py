"""Missoula area completeness, landmark correspondence and directed route audit."""
from collections import defaultdict
import collections
from pathlib import Path
import json
import math
import os
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[2]
CACHE = ROOT/".deps/geo"
sys.path.append(str(ROOT/".deps/usr/lib/python3.15/site-packages"))
import shapefile

def verify_area(data):
    with shapefile.Reader(str(CACHE/"tl_2025_30_place.zip")) as reader:
        shape, = [x.shape for x in reader.iterShapeRecords() if x.record["NAME"]=="Missoula"]
    origin=data["origin"]
    size = data["tile_size"]
    # Scanline clip every 20 m, accounting for all loops via even-odd crossings.
    points = [((lon-origin["lon"])*origin["east_per_degree"],
               (origin["lat"]-lat)*origin["north_per_degree"]) for lon,lat in shape.points]
    cells = {tuple(p) for p in data["coverage"]["cells"]}
    edges = list(shape.parts)+[len(points)]
    occupied = {(math.floor(x/size),math.floor(z/size)) for x,z in points}
    crossings=defaultdict(list)
    for begin,end in zip(edges,edges[1:]):
        for (x0,z0),(x1,z1) in zip(points[begin:end],points[begin+1:end]):
            if z1==z0: continue
            for y in range(math.ceil(min(z0,z1)/20),math.ceil(max(z0,z1)/20)):
                crossings[y].append(x0+(x1-x0)*(20*y-z0)/(z1-z0))
    for y,sides in crossings.items():
        sides.sort()
        for a,b in zip(sides[::2],sides[1::2],strict=True):
            occupied.update((x,math.floor(y*20/size)) for x in range(math.floor(a/size),math.floor(b/size)+1))
    print("Municipal cells sampled",len(occupied),"missing",len(occupied-cells))
    assert occupied<=cells,sorted(occupied-cells)[:10]

def verify_sources(data):
    buildings={b["id"]:b for b in data["buildings"]}
    roads={r["id"]:r for r in data["roads"]}
    landmarks=["112540284","112540283","767445681","124767159","671009338","826324910","141801135"]
    keys=landmarks+["164017663","164017664","5773898"]
    with tempfile.TemporaryDirectory() as tmp:
        xml = Path(tmp)/"features.osm"
        subprocess.run([ROOT/".deps/usr/bin/osmium","getid","-r",CACHE/"montana-latest.osm.pbf",
                        *["w"+i for i in keys],"-o",xml],check=True,
                       env=dict(os.environ,LD_LIBRARY_PATH=str(ROOT/".deps/usr/lib64")))
        raw=ET.parse(xml)
    orig=data["origin"]
    coords={n.get("id"):((float(n.get("lon"))-orig["lon"])*orig["east_per_degree"],
                          (orig["lat"]-float(n.get("lat")))*orig["north_per_degree"]) for n in raw.findall("node")}
    assert len(raw.findall("way"))==len(keys)
    for way in raw.findall("way"):
        k=way.get("id")
        tags={t.get("k"):t.get("v") for t in way.findall("tag")}
        obj=(buildings if k in landmarks else roads)[k]
        print("Matched",k,tags["name"],obj.get("height","road"))
        assert obj["tags"]["name"]==tags["name"]
        if "height" in tags: assert abs(obj["height"]-float(tags["height"]))<.05
        expected=[coords[nd.get("ref")] for nd in way.findall("nd")]
        assert all(min(math.dist(a,b) for b in obj["points"])<.05 for a in expected)
    assert roads["164017663"]["tags"]["bridge"]=="yes"
    assert any("Clark Fork" in r["name"] for r in data["rivers"])

def verify_graph(data):
    graph=defaultdict(set)
    reverse=defaultdict(set)
    groups=defaultdict(set)
    for r in data["roads"]:
        groups[r["id"]].update(r["nodes"])
        for a,b in zip(r["nodes"],r["nodes"][1:]):
            if r["forward"]:graph[a].add(b); reverse[b].add(a)
            if r["backward"]:graph[b].add(a); reverse[a].add(b)
    for g in (graph,reverse):
        found=set()
        pending=["7579296340"]
        while pending:
            k=pending.pop()
            if k not in found:
                found.add(k)
                pending.extend(g[k]-found)
        for road in ["164017663","5773898","1379168772","495921975"]:
            assert groups[road] and groups[road]<=found,road
        print("Connected nodes",len(found))
    assert len(data["spawns"])>=5

def route_to_downtown(data,output):
    roads=collections.defaultdict(list)
    for r in data["roads"]:
        if r["name"] not in {"Brooks Street","South Higgins Avenue","North Higgins Avenue"}:
            continue
        for a,b,x,y in zip(r["nodes"],r["nodes"][1:],r["points"],r["points"][1:]):
            if r["forward"]:
                roads[a].append((b,x,y,r["id"]))
            if r["backward"]:
                roads[b].append((a,y,x,r["id"]))
    queue=collections.deque([("7579296340",[])])
    seen=set()
    while queue:
        node,path=queue.popleft()
        if node in seen:
            continue
        seen.add(node)
        if node=="7697602997":
            print("Route segments",len(path))
            json.dump(path,output)
            return
        for target,x,y,road_id in roads[node]:
            queue.append((target,path+[[x,y,road_id]]))
    raise AssertionError("No Brooks to Higgins path")

if __name__=="__main__":
    pack=json.loads((ROOT/"game/city.json").read_text())
    verify_area(pack)
    verify_sources(pack)
    verify_graph(pack)
    if len(sys.argv)>1:
        with open(sys.argv[1],"w") as f: route_to_downtown(pack,f)
