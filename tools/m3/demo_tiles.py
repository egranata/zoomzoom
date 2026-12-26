"""Build a small offline scenery demonstration from two real Missoula footprints."""
import hashlib
import json
from pathlib import Path

from .tiles import build_curated_tiles, canonical, digest

ROOT = Path(__file__).resolve().parents[2]
FEATURES = ("112540284", "767445672")
PATCH = Path(__file__).with_name("wilma_override.json")


def sample():
    path = ROOT / "game/city.json"
    raw = path.read_bytes()
    data = json.loads(raw)
    region = {"id":"missoula_lolo", "snapshot":hashlib.sha256(raw).hexdigest(), "tile_size":250,
              "origin":data["origin"], "attribution":"© OpenStreetMap contributors"}
    records = {f["id"]: f for f in data["buildings"] if f["id"] in FEATURES}
    features = []
    for way in FEATURES:
        b = records[way]
        feature_id = "osm:way:"+way
        # A stable palette selection demonstrates the generated fallback.
        brick = ("#a5846c","#945f4c","#9c8774")[int(digest(feature_id)[:8],16)%3]
        features.append({"id":feature_id,"kind":"building","points":b["points"],
                         "attrs":{"height":b["height"], "style":"generated",
                                  "facade":brick, "tags":b["tags"]}})
    return region,features


def demo():
    region, features = sample()
    return build_curated_tiles(region, features, json.loads(PATCH.read_text(encoding="utf8")),
                               eligibility="missoula_lolo")


if __name__ == "__main__":
    print(canonical(demo()).decode("utf8"))
