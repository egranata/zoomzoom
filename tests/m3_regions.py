"""Run from any directory with python3 tests/m3_regions.py."""
import json
import math
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from tools.m3 import regions


class RegionTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.manifest = json.loads(regions.OUTPUT.read_bytes())

    def test_pinned_manifest(self):
        self.assertEqual(regions.OUTPUT.read_bytes(), regions.serialize(regions.build()).encode())
        self.assertEqual(set(self.manifest["overrides"]), {"elko", "missoula_lolo", "south_lake_union"})
        for point in self.manifest["samples"]:
            for data in (None, self.manifest):
                self.assertEqual(regions.lookup(point["lat"], point["lon"], data), point["expected"], point)

    def test_all_city_cells_and_adjacent_gaps(self):
        city = json.loads(regions.CITY.read_bytes())
        origin = city["origin"]
        cells = set(map(tuple, city["coverage"]["cells"]))
        xs, zs = zip(*cells)
        for x in range(min(xs)-1, max(xs)+2):
            for z in range(min(zs)-1, max(zs)+2):
                expected = "missoula_lolo" if (x, z) in cells else "automatic"
                for offset in (0, 0.5):
                    lat = origin["lat"] - (z + offset) * 250 / origin["north_per_degree"]
                    lon = origin["lon"] + (x + offset) * 250 / origin["east_per_degree"]
                    self.assertEqual(regions.lookup(lat, lon), expected, (x, z, offset))

    def test_elko_meridian(self):
        # Independent WGS84 meridian arc via composite Simpson quadrature.
        start = math.radians(40.83269)
        f = 1 / 298.257223563
        e2 = f * (2 - f)

        def curvature(lat):
            return 6378137 * (1 - e2) / (1 - e2 * math.sin(lat)**2)**1.5

        for sign in (-1, 1):
            for gap in (-.001, 0, .001):
                distance = sign * (16093.44 + gap)
                end = start
                for _ in range(5):
                    step = (end - start) / 16
                    arc = step / 3 * (curvature(start) + curvature(end) + sum(
                        (4 if i % 2 else 2) * curvature(start + i * step) for i in range(1, 16)))
                    end += (distance - arc) / curvature(end)
                self.assertEqual(regions.lookup(math.degrees(end), -115.7630942),
                                 "automatic" if gap > 0 else "elko")
        self.assertEqual(regions.lookup(40.83269, -115.7630942), "elko")

    def test_slu_edges(self):
        ring, = json.loads(regions.SLU.read_bytes())["geometry"]["coordinates"]
        self.assertEqual(ring[0], ring[-1])
        for (x, y), (u, v) in zip(ring, ring[1:]):
            self.assertEqual(regions.lookup(y, x), "south_lake_union")
            self.assertEqual(regions.lookup((y+v)/2, (x+u)/2), "south_lake_union")
        self.assertEqual(regions.lookup(47.632, -122.327), "automatic")

    def test_world(self):
        for point in [(0, 0), (-90, 180), (90, -180), (-40.83269, 64.2369058)]:
            self.assertEqual(regions.lookup(*point), "automatic")
        for point in [(91, 0), (0, -181), (True, 0), (None, 0), (0, math.nan), (-math.inf, 0)]:
            with self.assertRaises(ValueError):
                regions.lookup(*point)


if __name__ == "__main__":
    unittest.main()
