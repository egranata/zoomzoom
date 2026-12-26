"""Run after the M0 source acquisition with python3 tools/pack/test_pack.py."""
from pathlib import Path
import json
import unittest
import xml.etree.ElementTree as ET

from pack import Projection, ROOT, compile_pack, road_data


class PackTest(unittest.TestCase):
    def test_projection(self):
        frame = Projection(-114.0394796,46.8365919)
        for x in (-700,-1,0,35,700):
            for z in (-700,-1,0,35,700):
                self.assertEqual(frame.local(*frame.geographic(x,z)), [x,z])
        self.assertGreater(frame.local(-114.039,46.836)[0],0)
        self.assertGreater(frame.local(-114.039,46.836)[1],0)

    def test_changed_osm_rejected(self):
        patches = json.loads(Path(__file__).with_name('patches.json').read_text())
        changed = ET.fromstring('<way id="1379416931" version="3"/>')
        with self.assertRaisesRegex(ValueError,'Stale patch'):
            road_data(changed,[],{},patches)

    def test_snapshot(self):
        patches = json.loads(Path(__file__).with_name('patches.json').read_text())
        pack = compile_pack(ROOT/'.deps/geo/missoula.osm', patches)
        content = json.dumps(pack, sort_keys=True, separators=(',', ':'), allow_nan=False)+'\n'
        self.assertEqual(content.encode(), (ROOT/'game/missoula.json').read_bytes())
        for group in ('roads','buildings','parking','signals','trees','junctions','connectors'):
            owners = [i for tile in pack['tiles'] for i in tile[group]]
            self.assertEqual(sorted(owners), list(range(len(pack[group]))))
        for tile in pack['tiles']:
            for group,neighbors in tile['overlap'].items():
                self.assertTrue(set(neighbors).isdisjoint(tile[group]))
                self.assertTrue(set(neighbors)<=set(range(len(pack[group]))))
        roads = {r['id']:r for r in pack['roads']}
        for c in pack['connectors']:
            for direction in ('from','to'):
                self.assertIn(c['junction'], roads[c[direction]]['nodes'])
                self.assertIn(c[direction+'_lane'],
                              range(roads[c[direction]][c[direction+'_direction']]))
        upstream = [c for c in pack['connectors'] if c['from']=='1379416930']
        self.assertEqual([(c['from_lane'], c['turn']) for c in upstream if c['to']=='361929225'],
                         [(3,'right')])
        self.assertEqual([(c['from_lane'],c['to_lane']) for c in upstream if c['to']=='1379416931'],
                         [(0,0),(1,1),(2,2),(3,3)])


if __name__=='__main__':
    unittest.main()
