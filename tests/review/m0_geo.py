"""Review the CLI with disposable, deliberately synthetic OSM/USGS fixtures."""
import json
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory

TOOL = Path(__file__).resolve().parents[2] / "tools/geo/probe.py"


def query(cache, accept, *args):
    result = subprocess.run([sys.executable, TOOL, "--cache", cache, *args],
                            cwd=cache, text=True, capture_output=True, timeout=10)
    if result.returncode < 0 or "Traceback" in result.stderr:
        raise RuntimeError(result.stderr)
    if accept != (result.returncode == 0):
        raise AssertionError((args, result.stdout, result.stderr))
    if accept:
        return json.loads(result.stdout)


def way(number, a, b, **tags):
    body = "".join(f'<tag k="{key}" v="{val}"/>' for key, val in tags.items())
    return f'<way id="{number}"><nd ref="{a}"/><nd ref="{b}"/>{body}</way>'


def fixture(cache, region, x, y, z, ways):
    nodes = "".join(f'<node id="{i}" lon="{x+dx}" lat="{y+dy}"/>'
                    for i, dx, dy in [(1, 0, 0), (2, .001, 0), (3, 0, .001)])
    (cache / f"{region}.osm").write_text(
        f'<osm version="0.6">{nodes}{ways}</osm>')
    (cache / f"{region}.json").write_text(json.dumps({
        "value": str(z), "location": {"x": x, "y": y}}))


def test():
    with TemporaryDirectory(prefix="Drive map review ") as folder:
        cache = Path(folder)
        query(cache, False)
        fixture(cache, "missoula", -114.03, 46.84, 967.5,
                way(34, 2, 1, highway="primary", name="Brooks Street")
                + way(35, 1, 3, highway="primary", name="South Reserve Street"))
        query(cache, True, "--region", "missoula")
        query(cache, False)
        elko = way(90, 1, 2, highway="motorway", ref="I 80", oneway="yes")
        fixture(cache, "elko", -115.71, 40.86, 1540.5, elko)
        data = query(cache, True)
        for region, height in [("missoula", 967.5), ("elko", 1540.5)]:
            if abs(float(data[region]["elevation_m"]) - height) > 0.001:
                raise AssertionError(data)
        for bad in ["-1000000", "NaN", "Infinity", ""]:
            fixture(cache, "elko", -115.71, 40.86, bad, elko)
            query(cache, False, "--region", "elko")
        fixture(cache, "elko", -115.71, 40.86, 1540.5, elko)
        epqs = cache / "elko.json"
        epqs.write_text(json.dumps({**json.loads(epqs.read_text()), "unit": "Feet"}))
        query(cache, False)
        (cache / "elko.json").write_bytes((cache / "missoula.json").read_bytes())
        query(cache, False)
        fixture(cache, "elko", -115.71, 40.86, 1540.5,
                way(90, 2, 1, highway="motorway", ref="I 80", oneway="yes"))
        query(cache, False)
        print("Synthetic CLI checks passed. No real data claims.")


if __name__ == "__main__":
    test()
