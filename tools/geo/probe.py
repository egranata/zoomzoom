"""M0 source smoke test. Input and output coordinates are WGS84 longitude, latitude."""
import argparse
import hashlib
import json
import math
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
from urllib.parse import urlencode
from urllib.request import Request, urlopen
import xml.etree.ElementTree as ET

# Search boxes, not release boundaries.
REGIONS = {
    "missoula": ("montana", (-114.066, 46.81, -113.99, 46.86)),
    "elko": ("nevada", (-115.735, 40.81, -115.66, 40.91)),
}
EPQS = "https://epqs.nationalmap.gov/v1/json"
BASE = "https://download.geofabrik.de/north-america/us/"


def source(url, destination):
    if destination.exists():
        return
    request = Request(url, headers={"User-Agent": "Drive-M0-source-probe/1.0"})
    with urlopen(request, timeout=90) as response:
        with tempfile.TemporaryDirectory(dir=destination.parent) as tmp:
            partial = Path(tmp) / destination.name
            total = 0
            with partial.open("wb") as stream:
                while chunk := response.read(1024 * 1024):
                    stream.write(chunk)
                    total += len(chunk)
            if not total or int(response.headers.get("Content-Length", total)) != total:
                raise ValueError(f"incomplete download from {url}")
            partial.replace(destination)


def extract(pbf, box, destination):
    if destination.exists():
        return
    with tempfile.TemporaryDirectory(dir=destination.parent) as tmp:
        partial = Path(tmp) / destination.name
        subprocess.run(["osmium", "extract", "-b", ",".join(map(str, box)),
                        "-s", "complete_ways", "-o", str(partial), str(pbf)], check=True)
        partial.replace(destination)


def read_road(region, path):
    west, south, east, north = REGIONS[region][1]
    nodes = {}
    roads = {}
    counts = {"node": 0, "way": 0, "relation": 0}
    for _, item in ET.iterparse(path):
        if item.tag not in counts:
            continue
        counts[item.tag] += 1
        ident = item.attrib["id"]
        if item.tag == "node":
            x, y = float(item.attrib["lon"]), float(item.attrib["lat"])
            if west <= x <= east and south <= y <= north:
                nodes[ident] = (x, y)
        elif item.tag == "way":
            tags = {t.attrib["k"]: t.attrib["v"] for t in item.findall("tag")}
            name = tags.get("name", "")
            if region == "missoula":
                match = name in ("Brooks Street", "South Reserve Street") and tags.get(
                    "highway") in ("trunk", "primary", "secondary", "tertiary")
            else:
                match = (tags.get("highway") == "motorway"
                         and re.search(r"(?:^|;)\s*I[ -]?80\s*(?:;|$)", tags.get("ref", ""))
                         and tags.get("oneway", "yes") in ("yes", "true", "1", "-1"))
            if match:
                ids = [nd.attrib["ref"] for nd in item.findall("nd")]
                if tags.get("oneway") == "-1":
                    ids.reverse()
                roads[ident] = (ids, tags)
        item.clear()

    candidates = {}
    for way, (ids, tags) in sorted(roads.items()):
        for a, b in zip(ids, ids[1:]):
            if a not in nodes or b not in nodes or nodes[a] == nodes[b]:
                continue
            if region == "missoula":
                for ref in (a, b):
                    candidates.setdefault(ref, {})[tags["name"]] = way
            elif nodes[a][0] < nodes[b][0]:
                candidates[a] = {"eastbound": way}
    if region == "missoula":
        candidates = {k: v for k, v in candidates.items() if len(v) == 2}
    if not candidates:
        raise ValueError(f"{region}: no verified candidate in {path}")
    ref = min(candidates, key=lambda i: (math.dist(nodes[i], ((west + east)/2, (south + north)/2)), i))
    approaches = (sorted(i for i, (ids, _) in roads.items() if ref in ids)
                  if region == "missoula" else list(candidates[ref].values()))
    return {"osm_node": ref, "lon": nodes[ref][0], "lat": nodes[ref][1],
            "roads": [{"osm_way": i, "tags": roads[i][1]} for i in approaches],
            "objects": counts}


def inventory(path):
    with path.open("rb") as stream:
        return {"bytes": path.stat().st_size, "sha256": hashlib.file_digest(stream, "sha256").hexdigest()}


def probe(region, cache, fetch):
    state, box = REGIONS[region]
    xml = cache / (region + ".osm")
    pbf = cache / (state + "-latest.osm.pbf")
    point = cache / (region + ".json")
    if fetch:
        cache.mkdir(parents=True, exist_ok=True)
        source(BASE + pbf.name, pbf)
        extract(pbf, box, xml)
    result = read_road(region, xml)
    query = urlencode(dict(x=result["lon"], y=result["lat"], wkid=4326,
                           units="Meters", includeDate="true"))
    if fetch:
        source(EPQS + "?" + query, point)
    data = json.loads(point.read_bytes())
    for unit in ("unit", "units"):
        if unit in data and str(data[unit]).strip().lower() not in ("m", "meter", "meters"):
            raise ValueError(f"{region}: expected elevation in meters")
    location = data["location"]
    for axis, field in [("x", "lon"), ("y", "lat")]:
        if not math.isclose(float(location[axis]), result[field], abs_tol=1e-6):
            raise ValueError(f"{region}: elevation coordinates mismatch")
    height = float(data["value"])
    if not 500 <= height <= 3000:
        raise ValueError(f"{region}: implausible elevation in meters")
    result.update(elevation_m=height, elevation_url=EPQS + "?" + query,
                  files={p.name: inventory(p) for p in (xml, point, pbf) if p.exists()},
                  attribution="© OpenStreetMap contributors (ODbL), USGS 3DEP via EPQS")
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cache", type=Path, default=Path(os.getenv("XDG_CACHE_HOME",
                        Path.home() / ".cache")) / "drive" / "m0")
    parser.add_argument("--region", choices=REGIONS)
    parser.add_argument("--fetch", action="store_true", help="download statewide PBFs and query two elevation points")
    args = parser.parse_args()
    try:
        selected = [args.region] if args.region else REGIONS
        results = {key: probe(key, args.cache, args.fetch) for key in selected}
    except (OSError, ValueError, TypeError, KeyError, ET.ParseError, subprocess.CalledProcessError) as exc:
        parser.error(str(exc))
    json.dump(results, sys.stdout, indent=2, sort_keys=True, allow_nan=False)
    print()


if __name__ == "__main__":
    main()
