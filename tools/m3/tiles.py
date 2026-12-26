"""Deterministic, engine-independent scenery inputs on a local east/south grid."""
from __future__ import annotations

from collections import defaultdict
from copy import deepcopy
from fractions import Fraction
import hashlib
import json
import math
import re

SCHEMA = "drive.scenery/1"
MAX_CELLS = 65536
_TOKEN = re.compile(r"[A-Za-z0-9][A-Za-z0-9_.:-]{0,255}")


def _check(ok, message):
    if not ok:
        raise ValueError(message)


def _token(value):
    return isinstance(value, str) and _TOKEN.fullmatch(value)


def _number(value):
    return type(value) in (float, int) and abs(value) <= 1e9 and math.isfinite(value)


def _json(value):
    if type(value) is dict:
        for k, v in value.items():
            _check(isinstance(k, str), "non-string JSON key")
            _json(v)
    elif type(value) is list:
        for v in value:
            _json(v)
    else:
        _check(value is None or type(value) in (float, int, str, bool), "not JSON")


def canonical(obj) -> bytes:
    """Serialize JSON without implicit key coercions or nonfinite numbers."""
    try:
        _json(obj)
        return json.dumps(obj, ensure_ascii=False, allow_nan=False, sort_keys=True,
                          separators=(",", ":")).encode("utf-8")
    except (RecursionError, UnicodeError) as exc:
        raise ValueError("invalid JSON value") from exc


def digest(obj) -> str:
    return hashlib.sha256(canonical(obj)).hexdigest()


def _shape(feature):
    if feature["kind"] in ("building", "parking", "landuse", "polygon"):
        return "polygon"
    if feature["kind"] in ("road", "river", "line"):
        return "line"
    return feature.get("shape", "point" if len(feature["points"]) == 1 else "line")


def _validate(feature):
    _check(type(feature) is dict and {"id", "kind", "points"} <= feature.keys()
           <= {"id", "kind", "points", "attrs", "shape"}, "invalid feature fields")
    _check(_token(feature["id"]) and _token(feature["kind"]), "invalid feature identity")
    attrs = feature.get("attrs", {})
    _check(type(attrs) is dict, "expected attrs object")
    for name in ("width", "height"):
        if name in attrs:
            _check(_number(attrs[name]) and 0 < attrs[name] <= 10000, "invalid "+name)
    pts = feature["points"]
    _check(type(pts) is list and pts, "empty geometry")
    for p in pts:
        _check(type(p) is list and len(p) == 2 and all(map(_number, p)), "invalid x,z")
    shape = _shape(feature)
    _check(shape in ("point", "line", "polygon") and feature.get("shape", shape) == shape,
           "invalid shape")
    if shape == "point":
        _check(len(pts) == 1, "invalid point")
    elif shape == "line":
        _check(any(p != pts[0] for p in pts), "collapsed line")
    else:
        # Avoid cancellation for small footprints far from the chart origin.
        vertices = [(Fraction(str(x)), Fraction(str(z))) for x, z in pts]
        area = sum(vertices[i-1][0]*z - vertices[i-1][1]*x
                   for i, (x, z) in enumerate(vertices))
        _check(len(pts) >= 3 and area != 0, "collapsed polygon")
    canonical(feature)


def resolve(features, overrides=()) -> list[dict]:
    """Apply a single validated patch per ID against the original snapshot."""
    _check(isinstance(features, (list, tuple)) and isinstance(overrides, (list, tuple)),
           "features and overrides must be sequences")
    records = {}
    for feature in features:
        _validate(feature)
        key = feature["id"]
        _check(key not in records, "duplicate feature "+key)
        records[key] = deepcopy(feature)
    edited = set()
    for edit in overrides:
        _check(type(edit) is dict and _token(edit.get("id")), "invalid edit identity")
        canonical(edit)
        key, op = edit["id"], edit.get("op")
        _check(key not in edited, "conflicting edits for "+key)
        edited.add(key)
        _check(op in ("override", "suppress", "add", "replace"), "unknown operation")
        required = {"op", "id", "source"}
        if op != "add":
            required.add("expect")
        if op == "override":
            required.add("attrs")
        if op in ("add", "replace"):
            required.add("feature")
        _check(required <= edit.keys() <= required | {"reason"}, "invalid edit fields")
        for field in ("source", "reason"):
            if field in edit:
                _check(isinstance(edit[field], str) and edit[field].strip(), "missing "+field)
        if op == "add":
            _check(key not in records, "add collides with "+key)
        else:
            _check(key in records, "missing base feature "+key)
            _check(edit["expect"] == digest(records[key]), "stale patch for "+key)
        if op == "suppress":
            del records[key]
        elif op == "override":
            _check(type(edit["attrs"]) is dict and edit["attrs"], "empty attribute patch")
            records[key].setdefault("attrs", {}).update(deepcopy(edit["attrs"]))
            _validate(records[key])
        else:
            replacement = edit["feature"]
            _validate(replacement)
            _check(key == replacement["id"], "replacement changes identity")
            records[key] = deepcopy(replacement)
    return [records[k] for k in sorted(records)]


def _cell(p, size):
    return p[0]//size, p[1]//size


def _id(cell):
    return f"{cell[0]},{cell[1]}"


def _cuts(a, b, size):
    lo, hi = sorted((a, b))
    first, last = lo//size, hi//size
    _check(last-first < MAX_CELLS, "oversized segment")
    for index in range(first+1, last+1):
        yield (index*size-a)/(b-a)


def coverage(feature, size: int) -> tuple[str, set[str]]:
    """Return one owner and conservative intersecting cells, including endpoints."""
    _validate(feature)
    _check(type(size) is int and size > 0, "invalid grid size")
    pts = [(Fraction(str(x)), Fraction(str(z))) for x,z in feature["points"]]
    owner = _id(_cell(min(pts), size))
    pad = Fraction(str(feature.get("attrs", {}).get("width", 0)))/2
    touched = set()

    def span(a, b):
        x0 = (min(a[0],b[0])-pad)//size
        z0 = (min(a[1],b[1])-pad)//size
        x1 = (max(a[0],b[0])+pad)//size
        z1 = (max(a[1],b[1])+pad)//size
        _check((1+x1-x0)*(1+z1-z0) <= MAX_CELLS, "oversized footprint")
        for x in range(x0,x1+1):
            for z in range(z0,z1+1):
                touched.add((x,z))
        _check(len(touched) <= MAX_CELLS, "oversized coverage")

    if _shape(feature) == "polygon":
        # Conservative bounds cover interiors, even for concave footprints.
        xs, zs = zip(*pts)
        span((min(xs),min(zs)),(max(xs),max(zs)))
    elif len(pts) == 1:
        span(pts[0],pts[0])
    else:
        # Split exactly at grid lines. A fixed-distance sampler can skip an
        # arbitrarily short segment through the corner of a neighboring cell.
        for a,b in zip(pts,pts[1:]):
            if _cell(a,size) == _cell(b,size):
                span(a,b)
                continue
            ts = {0, 1, *_cuts(a[0],b[0],size), *_cuts(a[1],b[1],size)}
            prev = a
            for t in sorted(ts)[1:]:
                p = (a[0]+(b[0]-a[0])*t,a[1]+(b[1]-a[1])*t)
                if pad:
                    span(prev,p)
                else:
                    mid = ((prev[0]+p[0])/2,(prev[1]+p[1])/2)
                    touched.update((_cell(prev,size),_cell(mid,size),_cell(p,size)))
                prev = p
            _check(len(touched) <= MAX_CELLS, "oversized coverage")
    return owner, {_id(c) for c in touched}


def build_tiles(region: dict, features, overrides=(), *, lod=0, quality="standard",
                seed=0, generator="1", assets="1") -> dict[str,dict]:
    """Build independent JSON payloads; no disk access or live data fetching."""
    _check(type(region) is dict and _token(region.get("id")) and _token(region.get("snapshot")),
           "region requires id and snapshot")
    size = region.get("tile_size", 250)
    _check(type(size) is int and size>0, "invalid grid size")
    _check(type(lod) is int and 0<=lod<=30 and type(seed) is int, "invalid lod or seed")
    _check(all(_token(v) for v in (quality, generator, assets)), "invalid generation options")
    result = resolve(features, overrides)
    edits = {patch["id"]:digest(patch) for patch in overrides}
    groups = defaultdict(list)
    for f in result:
        owner, cells = coverage(f,size)
        record = {"id":f["id"],"owner":owner,"digest":digest(f)}
        if f["id"] in edits:
            record["patch"] = edits[f["id"]]
        for cell in cells:
            groups[cell].append((record,f))
    tiles = {}
    identity = {"schema":SCHEMA,"region_id":region["id"],"snapshot":region["snapshot"],
                "tile_size":size,"region_digest":digest(region),"lod":lod,
                "quality":quality,"seed":seed,"generator":generator,"assets":assets}
    for cell in sorted(groups):
        owned, refs, changes = [], [], {}
        for record, feature in groups[cell]:
            if cell == record["owner"]:
                owned.append(feature)
            else:
                refs.append(record.copy())
            if "patch" in record:
                changes[record["id"]] = record["patch"]
        tile = {**identity, "id":cell, "owned":owned, "refs":refs,
                "dependencies":sorted({r["owner"] for r in refs}),"patches":changes}
        tile["key"] = digest(tile)
        tiles[cell] = tile
    return tiles

def build_curated_tiles(region, features, overrides=(), *, eligibility, **options):
    """Apply the geographic curation policy to an east/south metric chart.

    The stable source anchor selects eligibility independently of the player
    or requesting tile. A replacement may not move outside the same area.
    """
    from .regions import lookup

    _check(eligibility in ("missoula_lolo", "south_lake_union", "elko"), "unknown curation set")
    origin = region.get("origin") if isinstance(region, dict) else None
    _check(isinstance(origin, dict) and all(_number(origin.get(k)) for k in (
        "lat", "lon", "east_per_degree", "north_per_degree")), "invalid chart")
    _check(origin["east_per_degree"]>0 and origin["north_per_degree"]>0, "invalid scales")
    # Validate edits before looking up anchors. Additions lack a base and
    # suppressions lack a replacement, so inspect both sides of each edit.
    final = resolve(features, overrides)
    changed = {edit["id"] for edit in overrides}
    for record in (*features, *final):
        if record["id"] in changed:
            x, z = min(record["points"])
            lat = origin["lat"] - z / origin["north_per_degree"]
            lon = origin["lon"] + x / origin["east_per_degree"]
            _check(lookup(lat, lon) == eligibility, "outside curation area "+record["id"])
    return build_tiles(region, features, overrides, **options)
