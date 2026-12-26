"""Check the Montana automatic source packs offline without Osmium."""
from collections import defaultdict
import json
import math
from pathlib import Path
import unittest

GAME = Path(__file__).resolve().parents[2]/'game'
ROUTES = {
    'bitterroot': ('44558263','45789359','44558263', 55_104),
    'mission': ('1384825800','7475039290','1033907638', 100_005),
}


def load(file):
    return json.loads((GAME/file).read_bytes())


class Corridors(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.city = load('city.json')
        cls.packs = {name:load(f'm3/{name}.json') for name in ROUTES}

    def test_tiles(self):
        occupied = set(map(tuple,self.city['coverage']['cells']))
        for pack in self.packs.values():
            self.assertEqual(pack['origin'], self.city['origin'])
            cells = set(map(tuple,pack['coverage']['cells']))
            self.assertTrue(cells.isdisjoint(occupied))
            occupied.update(cells)
            for key in ('roads','junctions','buildings','trees','parking','connectors','signals'):
                ids = [i for t in pack['tiles'] for i in t[key]]
                self.assertEqual(sorted(ids), list(range(len(pack[key]))))
            for key in ('roads','junctions','buildings','parking'):
                ids = {r['id'] for r in pack[key]}
                self.assertEqual(len(ids),len(pack[key]))
                self.assertTrue(ids.isdisjoint(r['id'] for r in self.city[key]))
            for a,b in zip(pack['route'],pack['route'][1:]):
                steps = math.ceil(math.dist(a,b)/10)
                for i in range(steps+1):
                    self.assertIn(tuple(math.floor((x+(y-x)*i/steps)/250) for x,y in zip(a,b)),occupied)

    def test_routes(self):
        city_nodes = {node:p for r in self.city['roads'] for node,p in zip(r['nodes'], r['points'])}
        for name,pack in self.packs.items():
            start,end,back,length = ROUTES[name]
            self.assertEqual(pack['route_nodes'][0], start)
            self.assertEqual(pack['route_nodes'][-1], end)
            self.assertEqual(pack['route'][0],city_nodes[start])
            self.assertEqual(len(pack['route']),len(pack['route_nodes']))
            self.assertEqual(len(pack['route'])-1,len(pack['route_edges']))
            self.assertAlmostEqual(sum(math.dist(a,b) for a,b in zip(pack['route'],pack['route'][1:])),
                                   length,delta=1)
            graph = defaultdict(set)
            edges = set()
            for road in pack['roads']:
                if 'US 93' not in road['tags'].get('ref','') and 'link' not in road['tags']['highway']:
                    continue
                for a,b in zip(road['nodes'],road['nodes'][1:]):
                    for u,v,lanes in [(a,b,road['forward']),(b,a,road['backward'])]:
                        if lanes:
                            graph[u].add(v)
                            edges.add((u,v,road['id']))
            for edge in zip(pack['route_nodes'],pack['route_nodes'][1:],pack['route_edges']):
                self.assertIn(edge,edges)
            stack,seen = [end],set()
            while stack:
                u = stack.pop()
                if u not in seen:
                    seen.add(u)
                    stack.extend(graph[u])
            self.assertIn(back,seen)
            self.assertIn(back,city_nodes)
            self.assertEqual(len(pack['spawns']),2)
            for spawn in pack['spawns']:
                self.assertAlmostEqual(math.hypot(*spawn['direction']),1)
                self.assertIn(spawn['road'],pack['route_roads'])


if __name__=='__main__':
    unittest.main()
