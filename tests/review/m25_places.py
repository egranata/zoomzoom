"""Check real places independently of the generation code and inferred labels."""
from pathlib import Path
import collections
import json
import math
import xml.etree.ElementTree as ET

BASE = Path(__file__).resolve().parents[2]
LANDMARKS = {
    "810645183": ("Montana Lil's Casino","casino"),
    "538398081": ("Lucky Diamond Casino","casino"),
    "538398079": ("City Brew","restaurant"),
    "538398082": ("MacKenzie River Pizza Company","restaurant"),
    "810645179": ("The FairBridge Inn & Suites","hotel"),
    "810645195": ("AutoZone","auto"),
    "810648497": ("Denny Menholt University Honda","auto"),
}


def contains(coords,p):
    # Sum signed angular changes around p. Independent of pack's ray crossing test.
    angle = 0
    for a,b in zip(coords,coords[1:]+coords[:1]):
        u,v = complex(*a)-complex(*p),complex(*b)-complex(*p)
        if min(abs(u),abs(v)) < .01:
            return True
        cross = u.conjugate()*v
        angle += math.atan2(cross.imag,cross.real)
    return abs(angle)>math.pi


def verify():
    records = json.loads((BASE/"game/city_places.json").read_text())
    for k,(name,kind) in LANDMARKS.items():
        row=records[k]
        assert (row["name"],row["type"])==(name,kind), row
        assert row["source"]=="way/"+k
    assert records["810645179"]["height"] > records["538398079"]["height"]
    coordinates={}
    footprints={}
    names={}
    desired = set(records)
    occupants = {t for rec in records.values() for t in rec["tenant_nodes"]}
    for source in ["missoula.osm","corridor.osm","city.osm"]:
        path=BASE/".deps/geo"/source
        if not path.exists(): continue
        for _,item in ET.iterparse(path):
            k=item.get("id")
            if item.tag=="node":
                coordinates[k]=(float(item.get("lon"))*76288,float(item.get("lat"))*111166)
            if (item.tag=="node" and k in occupants) or (item.tag=="way" and k in desired):
                tags={el.get("k"):el.get("v") for el in item.findall("tag")}
                names[item.tag+"/"+k]=tags.get("name","")
                if item.tag=="way":
                    footprints[k]=[coordinates[e.get("ref")] for e in item.findall("nd")]
            if item.tag in ("node","way","relation"):
                item.clear()
    for k,rec in records.items():
        assert names[rec["source"]]==rec["name"],(k,rec)
        assert rec["height"]>0 and math.isfinite(rec["height"])
        for tenant in rec["tenant_nodes"]:
            assert contains(footprints[k],coordinates[tenant]),(k,tenant)
            assert names["node/"+tenant] in rec["tenants"]
    print("Matched",len(records),"building records and",len(occupants),"contained tenant nodes.")
    print("Style counts",collections.Counter(r["type"] for r in records.values()))


if __name__=="__main__":
    verify()
