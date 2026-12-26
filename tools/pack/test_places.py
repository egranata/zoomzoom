import json
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

from places import ROOT, contains, describe, make_places, tenants
from pack import Projection


class PlaceTests(unittest.TestCase):
    def test_concave(self):
        ring = [[0,0],[20,0],[20,10],[10,10],[10,20],[0,20]]
        self.assertTrue(contains([3,14],ring))
        self.assertFalse(contains([14,14],ring))
        self.assertTrue(contains([10,16],ring))

    def test_overlapping_footprints_omitted(self):
        with TemporaryDirectory() as folder:
            source = Path(folder)/'sample.xml'
            source.write_text('<osm><node lat="0" lon="0" id="101">'
                              '<tag k="name" v="Test Cafe"/><tag k="amenity" v="cafe"/></node></osm>')
            box = [[-1,-1],[1,-1],[1,1],[-1,1]]
            objects = [{'points':box,'id':n} for n in ('12','18')]
            self.assertFalse(tenants(objects,[source],Projection(0,0)))

    def test_render_hints(self):
        record = {'id':'1','tags':{'name':'Studio','building':'commercial',
                  'height':'14','roof:colour':'red','building:colour':'white'},'height':14}
        result = describe(record,{'129':{'name':'Cafe','amenity':'cafe'}})
        self.assertEqual(result['name'],'Studio')
        self.assertEqual(result['tenants'],['Cafe'])
        self.assertEqual(result['height'],14)
        self.assertEqual(result['building:colour'],'white')
        self.assertEqual(result['roof:colour'],'red')

    def test_corridor(self):
        sources = [ROOT/'.deps/geo/missoula.osm', ROOT/'.deps/geo/corridor.osm']
        entries = make_places(ROOT/'game/corridor.json',sources)
        self.assertEqual(entries,json.loads((ROOT/'game/places.json').read_text()))
        for key,name,kind in [('750627752',"KT's Hayloft Saloon",'restaurant'),
                              ('750627756','Holt Heritage Museum','civic'),
                              ('1226018243','Magic Diamond Casino','casino'),
                              ('1226018240','Exxon','fuel'),
                              ('1226018241','Pilot','fuel'),
                              ('750627705','Harvest Foods','retail')]:
            self.assertEqual((entries[key]['name'],entries[key]['type']),(name,kind))
        self.assertIn('Lolo Hardware', entries['750627705']['tenants'])
        self.assertEqual(entries['1226018240']['confidence'],'inside')
        self.assertEqual(entries['750627756']['confidence'],'footprint')

    def test_brooks(self):
        source = ROOT/'.deps/geo/missoula.osm'
        entries = make_places(ROOT/'game/missoula.json',[source])
        combined = json.loads((ROOT/'game/places.json').read_text())
        self.assertEqual(entries,{key:combined[key] for key in entries})
        for key,name,kind in [('810645183',"Montana Lil's Casino",'casino'),
                              ('538398079','City Brew','restaurant'),
                              ('810645179','The FairBridge Inn & Suites','hotel'),
                              ('467098250',"Yoke's Fresh Market",'retail')]:
            self.assertEqual((entries[key]['name'],entries[key]['type']),(name,kind))
        self.assertEqual(entries['467098250']['source'],'node/4630434746')
        self.assertEqual(entries['538398076']['tenants'],['Petco','Boot Barn'])


if __name__=='__main__':
    unittest.main()
