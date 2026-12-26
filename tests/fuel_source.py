"""Mapped station, aisle, stream and cached vector regressions."""
import gzip
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT))
from game.live import source


class SourceTests(unittest.TestCase):
    def test_geometry(self):
        outer = [(0,0),(1,0),(1,1),(0,1)]
        hole = [(.6,.6),(.6,.7),(.7,.7),(.7,.6)]
        water = dict()
        lane = [(-.1,.501),(1.1,.501)]
        canopy = [(.49,.495),(.51,.495),(.51,.505),(.49,.505)]
        lane_attrs = dict(service='parking_aisle',**{'class':'service'})
        rows = [
            ('water',1,water,outer),
            ('water',1,water,hole),
            ('waterway',11,{'class':'stream'},lane),
            ('waterway',12,{'class':'stream','brunnel':'tunnel'},lane),
            ('transportation',2,lane_attrs,lane),
            ('transportation',3,{**lane_attrs,'access':'no'},[(.1,.1),(.9,.1)]),
            ('transportation',4,{**lane_attrs,'access':'private'},[(.1,.8),(.9,.8)]),
            ('building',5,{'render_height':5},canopy),
            ('building',6,{'render_height':14},canopy),
        ]
        for p in [(.5,.5),(.5,.1),(.5,.8),(.5,1)]:
            rows.append(('poi',7,{'class':'fuel'},[p]))
        rows.append(('poi',8,{'class':'fuel','subclass':'charging_station'},[(.6,.501)]))
        with patch.object(source,'vectors',return_value=rows):
            data = source.generate(b'',None,1000.)
        self.assertEqual(data['aisles'],[[(0.,.501),(1.,.501)]])
        self.assertEqual(data['streams'],[[(0.,.501),(1.,.501),2.5]])
        self.assertEqual(data['fuel'],[dict(point=(.5,.5),roof=canopy,lane=data['aisles'][0])])
        self.assertEqual(data['buildings'][0][6],'canopy')
        self.assertEqual(len(data['buildings'][1]),6)
        self.assertEqual(data['cover'],[['water',outer,[],[hole]]])
        self.assertEqual(len(data['roads']),3)

    def test_offline_cli(self):
        # Empty geometry plus existing cached roads exercises the legacy
        # enrichment entry point without any network permission or fixtures.
        scene = dict(x=1,y=2,version='old',year=2025,cover=[],buildings=[],
                     roads=[[[.1,.2],[.2,.2],8,'primary','Main',{'lines':[2]},0]])
        with tempfile.TemporaryDirectory() as folder:
            home = Path(folder)
            (home/'legacy.json').write_text(json.dumps(scene))
            (home/'vectors').write_bytes(gzip.compress(b''))
            command = [sys.executable,'-I',source.__file__,folder,'1','2','1','old','0',str(384*1048576)]
            subprocess.run(command,check=True)
            result = json.loads((home/'scene').read_text())
            self.assertEqual(result['land_version'],1)
            self.assertEqual(result['roads'],scene['roads'])
            self.assertEqual(result['year'],scene['year'])
            self.assertEqual(json.loads((home/'status').read_text()),dict(used=0,attempts=0))
            command[4]='3'
            subprocess.run(command,check=True)
            self.assertIn('error',json.loads((home/'status').read_text()))

    def test_non_canopy(self):
        p = (.5,.5)
        footprint = [(.49,.495),(.51,.495),(.51,.505),(.49,.505)]
        self.assertFalse(source.canopy_at(p,[footprint,14],1000))
        self.assertFalse(source.canopy_at((.506,.5),[footprint,5],1000))
        self.assertFalse(source.canopy_at(p,[footprint[:3],5],1000))
        self.assertFalse(source.canopy_at(p,[footprint,5],10000))


if __name__=='__main__':
    unittest.main()
