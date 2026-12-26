"""M3 geographic policy. Run without arguments to rebuild the pinned manifest."""
import argparse
from functools import lru_cache
import hashlib
import json
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUTPUT = ROOT / "game/m3/regions.json"
CITY = ROOT / "game/city.json"
COVERAGE = ROOT / "docs/geo/coverage.json"
SLU = ROOT / "docs/geo/slu-feature.json"


def source(path):
    return {"file": str(path.relative_to(ROOT)), "sha256": hashlib.sha256(path.read_bytes()).hexdigest()}


def build():
    city = json.loads(CITY.read_bytes())
    elko = json.loads(COVERAGE.read_bytes())["elko"]
    slu = json.loads(SLU.read_bytes())
    if (slu["properties"]["NSDRGA_NAM"] != "South Lake Union" or slu["id"] != 34
            or slu["geometry"]["type"] != "Polygon"):
        raise ValueError("Unexpected SDCI feature")
    return {
        "schema": 1, "crs": "WGS84", "default": "automatic",
        "overrides": {
            "missoula_lolo": {
                "kind": "cells", "origin": city["origin"], "tile_size": city["tile_size"],
                "cells": city["coverage"]["cells"], "source": source(CITY),
            },
            "elko": {
                "kind": "disk", "center": elko["center"],
                "radius_m": elko["boundary"]["geodesic_radius_m"],
                "source": source(COVERAGE), "snapshot": elko["snapshot"],
            },
            "south_lake_union": {
                "kind": "polygon", "rings": slu["geometry"]["coordinates"],
                "source": {**source(SLU), "feature": slu["id"], "credit": "City of Seattle SDCI",
                           "url": "https://data.seattle.gov/d/mu4n-mz8g"},
            },
        },
        "attribution": "© OpenStreetMap contributors (ODbL), US Census Bureau, City of Seattle SDCI",
        "samples": [
            {"name": name, "lat": lat, "lon": lon, "expected": expected,
             **({"osm_node": str(node)} if node else {})}
            for name, lat, lon, expected, node in [
                ("Brooks and Reserve", 46.8365919, -114.0394796, "missoula_lolo", 7579296340),
                ("US 93 north of Missoula", 47.0081554, -114.1240352, "automatic", 1384700730),
                ("US 93 Mission Valley", 47.3215294, -114.1027626, "automatic", 43692264),
                ("US 93 Polson", 47.6943981, -114.1601962, "automatic", 7475039290),
                ("Lolo", 46.7568598, -114.0822998, "missoula_lolo", None),
                ("US 93 Bitterroot Valley", 46.6269008, -114.0831218, "automatic", 12464248952),
                ("US 93 Hamilton", 46.2450451, -114.1553775, "automatic", 45789359),
                ("Seattle Center", 47.6205, -122.3493, "automatic", None),
                ("Seattle South Lake Union", 47.623, -122.337, "south_lake_union", None),
                ("Seattle Capitol Hill", 47.623, -122.320, "automatic", None),
                ("I-80 west approach", 40.715485, -116.00069, "automatic", 139666670),
                ("I-80 east of Elko", 40.8794298, -115.7184214, "elko", 728623079),
                ("I-80 east departure", 40.9491927, -115.5296563, "automatic", 1369161455),
            ]
        ],
    }


def _nearby_distance(lat, lon, center):
    """Vincenty's inverse on WGS84, only called within a degree of Elko."""
    a, f = 6378137.0, 1 / 298.257223563
    b = a * (1 - f)
    u1, u2 = [math.atan((1 - f) * math.tan(math.radians(v))) for v in (center["lat"], lat)]
    s1, c1 = math.sin(u1), math.cos(u1)
    s2, c2 = math.sin(u2), math.cos(u2)
    delta = lam = math.radians(lon - center["lon"])
    for _ in range(20):
        sl, cl = math.sin(lam), math.cos(lam)
        ss = math.hypot(c2 * sl, c1 * s2 - s1 * c2 * cl)
        if ss == 0:
            return 0.0
        cs = s1 * s2 + c1 * c2 * cl
        sigma = math.atan2(ss, cs)
        sa = c1 * c2 * sl / ss
        ca2 = 1 - sa * sa
        cm = cs - 2 * s1 * s2 / ca2
        c = f * ca2 * (4 + f * (4 - 3 * ca2)) / 16
        nxt = delta + (1 - c) * f * sa * (
            sigma + c * ss * (cm + c * cs * (2 * cm * cm - 1)))
        if abs(nxt - lam) < 1e-15:
            break
        lam = nxt
    else:
        raise ArithmeticError("Elko distance failed to converge")
    u = ca2 * (a * a - b * b) / (b * b)
    scale = 1 + u / 16384 * (4096 + u * (-768 + u * (320 - 175 * u)))
    k = u / 1024 * (256 + u * (-128 + u * (74 - 47 * u)))
    correction = k * ss * (cm + k / 4 * (
        cs * (2 * cm * cm - 1) - k / 6 * cm * (4 * ss * ss - 3) * (4 * cm * cm - 3)))
    return b * scale * (sigma - correction)


def _polygon(lat, lon, rings):
    inside = False
    for ring in rings:
        for (x, y), (u, v) in zip(ring, ring[1:]):
            if min(x, u) <= lon <= max(x, u) and min(y, v) <= lat <= max(y, v):
                cross = (lon - x) * (v - y) - (lat - y) * (u - x)
                if abs(cross) <= 3e-14 * math.hypot(v - y, u - x):
                    return True
            if (y > lat) != (v > lat) and lon < x + (lat - y) * (u - x) / (v - y):
                inside = not inside
    return inside


@lru_cache(maxsize=1)
def _default():
    manifest = json.loads(OUTPUT.read_bytes())
    cells = manifest["overrides"]["missoula_lolo"]["cells"]
    return manifest, frozenset(map(tuple, cells))


def _index(offset):
    # Round-trip decimal WGS84 world coordinates can perturb a tile edge by nanometers.
    near = round(offset)
    return near if abs(near - offset) < 1e-11 else math.floor(offset)


def lookup(lat, lon, manifest=None):
    """Classify a WGS84 point in decimal degrees. The packaged default loads once."""
    if (any(type(v) not in (int, float) for v in (lat, lon))
            or not -90 <= lat <= 90 or not -180 <= lon <= 180):
        raise ValueError("Expected WGS84 latitude and longitude in decimal degrees")
    if manifest is None:
        manifest, cells = _default()
    else:
        cells = None
    regions = manifest["overrides"]
    grid = regions["missoula_lolo"]
    origin = grid["origin"]
    x = _index((lon - origin["lon"]) * origin["east_per_degree"] / grid["tile_size"])
    z = _index((origin["lat"] - lat) * origin["north_per_degree"] / grid["tile_size"])
    if ((x, z) in cells if cells is not None else [x, z] in grid["cells"]):
        return "missoula_lolo"
    disk = regions["elko"]
    center = disk["center"]
    if (abs(lat - center["lat"]) < 1 and abs(lon - center["lon"]) < 1
            and _nearby_distance(lat, lon, center) <= disk["radius_m"] + 1e-6):
        return "elko"
    if _polygon(lat, lon, regions["south_lake_union"]["rings"]):
        return "south_lake_union"
    return manifest["default"]


def serialize(manifest):
    return json.dumps(manifest, ensure_ascii=False, sort_keys=True, separators=(",", ":")) + "\n"


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--point", nargs=2, type=float, metavar=("LAT", "LON"))
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    if args.point:
        print(lookup(*args.point))
    else:
        result = build()
        for sample in result["samples"]:
            if lookup(sample["lat"], sample["lon"], result) != sample["expected"]:
                raise SystemExit(f"Unexpected sample classification: {sample}")
        contents = serialize(result)
        if args.check:
            if OUTPUT.read_bytes() != contents.encode():
                raise SystemExit("Stale M3 manifest")
        else:
            OUTPUT.parent.mkdir(parents=True, exist_ok=True)
            OUTPUT.write_bytes(contents.encode())
        print(f"Verified {len(result['samples'])} samples")
