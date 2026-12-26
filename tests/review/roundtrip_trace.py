"""Audit Elko samples against raw OSM and an independent WGS84 direct solver."""
from collections import defaultdict
from hashlib import sha256
import json
import math
from pathlib import Path
import sys
import xml.etree.ElementTree as ET

from m3_policy import destination
from m3_trace import trace

CENTER = (40.83269, -115.7630942)
RADIUS = 16093.44
STOP = "13981313758"
LINKS = ("14322790", "228328337", "316011662", "14360960", "14351514")


def chart(lat, lon):
    return complex((lon-CENTER[1])*84347.57754632861, (CENTER[0]-lat)*111050.67529165931)


def inside(p):
    # Solve for the boundary point on this chart ray via a direct geodesic.
    if abs(abs(p)-RADIUS)>150:
        return abs(p)<RADIUS
    heading = math.atan2(p.real, -p.imag)
    for _ in range(4):
        edge = chart(*destination(*CENTER, math.degrees(heading), RADIUS))
        error = p/edge
        heading += math.atan2(error.imag,error.real)
    assert abs(error.imag)<1e-9
    return abs(p)<=abs(edge)


def reference(path):
    assert sha256(path.read_bytes()).hexdigest()=="f26b1a94e63330c18695f7f55ffd0b2988bacb53e77ec286c94801a00d8f6727"
    raw=ET.parse(path)
    def tags(obj):
        return {t.get("k"): t.get("v") for t in obj.findall("tag")}
    nodes={n.get("id"): n for n in raw.findall("node")}
    def xy(i):
        return chart(float(nodes[i].get("lat")),float(nodes[i].get("lon")))
    assert xy("150960267")==0 and nodes["150960267"].get("version")=="44"
    assert tags(nodes[STOP])["highway"]=="stop"
    pack=Path(__file__).resolve().parents[2]/"game/m3/elko"
    controls=set()
    for key,spec in json.loads((pack/"catalog.json").read_bytes())["bands"].items():
        blob=(pack/(key+".bin")).read_bytes()
        assert sha256(blob).hexdigest()==spec["sha"] and len(blob)==spec["size"]
        for road in json.loads(blob)["roads"]:
            if road["tags"]["highway"]!="motorway_link":
                assert not road.get("stops")
                continue
            expected=[i for i in road["nodes"] if tags(nodes[i]).get("highway")=="stop"]
            assert road.get("stops",[])==expected,(road["id"],expected)
            for i in expected:
                assert abs(complex(*road["points"][road["nodes"].index(i)])-xy(i))<.001
            controls.update(expected)
    assert len(controls)==12 and STOP in controls
    print("All 12 source ramp stops match the packaged controls")
    graph=defaultdict(dict)
    links={}
    for w in raw.findall("way"):
        t=tags(w)
        ids=[n.get("ref") for n in w.findall("nd")]
        if w.get("id") in LINKS:
            assert not {"access","motor_vehicle","motorcar"} & t.keys()
            if w.get("id") in ("14322790","14351514"):
                assert t["oneway"]=="yes"
            else:
                assert not t.get("oneway")
            links[w.get("id")]=ids
        if t.get("highway")=="motorway" and t.get("ref")=="I 80" and t.get("oneway")=="yes":
            for a,b in zip(ids,ids[1:]):
                graph[a][b]=w.get("id")
    for r in raw.findall("relation"):
        if tags(r).get("type")=="restriction":
            assert not any(m.get("ref") in links for m in r.findall("member"))
    exit_ramp,underpass,connector,gravel,entry=[links[i] for i in LINKS]
    assert exit_ramp[-2]==STOP and exit_ramp[-1]==underpass[0]
    assert underpass[-1]==connector[0]==entry[0] and connector[-1]==gravel[0]
    east=trace(graph,"139666691",exit_ramp[0])
    west=trace(graph,entry[-1],"1897425702")
    out=east+exit_ramp[1:]+underpass[1:]+connector[1:]+gravel[1:3]
    back=gravel[2:0:-1]+connector[::-1]+entry[1:]+west[1:]
    return [list(map(xy,ids)) for ids in (out,back)],xy(STOP)


def distance(p,a,b):
    fraction=max(0,min(1,((p-a)/(b-a)).real))
    return abs(p-a-(b-a)*fraction)


def audit(reference_paths,stop,samples):
    points=[complex(x,y) for x,y,h,v in samples]
    assert abs(points[0]-complex(-18893.886,13202.518))<2
    assert abs(points[-1]-reference_paths[1][-1])<55
    assert max(abs(a-b) for a,b in zip(points,points[1:]))<37
    flags=[inside(p) for p in points]
    changes=[i for i in range(1,len(flags)) if flags[i]!=flags[i-1]]
    assert not flags[0] and len(changes)==4,changes
    assert [points[i].real>0 for i in changes]==[False,True,True,False]
    km=sum(abs(a-b) for a,b in zip(points,points[1:changes[1]+1]))/1000
    assert km>=30
    # Project the vehicle center onto the signed approach to the source stop.
    approach=stop-complex(17810.573,-12902.611)
    halted=[((stop-p)/(approach/abs(approach))).real for p,s in zip(points,samples)
            if abs(p-stop)<5 and abs(s[3])<.15]
    assert halted and min(halted)>=2.25, ("insufficient stopping clearance",halted)
    ramp=[s[3] for p,s in zip(points,samples) if 17406<=p.real<=17840 and p.imag>-12931.55]
    assert ramp and max(ramp)<30*.44704, ("off-ramp speed",max(ramp,default=None))
    print("Sampled center clearance",round(min(halted),3),"m, exit max",round(max(ramp),3),"m/s")
    # Split at the unpaved diversion. Verify the two directed approaches separately.
    bulb=[i for i,p in enumerate(points) if p.imag<-13160]
    assert bulb and max(points[i].real for i in bulb)>17866
    deviations=[]
    for path,leg in zip(reference_paths,(points[:min(bulb)],points[max(bulb)+1:])):
        edges=list(zip(path,path[1:]))
        deviations.append(max(min(distance(p,a,b) for a,b in edges) for p in leg))
    assert max(deviations)<5,deviations
    print("Crossing seconds",changes,"km to far edge",round(km,3),
          "out/back peak offsets",*[round(d,3) for d in deviations])


if __name__=="__main__":
    if len(sys.argv)<3:
        sys.exit("Usage: roundtrip_trace.py MAP.OSM COLD.LOG [WARM.LOG OFFLINE.LOG]")
    paths,stop=reference(Path(sys.argv[1]))
    for log in sys.argv[2:]:
        for line in Path(log).read_text().splitlines():
            if line.startswith("RESULT "):
                audit(paths,stop,json.loads(line[7:])["samples"])
                break
        else:
            raise AssertionError("No RESULT in "+log)
