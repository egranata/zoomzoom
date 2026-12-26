"""Build independently verifiable US 93 strips in the Missoula frame."""
from hashlib import sha256
import json
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "game" / "m3"
SPAN = 4000


def encode(obj):
    return json.dumps(obj, separators=(",", ":"), sort_keys=True).encode()


def blocked_trees(city, roads):
    """Reserve the new road and shoulder before any streamed geometry loads."""
    grid = {}
    for x, z in city["trees"]:
        grid.setdefault((x // 100, z // 100), []).append((x, z))
    for road in roads:
        radius = road["width"] / 2 + 1.6
        for (x, z), (u, v) in zip(road["points"], road["points"][1:]):
            dx, dz = u - x, v - z
            length2 = dx * dx + dz * dz
            if not length2:
                continue
            for i in range(math.floor((min(x, u)-radius)/100), math.floor((max(x, u)+radius)/100)+1):
                for j in range(math.floor((min(z, v)-radius)/100), math.floor((max(z, v)+radius)/100)+1):
                    for a, b in grid.get((i, j), ()):
                        t = max(0, min(1, ((a-x)*dx + (b-z)*dz) / length2))
                        if math.hypot(a-x-t*dx, b-z-t*dz) < radius:
                            yield a, b


def build(out):
    out.mkdir(exist_ok=True)
    catalog = dict(span=SPAN, bands={}, spawns=[], cells=[])
    city = json.loads((ROOT.parent / "city.json").read_bytes())
    occupied = {(t["x"], t["z"]): t for t in city["tiles"]}
    removed = set()
    for region in ("bitterroot", "mission"):
        src = json.loads((ROOT / (region + ".json")).read_bytes())
        assert src["origin"] == city["origin"] and src["tile_size"] == 250
        catalog["spawns"].extend(src["spawns"])
        removed.update(blocked_trees(city, src["roads"]))
        cells = src["coverage"]["cells"]
        catalog["cells"].extend(cells)
        for band in sorted({z * 250 // SPAN for x, z in cells} |
                           {t["z"] * 250 // SPAN for t in src["tiles"]}):
            lo, hi = band * SPAN, (band + 1) * SPAN
            item = dict(tiles=[], roads=[], junctions=[])
            for road in src["roads"]:
                zs = [p[1] for p in road["points"]]
                if min(zs) <= hi and max(zs) >= lo:
                    item["roads"].append(road)
            item["junctions"] = [j for j in src["junctions"] if lo <= j["point"][1] < hi]
            for t in src["tiles"]:
                if not lo <= t["z"] * 250 < hi:
                    continue
                tile = dict(x=t["x"], z=t["z"])
                for kind in ("trees", "parking", "buildings"):
                    tile[kind] = [src[kind][i] for i in t[kind]]
                if any(tile[k] for k in ("trees", "parking", "buildings")):
                    key = (t["x"], t["z"])
                    if key in occupied:
                        for kind in ("trees", "parking", "buildings"):
                            tile[kind].extend(city[kind][i] for i in occupied[key][kind])
                    item["tiles"].append(tile)
            blob = encode(item)
            assert str(band) not in catalog["bands"]
            catalog["bands"][str(band)] = dict(sha=sha256(blob).hexdigest(), size=len(blob))
            (out / f"{band}.bin").write_bytes(blob)
    catalog["blocked_trees"] = sorted(removed)
    blob = encode(catalog)
    (out / "catalog.json").write_bytes(blob)
    (out / "catalog.sha256").write_text(sha256(blob).hexdigest())


if __name__ == "__main__":
    build(ROOT / "pack")
