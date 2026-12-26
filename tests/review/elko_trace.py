"""Rebuild Elko test trajectories from Nevada, independently of generated data."""
from collections import defaultdict, Counter
import json
import math
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET
from PIL import Image
from m3_trace import trace, ROOT, CACHE

def build():
    with tempfile.TemporaryDirectory() as tmp:
        extract=Path(tmp)/"elko.osm"
        subprocess.run([ROOT/".deps/usr/bin/osmium","tags-filter",CACHE/"nevada-latest.osm.pbf",
                        "w/highway=motorway,motorway_link","n/place=city","-o",extract],
                       env=dict(os.environ,LD_LIBRARY_PATH=str(ROOT/".deps/usr/lib64")),check=True)
        raw=ET.parse(extract)
    nodes={n.get("id"):(float(n.get("lon")),float(n.get("lat"))) for n in raw.findall("node")}
    lon,lat=nodes["150960267"]
    xy={i:[round((a-lon)*84347.57754632861,4),round((lat-b)*111050.67529165931,4)]
        for i,(a,b) in nodes.items()}
    graph=defaultdict(dict)
    ramps={}
    for w in raw.findall("way"):
        tags={t.get("k"):t.get("v") for t in w.findall("tag")}
        ids=[n.get("ref") for n in w.findall("nd")]
        if tags.get("oneway")=="-1": ids.reverse()
        if tags["highway"]=="motorway":
            if tags.get("ref")=="I 80":
                for a,b in zip(ids,ids[1:]): graph[a][b]=w.get("id")
        else:
            ramps[w.get("id")]=ids
    dem={}
    def height(i):
        x,y=nodes[i]
        source=f"n{math.ceil(y)}w{-math.floor(x)}.tif"
        if source not in dem: dem[source]=Image.open(CACHE/source)
        raster=dem[source]
        left,top=raster.tag_v2[33922][3:5]
        dx,dy=raster.tag_v2[33550][:2]
        return round(raster.getpixel((math.floor((x-left)/dx),math.floor((top-y)/dy))),3)
    result={}
    def path(name,ids,ways):
        points=[xy[i] for i in ids]
        length=sum(math.dist(a,b) for a,b in zip(points,points[1:]))
        result[name]=dict(ids=ids,ways=ways,points=points,elevations=[height(i) for i in ids],length=length)
    for name,start,end in [('east','139666691','1369161451'),('west','1369161479','1897425702')]:
        ids=trace(graph,start,end)
        path(name,ids,[graph[a][b] for a,b in zip(ids,ids[1:])])
    accepted=set(result['east']['ids']+result['west']['ids'])
    while True:
        included=[i for i,r in ramps.items() if accepted.intersection(r)]
        if not included: break
        for i in included:
            ids=ramps.pop(i)
            accepted.update(ids)
            path('ramp'+i,ids,[i]*(len(ids)-1))
    for image in dem.values(): image.close()
    print('Mainline',[(i,len(result[i]['ways']),round(result[i]['length'])) for i in ('east','west')])
    print('Ramp ways',len(result)-2,'Total km',round(sum(r['length'] for r in result.values())/1000,3))
    return result

def compare(routes):
    g=json.loads((CACHE/'elko/elko.json').read_bytes())
    cells=set(map(tuple,g['coverage']['cells']))
    edges={}
    terminals=Counter()
    for r in g["roads"]:
        for a,b,x,y in zip(r["nodes"],r["nodes"][1:],r["points"],r["points"][1:]):
            if r["forward"]: edges[a,b]=(x,y)
            if r["backward"]: edges[b,a]=(y,x)
            terminals.update([a,b])
    missing=[]
    count=0
    outside=set()
    for name,path in routes.items():
        for i,(a,b) in enumerate(zip(path['ids'],path['ids'][1:])):
            count+=1
            x,y=path['points'][i:i+2]
            if (a,b) not in edges:
                missing.append((name,a,b))
            else:
                p,q=edges[a,b]
                assert max(math.dist(p,x),math.dist(q,y))<.005,(name,a,b,p,q,x,y)
            steps=max(1,math.ceil(math.dist(x,y)/3))
            for j in range(steps+1):
                cell=tuple(math.floor((p+(q-p)*j/steps)/250) for p,q in zip(x,y))
                if cell not in cells: outside.add(cell)
    ends=[(name,i) for name,r in routes.items() if name.startswith("ramp") for i in (r['ids'][0],r['ids'][-1]) if terminals[i]<2]
    print(count,'directed segments, missing',len(missing),missing[:5],'outside',sorted(outside)[:10],'dead ends',ends)
    assert not missing and not outside and not ends

if __name__=='__main__':
    output=Path(sys.argv[1])
    if '--check' not in sys.argv:
        output.write_text(json.dumps(build(),separators=(',',':')))
    else:
        compare(json.loads(output.read_bytes()))
