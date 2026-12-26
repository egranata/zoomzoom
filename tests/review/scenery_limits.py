"""Find border crossings independently from the municipal polygon and US 93 trace."""
from pathlib import Path
import json
import sys
ROOT=Path(__file__).resolve().parents[2]
sys.path.append(str(ROOT/".deps/usr/lib/python3.15/site-packages"))
import shapefile

with shapefile.Reader(str(ROOT/".deps/geo/tl_2025_30_place.zip")) as reader:
    shape,=[r.shape for r in reader.iterShapeRecords() if r.record["GEOID"]=="3050200"]
pack=json.loads((ROOT/"game/city.json").read_text())
o=pack["origin"]
points=[complex((lon-o["lon"])*o["east_per_degree"],(o["lat"]-lat)*o["north_per_degree"])
        for lon,lat in shape.points]
edges=list(shape.parts)+[len(points)]
route=[complex(*p) for p in pack["route"]]
total=0.
def cross(a,b):
    return (a.conjugate()*b).imag
hits=[]
for a,b in zip(route,route[1:]):
    for start,end in zip(edges,edges[1:]):
        for c,d in zip(points[start:end],points[start+1:end]):
            if min(c.real,d.real)>max(a.real,b.real) or max(c.real,d.real)<min(a.real,b.real):continue
            denom=cross(b-a,d-c)
            if abs(denom)<1e-9: continue
            u,v=cross(c-a,d-c)/denom,cross(c-a,b-a)/denom
            if 0<=u<1 and 0<=v<1:
                p=a+(b-a)*u
                hits.append(p)
                print("Crossing",round(p.real,2),round(p.imag,2),"after",round(total+abs(b-a)*u),"m")
    total+=abs(b-a)
assert hits
if len(sys.argv)>1:
    selected=complex(*map(float,sys.argv[1:]))
    print("Nearest boundary crossing",round(min(abs(p-selected) for p in hits),2),"m")
