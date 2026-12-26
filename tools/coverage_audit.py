"""Offline inventory of installed drive sets. Run from the repository root."""
from argparse import ArgumentParser
from collections import defaultdict
import gzip
from hashlib import sha256
import json
from math import ceil, floor, hypot
from pathlib import Path
import re

from m3.regions import _nearby_distance

ROOT = Path(__file__).resolve().parents[1]
GAME = ROOT / "game"
PACK = GAME / "m3"
CELL = 250


def checked(path, expected):
    blob = path.read_bytes()
    if sha256(blob).hexdigest() != expected:
        raise ValueError(f"Digest mismatch: {path}")
    return blob


def cells_in_polygon(rings, origin):
    """A closed polygon touches a cell edge or contains the cell center."""
    rings = [[((lon - origin["lon"]) * origin["east_per_degree"] / CELL,
               (origin["lat"] - lat) * origin["north_per_degree"] / CELL)
              for lon, lat in ring] for ring in rings]
    edges = [(a, b) for ring in rings for a, b in zip(ring, ring[1:])]

    def touches(a, b, i, j):
        lo, hi = 0., 1.
        for start, end, corner in zip(a, b, (i, j)):
            if start == end:
                if not corner <= start <= corner + 1:
                    return False
                continue
            u = (corner - start) / (end - start)
            v = (corner + 1 - start) / (end - start)
            lo, hi = max(lo, min(u, v)), min(hi, max(u, v))
        return lo <= hi

    xs, zs = zip(*rings[0])
    for i in range(ceil(min(xs)) - 1, floor(max(xs)) + 1):
        for j in range(ceil(min(zs)) - 1, floor(max(zs)) + 1):
            if any(touches(a, b, i, j) for a, b in edges):
                yield i, j
                continue
            cuts = sum((z > j + .5) != (v > j + .5)
                       and x + (u - x) * (j + .5 - z) / (v - z) > i + .5
                       for (x, z), (u, v) in edges)
            if cuts % 2:
                yield i, j


def required_cells(folder, policy, origin):
    if folder == "seattle":
        yield from cells_in_polygon(policy["south_lake_union"]["rings"], origin)
    else:
        disk = policy["elko"]
        # Use the chart's 185 m allowance for a 176.78 m half diagonal.
        # This is a conservative superset of intersecting cells.
        radius = disk["radius_m"] + 185
        limit = ceil(radius / CELL) + 2
        center = disk["center"]
        if any(center[k] != origin[k] for k in ("lat", "lon")):
            raise ValueError("Elko origin moved")
        for i in range(-limit, limit):
            for j in range(-limit, limit):
                lat = origin["lat"] - (j + .5) * CELL / origin["north_per_degree"]
                lon = origin["lon"] + (i + .5) * CELL / origin["east_per_degree"]
                if _nearby_distance(lat, lon, center) <= radius:
                    yield i, j


def candidate(road):
    tags = road["tags"]
    return all(tags.get(key) not in ("private", "no")
               for key in ("access", "vehicle", "motor_vehicle", "motorcar"))


def service_distance(points, service):
    """Distance from mean footprint vertex to the closest eligible service line."""
    x, z = (sum(axis) / len(points) for axis in zip(*points))
    closest = float("inf")
    for road in service:
        for (a, b), (c, d) in zip(road, road[1:]):
            dx, dz = c - a, d - b
            length2 = dx*dx + dz*dz
            if length2:
                t = max(0., min(1., ((x-a)*dx + (z-b)*dz) / length2))
                closest = min(closest, hypot(x-a-t*dx, z-b-t*dz))
    return closest


def inventory(folder, policy, details):
    root = PACK / folder
    digest = (root / "catalog.sha256").read_text().strip()
    catalog = json.loads(checked(root / "catalog.json", digest))
    cells = set(map(tuple, catalog["cells"]))
    terrain = root / "terrain.bin"
    roads = {}
    fuel = {}

    def add(features):
        for road in features["roads"]:
            key = road["id"]
            if roads.setdefault(key, road) != road:
                raise ValueError(f"{folder} conflicting way {key}")
        for tile in [features] if "coverage" in features else features["tiles"]:
            for building in tile.get("buildings", []):
                if building.get("tags", {}).get("amenity") == "fuel":
                    fuel[building["id"]] = building["points"]

    if folder == "pack":
        city = json.loads((GAME / "city.json").read_bytes())
        add(city)
        origin = city["origin"]
        terrain = PACK / "terrain.bin"
        expected = re.search(r'const EXPECTED := "([a-f0-9]{64})"',
                             (GAME / "terrain_grid.gd").read_text())[1]
    else:
        origin = catalog["origin"]
        expected = catalog["terrain"]
    checked(terrain, expected)
    span = catalog["span"]
    owners = defaultdict(set)
    for x, z in cells:
        name = str(z * CELL // span) if folder == "pack" else f"{x * CELL // span}_{z * CELL // span}"
        owners[name].add((x, z))
    missing = owners.keys() - catalog["bands"].keys()
    if missing:
        raise ValueError(f"{folder} missing bands {sorted(missing)}")
    for name, spec in catalog["bands"].items():
        blob = checked(root / f"{name}.bin", spec["sha"])
        if len(blob) != spec["size"]:
            raise ValueError(f"{folder} wrong size {name}")
        if "raw_size" in spec:
            blob = gzip.decompress(blob)
            if len(blob) != spec["raw_size"]:
                raise ValueError(f"{folder} wrong raw size {name}")
        band = json.loads(blob)
        physical = {(tile["x"], tile["z"]) for tile in band["tiles"]}
        if len(physical) != len(band["tiles"]) or physical != owners[name]:
            raise ValueError(f"{folder} duplicate, missing or misplaced tiles in band {name}")
        add(band)
    if folder == "pack":
        required = set(map(tuple, policy["missoula_lolo"]["cells"]))
        cells.update(map(tuple, city["coverage"]["cells"]))
        for name in ("mission", "bitterroot"):
            source = json.loads((PACK / f"{name}.json").read_bytes())
            required.update(map(tuple, source["coverage"]["cells"]))
            if any(roads.get(r["id"]) != r for r in source["roads"]):
                raise ValueError(f"{name} lost or changed a compiled way")
        tiles = {(t["x"], t["z"]) for t in city["tiles"]}
        if not tiles.issuperset(map(tuple, city["coverage"]["cells"])):
            raise ValueError("Incomplete city tiles")
    else:
        required = set(required_cells(folder, policy, origin))
    gaps = required - cells
    if gaps:
        raise ValueError(f"{folder} missing {len(gaps)} cells, e.g. {min(gaps)}")

    graph = defaultdict(set)
    ways = {key: r for key, r in roads.items() if candidate(r)}
    for key, road in ways.items():
        nodes = road["nodes"]
        if len(nodes) < 2 or len(nodes) != len(road["points"]):
            raise ValueError(f"{folder} invalid way {key}")
        for a, b in zip(nodes, nodes[1:]):
            if a != b:
                graph[a].add(b)
                graph[b].add(a)
    component = {}
    sizes = []
    for node in sorted(graph):
        if node in component:
            continue
        stack = [node]
        count = 0
        while stack:
            current = stack.pop()
            if current in component:
                continue
            component[current] = len(sizes)
            count += 1
            stack.extend(n for n in graph[current] if n not in component)
        sizes.append(count)
    largest = sizes.index(max(sizes))
    ends = {node for node, neighbors in graph.items() if len(neighbors) == 1}
    outliers = ramps = 0
    for key, road in sorted(ways.items()):
        nodes = road["nodes"]
        outside = component[nodes[0]] != largest
        dangling = ends.intersection((nodes[0], nodes[-1]))
        ramp = road["tags"]["highway"].endswith("_link")
        ramps += int(bool(dangling) and ramp)
        outliers += int(outside)
        if details and (outside or dangling):
            print(json.dumps(dict(region=folder, way=key, name=road["name"],
                                  outside_main=outside, link=ramp, ends=sorted(dangling))))
    service = [r["points"] for r in ways.values() if r["tags"]["highway"] == "service"]
    near = 0
    for key, points in sorted(fuel.items()):
        distance = service_distance(points, service)
        near += int(distance <= 30)
        if details:
            print(json.dumps(dict(region=folder, fuel_building=key, service_m=round(distance, 2))))
    print(folder, "catalog", digest, "terrain", expected)
    print(folder, "bands", len(catalog["bands"]), "cells", len(cells), "required", len(required),
          "ways", len(roads), "candidates", len(ways), "components", len(sizes), "outside", outliers,
          "ends", len(ends), "dangling links", ramps, "fuel buildings", len(fuel),
          "within 30 m", near)


def main():
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("--details", action="store_true", help="also list suspect way IDs as JSON lines")
    args = parser.parse_args()
    policy = json.loads((PACK / "regions.json").read_bytes())["overrides"]
    for item in policy.values():
        source = item["source"]
        checked(ROOT / source["file"], source["sha256"])
    for folder in ("pack", "elko", "seattle"):
        inventory(folder, policy, args.details)


if __name__ == "__main__":
    main()
