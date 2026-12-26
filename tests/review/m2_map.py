"""Compare generated Missoula topology with independent XML and GeoTIFF observations."""
from pathlib import Path
import math
import json
import xml.etree.ElementTree as ET
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
CACHE = ROOT / ".deps/geo"
CENTER = "7579296340"
W = {"SW": "1379416931", "NE": "1451428784", "N": "812640086", "S": "96032045"}
EXPECTED = {
    "SW": ["N","N","NE","NE"], "NE": ["S","SW","SW","N"],
    "N": ["NE","S","SW","SW"], "S": ["SW","N","N","NE"]
}


def check_terrain():
    data = json.loads((ROOT / "game/valley.json").read_text())
    src = [Image.open(CACHE / f"n47w{i}.tif") for i in (114,115)]

    def sample(x, z):
        lon,lat = -114.0394796+x/76290, 46.8365919-z/111160
        raster = src[int(lon < -114)]
        step = raster.tag_v2[33550][0]
        x0,y0 = raster.tag_v2[33922][3:5]
        return raster.getpixel((int((lon-x0)/step), int((y0-lat)/step)))

    assert abs(sample(0,0)-964.254) < 5
    axis = data["axis"]
    for name, dx, dz in [("N",0,-1), ("E",1,0), ("S",0,1), ("W",-1,0)]:
        measured, modeled = [], []
        for distance in axis:
            if distance < 1500:
                continue
            x,z = dx*distance,dz*distance
            h = sample(x,z)-sample(0,0)
            y = data["heights"][axis.index(z)][axis.index(x)]
            measured.append((math.degrees(math.atan2(h,distance)), h, distance))
            modeled.append(math.degrees(math.atan2(y,distance)))
        print("skyline", name, "observed (degrees, relative m, distance m)",max(measured),"generated",max(modeled))
        assert abs(max(measured)[0]-max(modeled))<0.4


def check_map():
    data = json.loads((ROOT / "game/missoula.json").read_text())
    nodes = {}
    ways = {}
    for _,node in ET.iterparse(CACHE / "missoula.osm"):
        if node.tag == "node":
            nodes[node.get("id")] = ((float(node.get("lon"))+114.0394796)*76290,
                                    (46.8365919-float(node.get("lat")))*111160)
        elif node.tag == "way":
            ways[node.get("id")] = [el.get("ref") for el in node.findall("nd")]
        if node.tag in ("node","way","relation"):
            node.clear()
    roads = {item["id"]:item for item in data["roads"]}
    assert data["origin"]["id"] == CENTER
    for name, wid in W.items():
        r = roads[wid]
        assert r["nodes"] == ways[wid]
        for node, pt in zip(r["nodes"], r["points"],strict=True):
            assert math.dist(nodes[node],pt) < 0.25
        assert (r["forward"] if name == "SW" else r["backward"]) == 4
        assert r["lanes"] == (5 if name == "S" else 6)
        assert abs(r["width"] - 3.5*r["lanes"]) < 0.2
    assert roads["361929225"]["tags"]["oneway"] == "yes"
    for wid in ["538398081","538398079","538398082","810645183","810645179"]:
        building = next(b for b in data["buildings"] if b["id"]==wid)
        assert all(min(math.dist(nodes[n],p) for n in ways[wid])<0.25 for p in building["points"])
    junction = next(j for j in data["junctions"] if j["id"] == CENTER)
    assert junction["signal"] and set(junction["roads"]) == set(W.values())
    for signal in ["7982643393","7982643392","7982643394","7982643395"]:
        assert min(math.dist(nodes[signal],p) for p in data["signals"]) < 0.25
    connectors = [c for c in data["connectors"] if c["junction"] == CENTER]
    for name, destinations in EXPECTED.items():
        incoming = sorted([c for c in connectors if c["from"] == W[name]], key=lambda c:c["from_lane"])
        print(name,[(c["from_lane"],c["to"],c["to_lane"]) for c in incoming])
        assert [c["to"] for c in incoming] == [W[dest] for dest in destinations]
        assert len({(c["to"],c["to_lane"]) for c in incoming}) == 4
    split = [c for c in data["connectors"] if c["junction"] == "7579397565" and c["from"] == "1379416930"]
    assert sorted(c["from_lane"] for c in split if c["to"]==W["SW"]) == [0,1,2,3]
    assert [c["from_lane"] for c in split if c["to"]=="361929225"] == [3]
    assert any(r["id"]=="16238516" for r in data["restrictions"])
    for restriction in data["restrictions"]:
        for c in data["connectors"]:
            if c["from"] == restriction["from"] and c["junction"] == restriction["via"]:
                assert (c["to"] == restriction["to"]) == restriction["restriction"].startswith("only_")
    assert data["tile_size"] == 250
    for kind in ["buildings","connectors","junctions","parking","roads","signals","trees"]:
        owners = [idx for t in data["tiles"] for idx in t[kind]]
        assert sorted(owners) == list(range(len(data[kind])))
        for t in data["tiles"]:
            assert not set(t[kind]).intersection(t["overlap"].get(kind, []))
    print("Source alignment, ownership and lane checks passed")


if __name__ == "__main__":
    check_terrain()
    check_map()
