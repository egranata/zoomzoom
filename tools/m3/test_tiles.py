import copy
import json
import unittest
from tools.m3.tiles import build_curated_tiles, build_tiles, canonical, coverage, resolve, digest
from tools.m3.demo_tiles import demo, sample, PATCH

REGION = {"id":"automatic", "snapshot":"sample", "tile_size":250}
WAY = {"id":"way:a","kind":"road","points":[[-500,20],[750,20]],"attrs":{"lanes":2}}
TREE = {"id":"prop:b","kind":"tree","points":[[1200,-1]]}


def edit(op, feature=WAY, **fields):
    return {"id":feature["id"],"op":op,"expect":digest(feature),"source":"test",**fields}


class TileTest(unittest.TestCase):
    def test_long_way(self):
        result = build_tiles(REGION,[WAY])
        self.assertEqual(set(result),{f"{x},0" for x in range(-2,4)})
        for name,tile in result.items():
            self.assertEqual(tile["owned"],[WAY] if name=="-2,0" else [])
            if name != "-2,0":
                self.assertEqual(tile["dependencies"],["-2,0"])
                self.assertEqual(tile["refs"][0]["digest"],digest(WAY))
            key = tile.pop("key")
            self.assertEqual(key,digest(tile))

    def test_corner_and_width(self):
        f = dict(WAY,points=[[-.01,.01],[.01,-.01]])
        owner,cells=coverage(f,250)
        self.assertEqual(owner,"-1,0")
        self.assertEqual(cells,{"-1,0","0,0","0,-1"})
        self.assertEqual(coverage(dict(f,points=f["points"][::-1]),250),(owner,cells))
        self.assertEqual(coverage(TREE,250),("4,-1",{"4,-1"}))
        _,cells = coverage(dict(WAY,attrs={"width":41}),250)
        self.assertIn("0,-1",cells)
        poly = dict(WAY,kind="building",points=[[-1,-1],[800,-1],[800,800],[-1,800]])
        self.assertIn("1,1",coverage(poly,250)[1])

    def test_far_footprint(self):
        far = 100000000.0
        f = dict(WAY, kind="building",
                 points=[[far+x,far+z] for x,z in [(0,0),(1,0),(1,1),(0,1)]])
        self.assertEqual(coverage(f,250), ("400000,400000",{"400000,400000"}))

    def test_ops(self):
        old=copy.deepcopy(WAY)
        road=dict(WAY,points=[[600,-3],[601,-2]])
        self.assertEqual(resolve([WAY],[dict(edit("replace"),feature=road)]),[road])
        self.assertEqual(resolve([WAY],[edit("suppress")]),[])
        add={"op":"add","id":TREE["id"],"feature":TREE,"source":"test"}
        self.assertEqual(resolve([], [add]),[TREE])
        patch=edit("override",attrs={"name":"A"})
        self.assertEqual(resolve([WAY],[patch])[0]["attrs"],{"name":"A","lanes":2})
        self.assertEqual(WAY,old)
        for bad in ([patch,patch],[patch,edit("suppress")],[dict(patch,expect="old")],
                    [dict(patch,op="new")],[dict(patch,source="")],
                    [dict(edit("replace"),feature=TREE)], [dict(patch,unexpected="x")]):
            with self.assertRaises(ValueError):
                resolve([WAY],bad)
        with self.assertRaises(ValueError):
            resolve([TREE],[add])

    def test_reproducible_local_invalidation(self):
        base = build_tiles(REGION,[WAY,TREE])
        self.assertEqual(canonical(base),canonical(build_tiles(REGION,[TREE,WAY])))
        changed = build_tiles(REGION,[WAY,TREE],[edit("override",attrs={"lanes":3})])
        for cell in base:
            self.assertEqual(base[cell]["key"] == changed[cell]["key"],cell=="4,-1")
        for field,value in [("generator","2"),("assets","2"),("seed",1),("lod",3),("quality","low")]:
            new=build_tiles(REGION,[WAY,TREE],**{field:value})
            self.assertNotEqual(base["4,-1"]["key"],new["4,-1"]["key"])
        self.assertNotEqual(base,build_tiles(dict(REGION,snapshot="new"),[WAY,TREE]))

    def test_validation(self):
        for bad in [[WAY,WAY],[dict(WAY,points=[])],[dict(WAY,points=[[True,0],[0,0]])],
                    [dict(WAY,attrs={"invalid":float("nan")})],[dict(WAY,attrs={"width":-1})],
                    [dict(WAY,id="")],[dict(WAY,points=[[1,2],[1,2]])]]:
            with self.assertRaises(ValueError):
                build_tiles(REGION,bad)

    def test_real_overrides(self):
        tiles=demo()
        owned={f["id"]: f for tile in tiles.values() for f in tile["owned"]}
        self.assertEqual(owned["osm:way:112540284"]["attrs"]["style"],"curated")
        self.assertEqual(owned["osm:way:767445672"]["attrs"]["style"],"generated")
        region,features=sample()
        patches=json.loads(PATCH.read_text())
        self.assertEqual(tiles,build_tiles(region,features[::-1],patches))
        # Removing a curated layer restores the base geometry and style.
        generated = build_curated_tiles(region, features, eligibility="missoula_lolo")
        self.assertEqual(generated, build_tiles(region, features))
        self.assertEqual(owned["osm:way:112540284"]["points"],features[0]["points"])
        with self.assertRaisesRegex(ValueError,"outside curation"):
            build_curated_tiles(region, features, patches, eligibility="elko")
        features[0]["attrs"]["height"]+=1
        with self.assertRaisesRegex(ValueError,"stale"):
            build_tiles(region,features,patches)
