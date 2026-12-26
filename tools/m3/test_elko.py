"""Offline checks for the Elko road source. Run after tools/m3/elko.py."""
from collections import defaultdict
import json
import math
from pathlib import Path
import unittest

ROOT=Path(__file__).resolve().parents[2]
SOURCE=ROOT/'.deps/geo/elko/elko.json'


class ElkoTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.data=json.loads(SOURCE.read_bytes())
        cls.roads={r['id']:r for r in cls.data['roads']}
        cls.cells=set(map(tuple,cls.data['coverage']['cells']))

    def test_disk(self):
        center=json.loads((ROOT/'docs/geo/coverage.json').read_bytes())['elko']['center']
        origin=self.data['origin']
        self.assertEqual((origin['lat'],origin['lon'],origin['id']),
                         (center['lat'],center['lon'],center['osm_node']))
        self.assertNotIn(origin['id'],{j['id'] for j in self.data['junctions']})
        self.assertEqual(self.data['coverage']['radius_m'],16093.44)
        # The tangent-plane projection has a slightly longer east-west scale
        # than geodesic distance at the north edge. Include the entire circle.
        for x in range(-65,65):
            for z in range(-65,65):
                if math.hypot(min(abs(x),abs(x+1)),min(abs(z),abs(z+1)))*250<=16093.44:
                    self.assertIn((x,z),self.cells)

    def test_mainline(self):
        for key,start,end in [('route','139666691','1369161451'),('west','1369161479','1897425702')]:
            nodes=self.data[key+'_nodes']
            edges=self.data[key+'_edges']
            points=self.data[key]
            self.assertEqual((nodes[0],nodes[-1]),(start,end))
            self.assertEqual(len(edges)+1,len(points))
            self.assertEqual(len(points),len(nodes))
            self.assertGreater(sum(math.dist(a,b) for a,b in zip(points,points[1:])),51000)
            for i,rid in enumerate(edges):
                r=self.roads[rid]
                self.assertEqual((r['tags']['ref'],r['tags']['highway']),('I 80','motorway'))
                self.assertEqual((r['forward'],r['backward']),(2,0))
                j=r['nodes'].index(nodes[i])
                self.assertEqual(r['nodes'][j:j+2],nodes[i:i+2])
                self.assertEqual(r['points'][j:j+2],points[i:i+2])
                a,b=points[i:i+2]
                steps=math.ceil(math.dist(a,b)/12)
                for t in range(steps+1):
                    self.assertIn(tuple(math.floor((x+(y-x)*t/steps)/250) for x,y in zip(a,b)),self.cells)

    def test_exits(self):
        # Follow each offramp back to its own carriageway, including the two
        # check station drives which are tagged service between ramp sections.
        links=defaultdict(list)
        for r in self.roads.values():
            if r['tags']['highway'] in ('motorway_link','service') and r['forward']:
                links[r['nodes'][0]].append(r)
        for key in ['route_nodes','west_nodes']:
            main=set(self.data[key])
            exits=[r for n in main for r in links[n] if r['tags']['highway']=='motorway_link']
            self.assertEqual(len(exits),8)
            self.assertEqual({r['tags'].get('junction:ref') for r in exits},
                             {'292','298','301','303','310','314','317',None})
            for r in exits:
                self.assertTrue(r['tags']['destination'])
                stack=[r['nodes'][-1]]
                seen=set()
                while stack:
                    n=stack.pop()
                    if n in seen: continue
                    seen.add(n)
                    stack.extend(arm['nodes'][-1] for arm in links[n])
                self.assertTrue(seen&main,r['id'])

    def test_ownership(self):
        self.assertEqual(len(self.roads),len(self.data['roads']))
        for group in ['roads','junctions','buildings','parking','trees','signals','connectors']:
            self.assertEqual(sorted(i for t in self.data['tiles'] for i in t[group]),
                             list(range(len(self.data[group]))))
        self.assertTrue(any(r['name']=='Humboldt River' for r in self.data['rivers']))
        self.assertTrue(any(r['kind']=='water' for r in self.data['landcover']))
        self.assertEqual(len(self.data['spawns']),4)
        for spawn in self.data['spawns']:
            self.assertIn(spawn['road'],self.roads)
            self.assertAlmostEqual(math.hypot(*spawn['direction']),1)
            self.assertIn(tuple(math.floor(x/250) for x in spawn['point']),self.cells)


if __name__=='__main__':
    unittest.main()
