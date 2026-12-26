"""Audit compiled road directions, source positions and coverage on original PBF traces."""
import json
import math
from pathlib import Path
import sys
ROOT=Path(__file__).resolve().parents[2]
trace=json.loads(Path(sys.argv[1]).read_text())
city=json.loads((ROOT/"game/city.json").read_text())
curated=set(map(tuple,city["coverage"]["cells"]))
failed=False
for side,area in [("north","mission"),("south","bitterroot")]:
    ext=json.loads((ROOT/f"game/m3/{area}.json").read_text())
    generated=set(map(tuple,ext["coverage"]["cells"]))
    assert not generated&curated,"Curation cells replaced"
    cells=generated|curated
    edges={}
    for r in city["roads"]+ext["roads"]:
        for a,b,x,y in zip(r["nodes"],r["nodes"][1:],r["points"],r["points"][1:]):
            if r["forward"]: edges[a,b]=(x,y)
            if r["backward"]: edges[b,a]=(y,x)
    for route_name in [side,side+"_return"]:
        route=trace[route_name]
        gaps=[]
        missing=set()
        for i,(a,b) in enumerate(zip(route["ids"],route["ids"][1:])):
            x,y=route["points"][i:i+2]
            if (a,b) not in edges:
                gaps.append((a,b,route["ways"][i],x,y))
            else:
                p,q=edges[a,b]
                assert max(math.dist(p,x),math.dist(q,y))<.005,(route_name,a,b,p,q,x,y)
            steps=math.ceil(math.dist(x,y)/3)
            for j in range(steps+1):
                cell=tuple(math.floor((p+(q-p)*j/max(1,steps))/250) for p,q in zip(x,y))
                if cell not in cells: missing.add(cell)
        print(route_name,len(route["ways"]),"segments",len(gaps),"absent",len(missing),"missing cells",gaps[:2],sorted(missing)[:5])
        failed |= bool(gaps or missing)
sys.exit(int(failed))
