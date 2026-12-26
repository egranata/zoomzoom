"""Offline city pack checks. No GIS installation required after generation."""
import collections
import json
import math
import unittest

from corridor import ROOT, cell


class CityTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.data=json.loads((ROOT/'game/city.json').read_text())
        cls.roads={r['id']:r for r in cls.data['roads']}
        cls.places=json.loads((ROOT/'game/city_places.json').read_text())
        cls.cells=set(map(tuple,cls.data['coverage']['cells']))

    def test_retains_corridor(self):
        base=json.loads((ROOT/'game/corridor.json').read_text())
        self.assertEqual(base['origin'],self.data['origin'])
        for group in ['buildings','parking','signals','trees','spawns','connectors']:
            self.assertEqual(self.data[group][:len(base[group])],base[group])
        self.assertTrue(set(map(tuple,base['coverage']['cells'])) <= self.cells)
        for r in base['roads']:
            expanded=self.roads[r['id']]
            start=expanded['nodes'].index(r['nodes'][0])
            self.assertEqual(expanded['points'][start:start+len(r['points'])],r['points'])
        for k,v in json.loads((ROOT/'game/places.json').read_text()).items():
            self.assertEqual(self.places[k],v)

    def test_unique_ownership(self):
        for group in ['roads','buildings','parking','trees','signals','connectors','junctions']:
            indices=[i for tile in self.data['tiles'] for i in tile[group]]
            self.assertEqual(sorted(indices),list(range(len(self.data[group]))))
        self.assertTrue(set(self.places)<={b['id'] for b in self.data['buildings']})

    def test_road_topology(self):
        refs=collections.defaultdict(set)
        for r in self.roads.values():
            self.assertGreaterEqual(len(r['points']),2)
            self.assertEqual(len(r['points']),len(r['nodes']))
            self.assertGreater(r['width'],0)
            for n in r['nodes']:
                refs[n].add(r['id'])
        for j in self.data['junctions']:
            self.assertEqual(set(j['roads']),refs[j['id']])
        for c in self.data['connectors']:
            for direction in ('from','to'):
                self.assertIn(c[direction],refs[c['junction']])
                self.assertIn(c[direction+'_lane'],range(self.roads[c[direction]][c[direction+'_direction']]))

    def test_bridge_and_spawns(self):
        bridge=self.roads['164017663']
        self.assertTrue(bridge['buffer'])
        self.assertEqual(bridge['tags']['bridge:name'],'Beartracks Bridge')
        def side(a,b,p):
            return (b[0]-a[0])*(p[1]-a[1])-(b[1]-a[1])*(p[0]-a[0])
        self.assertTrue(any(
            side(a,b,p)*side(a,b,q)<0 and side(p,q,a)*side(p,q,b)<0
            for river in self.data['rivers']
            for p,q in zip(river['points'],river['points'][1:])
            for a,b in zip(bridge['points'],bridge['points'][1:])))
        self.assertTrue(any(r['tags']['highway']=='motorway' for r in self.roads.values()))
        self.assertEqual(len(self.data['spawns']),5)
        for spot in self.data['spawns'][-3:]:
            self.assertIn(cell(spot['point']),self.cells)
            self.assertAlmostEqual(math.hypot(*spot['direction']),1)
            self.assertGreater(min(math.dist(spot['point'],t) for t in self.data['trees']),5)
        self.assertLess(self.data['spawns'][3]['direction'][1],-.8)


if __name__=='__main__':
    unittest.main()
