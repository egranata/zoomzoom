"""Validate the shipped offline corridor without downloading maps."""
import json
import math
import unittest
from corridor import ROOT, TILE, cell
from pack import distance2


class CorridorTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.pack = json.loads((ROOT/'game/corridor.json').read_text())
        cls.roads = {r['id']: r for r in cls.pack['roads']}

    def test_reference_kept(self):
        base = json.loads((ROOT/'game/missoula.json').read_text())
        self.assertEqual(base['origin'], self.pack['origin'])
        self.assertEqual(len(self.roads), len(self.pack['roads']))
        for way in base['roads']:
            ext = self.roads[way['id']]
            self.assertEqual(way['tags'],ext['tags'])
            first = ext['nodes'].index(way['nodes'][0])
            self.assertEqual(ext['points'][first:first+len(way['points'])],way['points'])
        for group in ('buildings','trees','parking','signals','connectors','junctions'):
            self.assertEqual(self.pack[group][:len(base[group])],base[group])

    def test_directed_route(self):
        edges = set()
        for key in self.pack['route_roads']:
            road = self.roads[key]
            for a,b in zip(road['points'],road['points'][1:]):
                for x,y,allowed in ((a,b,road['forward']),(b,a,road['backward'])):
                    if allowed:
                        edges.add((tuple(x),tuple(y)))
        pts = self.pack['route']
        cells = set(map(tuple,self.pack['coverage']['cells']))
        self.assertEqual(pts[0],[0,0])
        self.assertGreater(pts[-1][1],12000)
        self.assertLess(min(math.dist(p,self.pack['coverage']['lolo']) for p in pts),15)
        self.assertGreater(sum(math.dist(a,b) for a,b in zip(pts,pts[1:])),15000)
        for a,b in zip(pts,pts[1:]):
            self.assertIn((tuple(a),tuple(b)),edges)
            length = math.dist(a,b)
            self.assertGreater(length,0)
            for i in range(math.ceil(length/5)):
                p = [x+(y-x)*i*5/length for x,y in zip(a,b)]
                self.assertIn(cell(p),cells)
        self.assertEqual(TILE,self.pack['tile_size'])

    def test_spawn_lanes(self):
        for spawn in self.pack['spawns']:
            p = spawn['point']
            road = self.roads[spawn['road']]
            segments = list(zip(road['points'],road['points'][1:]))
            a,b = min(segments,key=lambda seg:distance2(p,*seg))
            direction = [(x-y)/math.dist(a,b) for x,y in zip(a,b)]
            self.assertLess(math.dist(spawn['direction'],direction),.001)
            offset = direction[0]*(p[1]-a[1])-direction[1]*(p[0]-a[0])
            self.assertAlmostEqual(offset,road['width']/2-1.75,places=2)
            self.assertGreater(min(math.dist(p,t) for t in self.pack['trees']),5)

    def test_tiles(self):
        for key in ('roads','buildings','parking','trees','connectors','signals','junctions'):
            ids = sorted(i for tile in self.pack['tiles'] for i in tile[key])
            self.assertEqual(ids,list(range(len(self.pack[key]))))


if __name__=='__main__':
    unittest.main()
