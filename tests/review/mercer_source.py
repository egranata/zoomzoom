"""Audit physical ownership and compare ramp geometry with source OSM."""
from hashlib import sha256
import gzip
import json
import math
from pathlib import Path
import re
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[2]
PACK = ROOT/'game/m3/seattle'
manifest = json.loads((PACK/'catalog.json').read_bytes())
origin = manifest['origin']
roads = {}
trees, structures = [], {}
for x in (-1, 0, 1):
    for z in (-1, 0):
        chunk = f'{x}_{z}'
        blob = (PACK/(chunk+'.bin')).read_bytes()
        assert sha256(blob).hexdigest() == manifest['bands'][chunk]['sha']
        data = json.loads(gzip.decompress(blob))
        for r in data['roads']:
            assert roads.setdefault(r['id'], r) == r
        for tile in data['tiles']:
            for b in tile['buildings']:
                assert b['id'] not in structures
                structures[b['id']] = b['points']
            for p in tile['trees']:
                assert (p[0]//250,p[1]//250)==(tile['x'],tile['z'])
                if 150 < p[0] < 670 and -550 < p[1] < 130:
                    trees.append(p)

ways = set(re.findall(r'\b\d{7,}\b', (Path(__file__).with_name('mercer.gd')).read_text().split('var failures')[0]))
ways.update(('1456184508','1456184509'))
seen = set()
source = ROOT/'.deps/geo/merc.osm'
nodes = {}
for _,o in ET.iterparse(source):
    key=o.get('id')
    if o.tag=='node':
        x=(float(o.get('lon'))-origin['lon'])*origin['east_per_degree']
        z=(origin['lat']-float(o.get('lat')))*origin['north_per_degree']
        nodes[key]=x,z
    if o.tag!='way' or key not in ways:
        continue
    seen.add(key)
    tags={tag.get('k'):tag.get('v') for tag in o.findall('tag')}
    if key in ('1456184508','1456184509'):
        assert tags.get('access')=='no'
        assert key not in roads
        continue
    road=roads[key]
    ids=[ref.get('ref') for ref in o.findall('nd')]
    assert road['nodes']==ids, key
    assert all(math.dist(nodes[n],p)<.001 for n,p in zip(ids,road['points']))
    if tags.get('lanes'):
        assert int(tags['lanes'])==road['lanes']
    if tags.get('tunnel')=='yes':
        assert road['bore'] and road['forward']==1 and road['backward']==0
assert ways==seen, ways-seen
print(len(seen),'raw ways matched',len(structures),'unique building owners',len(trees),'trees')

def distance(p,a,b):
    u,v=b[0]-a[0],b[1]-a[1]
    t=((p[0]-a[0])*u+(p[1]-a[1])*v)/(u*u+v*v or 1)
    t=min(1,max(t,0))
    return math.dist(p,(a[0]+u*t,a[1]+v*t))

def contains(p,points):
    x,z=p
    odd=False
    for (u,v),(m,n) in zip(points,points[1:]+points[:1]):
        if (v>z)!=(n>z) and x < u+(z-v)*(m-u)/(n-v):
            odd=not odd
    return odd

buildings=[points for points in structures.values() if any(50<x<760 and -650<z<200 for x,z in points)]
clearance=1e6
collisions=[]
segments=[(a,b,r['width']/2) for r in roads.values() for a,b in zip(r['points'],r['points'][1:])
          if min(a[0],b[0])<735 and max(a[0],b[0])>90 and min(a[1],b[1])<185 and max(a[1],b[1])>-620]
for p in trees:
    clearance=min(clearance,min(distance(p,a,b)-half for a,b,half in segments))
    for b in buildings:
        if contains(p,b):
            collisions.append(p)
print('minimum tree distance beyond pavement',round(clearance,3),'building overlaps',collisions)
assert clearance>1.59
# Three mapped trees already fell inside footprints in bc479f8.
legacy = [[195.751,46.841],[214.377,22.259],[214.235,13.486]]
assert all(p in legacy for p in collisions)
print('grid tree candidates',sum(x%8==0 and z%8==4 for x,z in trees))
