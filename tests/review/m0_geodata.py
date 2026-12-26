"""Independently query the original PBF for each reported feature and point."""
import json
import os
from pathlib import Path
import subprocess
import sys
import xml.etree.ElementTree as ET

BASE = Path(__file__).resolve().parents[2]
CACHE = BASE / ".deps/geo"
OSMIUM = BASE / ".deps/usr/bin/osmium"
ENV = dict(os.environ, LD_LIBRARY_PATH=str(BASE / ".deps/usr/lib64"))
probe = subprocess.check_output([sys.executable, BASE / "tools/geo/probe.py",
                                 "--cache", CACHE], timeout=90)
data = json.loads(probe)
for area, state, lo, hi in [("missoula", "montana", 880, 1100),
                           ("elko", "nevada", 1430, 1800)]:
    entry = data[area]
    node = entry["osm_node"]
    ways = {i["osm_way"]: i["tags"] for i in entry["roads"]}
    pbf = CACHE / f"{state}-latest.osm.pbf"
    records = ET.fromstring(subprocess.check_output(
        [OSMIUM, "getid", pbf, "n"+node, *["w"+w for w in ways], "-f", "osm"],
        env=ENV, timeout=120))
    coords = records.find("node").attrib
    assert coords["id"] == node
    for axis in ["lat", "lon"]:
        assert float(coords[axis]) == entry[axis]
    assert len(records.findall("way")) == len(ways) >= 1
    if area == "missoula":
        assert {t["name"] for t in ways.values()} == {"Brooks Street", "South Reserve Street"}
    for way in records.findall("way"):
        assert node in {nd.get("ref") for nd in way.findall("nd")}
        tags = {t.get("k"): t.get("v") for t in way.findall("tag")}
        assert tags == ways[way.get("id")]
        if area=="missoula":
            assert tags["name"] in {"Brooks Street", "South Reserve Street"}
        else:
            assert tags.get("highway") == "motorway" and "80" in tags["ref"]
    height = entry["elevation_m"]
    assert lo < height < hi
    epqs = json.loads((CACHE / f"{area}.json").read_bytes())
    assert float(epqs["value"]) == height
    print(area, node, list(ways), height, "m confirmed")
