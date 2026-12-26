"""Coverage observations independent of the implementation's lookup operations."""
import json
import math
from pathlib import Path
import sys
import unittest
ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT))
from tools.m3.regions import lookup

def destination(lat,lon,azimuth,distance):
    """Integrate meridional and prime-vertical curvature for short WGS84 paths."""
    e2=1-(1-1/298.257223563)**2
    def tangent(state):
        phi,_,alpha=state
        den=1-e2*math.sin(phi)**2
        n=6378137/math.sqrt(den)
        m=n*(1-e2)/den
        return (math.cos(alpha)/m,math.sin(alpha)/(n*math.cos(phi)),math.sin(alpha)*math.tan(phi)/n)
    here=tuple(map(math.radians,(lat,lon,azimuth)))
    step=distance/32
    def advance(slope,factor=.5):
        return tuple(a+b*step*factor for a,b in zip(here,slope))
    for _ in range(32):
        k1=tangent(here)
        k2=tangent(advance(k1))
        k3=tangent(advance(k2))
        k4=tangent(advance(k3,1.))
        here=advance(((a+2*b+2*c+d)/6 for a,b,c,d in zip(k1,k2,k3,k4)),1.)
    return tuple(map(math.degrees,here[:2]))

def winding(x,y,ring):
    vectors=[complex(a-x,b-y) for a,b in ring]
    products=[a.conjugate()*b for a,b in zip(vectors,vectors[1:])]
    return abs(sum(math.atan2(z.imag,z.real) for z in products))>math.pi

class Review(unittest.TestCase):
    def test_city_exact_cell_membership(self):
        data=json.loads((ROOT/"game/city.json").read_text())
        o=data["origin"]
        size=data["tile_size"]
        def query(x,z):
            return lookup(o["lat"]-z/o["north_per_degree"],o["lon"]+x/o["east_per_degree"])
        cells={tuple(c) for c in data["coverage"]["cells"]}
        x0,z0,x1,z1=data["coverage"]["bounds"]
        total=0
        for x in range(x0//size-1,x1//size+1):
            for z in range(z0//size-1,z1//size+1):
                expected="missoula_lolo" if (x,z) in cells else "automatic"
                self.assertEqual(query((x+.5)*size,(z+.5)*size),expected,(x,z))
                total+=1
        print("Checked",total,"cell centers including",len(cells),"curated")
        count=0
        for x,z in cells:
            if (x-1,z) not in cells:
                self.assertEqual(query(x*size-.05,(z+.5)*size),"automatic")
                self.assertEqual(query(x*size+.05,(z+.5)*size),"missoula_lolo")
                count+=1
            if (x,z-1) not in cells:
                self.assertEqual(query((x+.5)*size,z*size-.05),"automatic")
                self.assertEqual(query((x+.5)*size,z*size+.05),"missoula_lolo")
                count+=1
        print("Boundary pairs",count)

    def test_elko(self):
        center=json.loads((ROOT/"docs/geo/coverage.json").read_text())["elko"]["center"]
        self.assertEqual(center["osm_node"],"150960267")
        for bearing in range(0,360,5):
            for sign,expected in [(-1,"elko"),(0,"elko"),(1,"automatic")]:
                p=destination(center["lat"],center["lon"],bearing,16093.44+sign*.05)
                self.assertEqual(lookup(*p),expected,(bearing,p))

    def test_seattle(self):
        path=ROOT/"docs/geo/slu-feature.json"
        obj=json.loads(path.read_text())
        self.assertEqual(obj["properties"]["NSDRGA_NAM"],"South Lake Union")
        ring,=obj["geometry"]["coordinates"]
        for (x,y),(u,v) in zip(ring,ring[1:]):
            self.assertEqual(lookup(y,x),"south_lake_union")
            self.assertEqual(lookup((y+v)*.5,(x+u)*.5),"south_lake_union")
        count=0
        for x in range(60):
            for y in range(50):
                lon=-122.36+x*.0008
                lat=47.61+y*.00065
                expected="south_lake_union" if winding(lon,lat,ring) else "automatic"
                self.assertEqual(lookup(lat,lon),expected,(lat,lon))
                count+=expected!="automatic"
        self.assertTrue(count>30)
        print("Seattle samples",count,"inside and",3000-count,"outside")

    def test_far_and_invalid_inputs(self):
        for lat,lon in [(47.69,-114.16),(46.246,-114.15),(47.6062,-122.3321),
                        (47.65,-122.35),(40.82,-115.40),(41.14,-104.82),
                        (0.,0.),(-90,-180),(90,180)]:
            self.assertEqual(lookup(lat,lon),"automatic")
        for point in [(91,0),(0,-181),(math.nan,0),(0,math.inf)]:
            with self.assertRaises(ValueError): lookup(*point)

if __name__=="__main__":
    unittest.main(verbosity=2)
