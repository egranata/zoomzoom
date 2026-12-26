"""Trace both directions from unmodified Montana geometry using only the state PBF."""
from collections import deque, defaultdict
import json
import math
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET
from PIL import Image

ROOT=Path(__file__).resolve().parents[2]
CACHE=ROOT/".deps/geo"
PAIRS={
    "south":("44558263","45789359"),
    "north":("1384825800","7475039290"),
    "south_return":("45789359","44558263"),
    "north_return":("7475039290","1384825833"),
}

def road_graph():
    with tempfile.TemporaryDirectory() as tmp:
        extract=Path(tmp)/"us93.osm"
        subprocess.run([ROOT/".deps/usr/bin/osmium","tags-filter",CACHE/"montana-latest.osm.pbf",
                        "w/ref=*US 93*","-o",extract],env=dict(os.environ,LD_LIBRARY_PATH=str(ROOT/".deps/usr/lib64")),check=True)
        raw=ET.parse(extract)
    nodes={n.get("id"):(float(n.get("lon")),float(n.get("lat"))) for n in raw.findall("node")}
    links=defaultdict(dict)
    for w in raw.findall("way"):
        tags={t.get("k"):t.get("v") for t in w.findall("tag")}
        if tags.get("highway") not in ("trunk","primary","motorway","motorway_link","trunk_link","primary_link"):
            continue
        direction=tags.get("oneway","")
        ids=[n.get("ref") for n in w.findall("nd")]
        for a,b in zip(ids,ids[1:]):
            if direction!="-1": links[a][b]=w.get("id")
            if direction not in ("yes","1","true"): links[b][a]=w.get("id")
    return nodes,links

def trace(graph,start,end):
    parent={start:None}
    pending=deque([start])
    while pending:
        node=pending.popleft()
        if node==end: break
        for child in graph[node]:
            if child not in parent:
                parent[child]=node
                pending.append(child)
    assert end in parent
    path=[end]
    while path[-1]!=start: path.append(parent[path[-1]])
    return list(reversed(path))

def build():
    nodes,graph=road_graph()
    dem={}
    def height(lon,lat):
        source=f"n{math.ceil(lat)}w{-math.floor(lon)}.tif"
        if source not in dem:
            dem[source]=Image.open(CACHE/source)
        raster=dem[source]
        left,top=raster.tag_v2[33922][3:5]
        dx,dy=raster.tag_v2[33550][:2]
        return round(raster.getpixel((math.floor((lon-left)/dx),math.floor((top-lat)/dy))),3)
    def position(lon,lat):
        return [round((lon+114.0394796)*76287.56952683331,4),round((46.8365919-lat)*111167.65352043172,4)]
    result={}
    for name,(start,end) in PAIRS.items():
        ids=trace(graph,start,end)
        ways=[graph[a][b] for a,b in zip(ids,ids[1:])]
        points=[position(*nodes[i]) for i in ids]
        elevations=[height(*nodes[i]) for i in ids]
        length=sum(math.dist(a,b) for a,b in zip(points,points[1:]))
        print(name,len(ids),"nodes",len(set(ways)),"ways",round(length,1),"m",min(elevations),max(elevations))
        result[name]=dict(ids=ids,ways=ways,points=points,elevations=elevations)
    for image in dem.values(): image.close()
    return result

if __name__=="__main__":
    Path(sys.argv[1]).write_text(json.dumps(build(),separators=(",",":")))
