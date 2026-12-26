"""Synthetic features, reciprocal ownership, patch invalidation and precision."""
from copy import deepcopy
import math
from pathlib import Path
from random import Random
import sys
import unittest
ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT))
from tools.m3.tiles import build_curated_tiles, build_tiles, canonical, coverage, digest, resolve

META=dict(id="missoula_lolo",snapshot="feb-review",tile_size=250)
LINE=dict(id="main",kind="road",points=[[-500,-250],[500,250]],attrs={"width":8.5})
HOUSE=dict(id="home",kind="building",points=[[1100,10],[1900,10],[1900,860],[1100,860]])
TREE=dict(id="tree",kind="tree",points=[[250,0]])
BASE=[LINE,HOUSE,TREE]
EDITS=[
    dict(id="home",op="override",attrs={"height":12},expect=digest(HOUSE),source="site"),
    dict(id="main",op="replace",feature={**LINE,"points":[[-700,20],[-600,50]]},expect=digest(LINE),source="field"),
    dict(id="tree",op="suppress",expect=digest(TREE),source="survey"),
    dict(id="light",op="add",feature={"id":"light","kind":"signal","points":[[700,7]]},source="field")
]

def verify_links(tiles):
    for cell,tile in tiles.items():
        assert tile["id"]==cell
        assert tile["key"]==digest({k:v for k,v in tile.items() if k!="key"})
        assert tile["dependencies"]==sorted({r["owner"] for r in tile["refs"]})
        for ref in tile["refs"]:
            assert ref["owner"]!=cell
            feature,=[f for f in tiles[ref["owner"]]["owned"] if f["id"]==ref["id"]]
            assert ref["digest"]==digest(feature)

class Review(unittest.TestCase):
    def test_reordered_inputs(self):
        original=deepcopy((BASE,EDITS))
        tiles=build_tiles(META,BASE,EDITS)
        verify_links(tiles)
        resolved=resolve(BASE,EDITS)
        self.assertEqual([f["id"] for f in resolved],["home","light","main"])
        self.assertEqual(resolved[0]["attrs"]["height"],12)
        self.assertNotIn("1,0",tiles)
        self.assertNotIn("0,0",tiles)
        rng=Random(1031)
        for _ in range(18):
            shuffled=build_tiles(META,rng.sample(BASE,3),rng.sample(EDITS,4))
            self.assertEqual(canonical(tiles),canonical(shuffled))
        resolved[0]["points"].clear()
        self.assertEqual((BASE,EDITS),original)

    def test_stale_conflicts_and_malformed(self):
        bad=[EDITS[0],EDITS[0]]
        with self.assertRaises(ValueError): resolve(BASE,bad)
        for patch in [dict(EDITS[0],expect=digest(TREE)),dict(EDITS[2],source=" "),
                      dict(EDITS[1],feature=TREE),dict(EDITS[3],id="main",feature=LINE)]:
            with self.assertRaises(ValueError): resolve(BASE,[patch])
        for invalid in [dict(LINE,points=[[5,0],[5,0]]),dict(LINE,attrs={"width":math.nan}),
                        dict(TREE,points=[[3,math.inf]]),dict(TREE,points=[[False,1]])]:
            with self.assertRaises(ValueError): build_tiles(META,[invalid])
        with self.assertRaises(ValueError): resolve(BASE+[TREE])

    def test_key_coverage(self):
        initial=build_tiles(META,BASE)
        verify_links(initial)
        for option in (dict(lod=2),dict(quality="low"),dict(seed=9123),dict(assets="2"),dict(generator="3")):
            alternate=build_tiles(META,BASE,**option)
            self.assertTrue(all(v["key"]!=alternate[k]["key"] for k,v in initial.items()))
        for field in ["snapshot","id"]:
            alt=build_tiles(dict(META,**{field:"other"}),BASE)
            self.assertTrue(all(v["key"]!=alt[k]["key"] for k,v in initial.items()))
        alt=build_tiles(META,BASE,[EDITS[0]])
        _,area=coverage(HOUSE,250)
        self.assertIn("5,1",area)
        self.assertEqual({k for k,v in initial.items() if v["key"]!=alt[k]["key"]},area)

    def test_corners_and_mutual_references(self):
        owner,cells=coverage(dict(LINE,attrs={},points=[[-20,20],[20,-20]]),250)
        self.assertEqual(owner,"-1,0")
        self.assertTrue({"0,0","-1,0","0,-1"}<=cells)
        for step in [-.00001,0,.00001]:
            owner,_=coverage(dict(TREE,points=[[-250+step,250-step]]),250)
            self.assertEqual(owner,{-1e-5:"-2,1",0:"-1,1",1e-5:"-1,0"}[step])
        pair=[dict(LINE,id="up",points=[[1,1],[4,300]]),dict(LINE,id="down",points=[[2,310],[6,5]])]
        verify_links(build_tiles(META,pair))

    def test_no_skipped_footprints(self):
        rng=Random(617)
        for _ in range(50):
            a,b=[complex(rng.uniform(-5000,5000),rng.uniform(-5000,5000)) for _ in range(2)]
            road=dict(LINE,points=[[a.real,a.imag],[b.real,b.imag]])
            owner,cells=coverage(road,250)
            self.assertEqual((owner,cells),coverage(dict(road,points=road["points"][::-1]),250))
            for i in range(351):
                for side in [-4.25,0,4.25]:
                    p=a+(b-a)*i/350+side*1j*(b-a)/abs(b-a)
                    self.assertIn(f"{math.floor(p.real/250)},{math.floor(p.imag/250)}",cells)

    def test_mixed_curated_boundary(self):
        from m3_policy import destination
        lat,lon=destination(40.83269,-115.7630942,90,16093.44)
        origin=dict(lat=lat,lon=lon-125/84500,east_per_degree=84500,north_per_degree=111000)
        chart=dict(META,id="elko",origin=origin)
        inside=dict(TREE,id="west",points=[[120,0]])
        outside=dict(TREE,id="east",points=[[130,0]])
        base=[inside,outside]
        def build(edits):
            return build_curated_tiles(chart,base,edits,eligibility="elko")
        patch=dict(id="west",op="override",source="field",expect=digest(inside),attrs={"style":"street"})
        enhanced=build([patch])
        self.assertEqual(set(enhanced),{"0,0"})
        self.assertEqual(enhanced["0,0"]["owned"][0],outside)
        self.assertEqual(enhanced["0,0"]["owned"][1]["attrs"],patch["attrs"])
        self.assertEqual(build([]),build_tiles(chart,base))
        for edit in [
            dict(patch,id="east",expect=digest(outside)),
            dict(op="add",id="new",feature=dict(outside,id="new"),source="field"),
            dict(op="suppress",id="east",expect=digest(outside),source="field"),
            dict(op="replace",id="west",expect=digest(inside),source="field",feature=dict(outside,id="west")),
            dict(op="replace",id="east",expect=digest(outside),source="field",feature=dict(inside,id="east")),
        ]:
            with self.assertRaises(ValueError): build([edit])

    def test_translated_small_footprint(self):
        for origin in (0.,100000000.,-100000000.):
            square=[[origin+x,origin+z] for x,z in [(0,0),(1,0),(1,1),(0,1)]]
            self.assertEqual(len(coverage(dict(HOUSE,points=square),250)[1]),1)

if __name__=="__main__":
    unittest.main(verbosity=2)
