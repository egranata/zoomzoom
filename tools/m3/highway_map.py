"""Build a small, offline US 93 launcher overview from the OSM road extracts."""
import argparse
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SCALE = .00363
MILE = 1609.344 * SCALE


def path(points):
    return "M" + " ".join(f"{403+x*SCALE:.1f},{410+z*SCALE:.1f}" for x, z in points)


def generate(source):
    layers = [[], [], [], []]
    for name in ("mission", "bitterroot", "city"):
        pack = ROOT / "game/city.json" if name == "city" else source / f"{name}.json"
        region = json.loads(pack.read_text())
        for road in region["roads"]:
            kind = road["tags"]["highway"]
            if kind in {"primary", "motorway", "trunk"}:
                layers[2].append(path(road["points"]))
            elif kind in {"secondary", "tertiary", "motorway_link", "trunk_link"}:
                layers[1].append(path(road["points"]))
            elif kind == "residential":
                layers[0].append(path(road["points"]))
        if name != "city":
            layers[3].append(path(region["route"]))

    with (ROOT / "game/art/highway.svg").open("w") as svg:
        print('<svg xmlns="http://www.w3.org/2000/svg" width="1560" height="1440" viewBox="0 0 780 720">'
              '<rect width="780" height="720" fill="#112c36"/>', file=svg)
        for i in range(14):
            pos = (i + .5) * MILE * 10
            print(f'<path stroke="#183742" fill="none" d="M{pos:.2f} 0v720M0 {pos:.2f}h780"/>', file=svg)
        styles = [(0, "#456573", .75), (1, "#537b81", 1.2), (2, "#87a6a7", 2.2),
                  (3, "#244d57", 12), (3, "#80f1c0", 3.5)]
        for i, color, width in styles:
            print(f'<path fill="none" stroke="{color}" stroke-width="{width}" stroke-linejoin="round" '
                  f'stroke-linecap="round" d="{"".join(layers[i])}"/>', file=svg)
        print(f'<path stroke="#adc4cc" fill="none" stroke-width="2" '
              f'd="M38 659v6h{MILE*10:.2f}v-6"/></svg>', file=svg)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=ROOT / "game/m3")
    generate(parser.parse_args().source)
