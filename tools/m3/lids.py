"""Restore reviewed covered carriageways and interchange ramps to Seattle."""
from collections import defaultdict
import gzip
from hashlib import sha256
import heapq
import json
import math
import os
from pathlib import Path
import subprocess
import tempfile
import xml.etree.ElementTree as ET

from .seattle import CACHE, OUT, P, SPAN, street, encode, tags

SOURCE = "9e86ecec2d544171669205166ba70373fa5ea440c384dd6d20eb1d9915f94f58"
# OSM node identities, directions and approach widths come from the same
# extract as the surrounding roads. Never join coincident x/z crossings.
WAYS = set("""
981053037 424807773 1097566102 1249280748 1097566104
566433353 413192318 289155700 826002197 826002196 290255690
289155716 310013767 290255685 310013768 913036486 913036484
913036483 913036485 160643778
4637363 1067912205 4744435 31884787
4722412 4722415 30617899 966771537 4810356 621898610 160634187
""".split())
# Cross streets on top of the lids, including ramp overpasses.
UPPER = set("""
1036136085 1249280749 1173093074 540575274 1179848484 1249280746
29599112 310187445 6484027 268823336 289155753 622495341 1106677692
370101730 460436705 370101731 566445541 305515006 622484113
8165855 39707693 398813069 728981253 49394439 879681128 1507620853
398440293 364419111
""".split())


# Underground merges need the complete chain to the next surface exit.
CUTS = {
    "baker": "4810379 98733141 481403971 123889275 123889282 4744267",
    "island": "42856600 14382125 621898623",
    "aurora": "548597249 635718966 548597250 635718965 668520065 668520066",
    "arch": "171121268 486260017 1383924412",
    "union": "96260963 426055964",
    "seneca": "106927268",
    "crest": "160640896",
    "passage": "608799188 223565743 1217909729 1217909730 124940362 1217909731 1217909732 1217909736",
}
CUT_IDS = {key:site for site,keys in CUTS.items() for key in keys.split()}
WAYS.update(CUT_IDS)


def extract():
    src = CACHE/'seattle.osm.pbf'
    if sha256(src.read_bytes()).hexdigest() != SOURCE:
        raise ValueError('Review changed Seattle source before opening portals')
    usr = CACHE.parent/'usr'
    env = os.environ.copy()
    for variable, subdir in [('PATH','bin'), ('LD_LIBRARY_PATH','lib64')]:
        env[variable] = str(usr/subdir)+':'+env.get(variable,'')
    with tempfile.TemporaryDirectory() as folder:
        out = Path(folder)/'bores.osm'
        subprocess.run(['osmium','getid',str(src),*['w'+k for k in sorted(WAYS)],
                        '-r','-o',str(out)],check=True,env=env)
        root = ET.parse(out)
    coords = {n.get('id'):P.local(float(n.get('lon')),float(n.get('lat')))
              for n in root.findall('node')}
    records = {}
    for w in root.findall('way'):
        t = tags(w)
        site = CUT_IDS.get(w.get('id'))
        expected = 'building_passage' if site=='passage' else 'yes'
        if t.get('tunnel')!=expected or t.get('oneway')!='yes' or t.get('access') in ('private','no'):
            raise ValueError(w.get('id'))
        road = street(w,[n.get('ref') for n in w.findall('nd')],coords)
        road.update(bore=True, covered=True)
        if site:
            road['cut'] = site
        # The inferred two-lane envelope must fit beside 114th Avenue.
        if road['id']=='30617899':
            road.update(width=6.4, east_shift=.75)
        records[road['id']] = road
    if records.keys()!=WAYS:
        raise ValueError('Incomplete extract')
    return records


def near(a,b,p):
    dx,dz = b[0]-a[0],b[1]-a[1]
    u = max(0.,min(1.,((p[0]-a[0])*dx+(p[1]-a[1])*dz)/(dx*dx+dz*dz or 1)))
    return math.hypot(a[0]+dx*u-p[0],a[1]+dz*u-p[1])


def overlaps(a,b,c,d,radius):
    def side(p,q,u):
        return (q[0]-p[0])*(u[1]-p[1])-(q[1]-p[1])*(u[0]-p[0])
    return (side(a,b,c)*side(a,b,d)<0 and side(c,d,a)*side(c,d,b)<0
            or min(near(a,b,c),near(a,b,d),near(c,d,a),near(c,d,b))<radius)


def profiles(roads,bores):
    # The regional DEM is the lower pavement. Raise the crossing decks
    # above the 4.85 m soffit and 40 cm roof. Fade the extra lift along
    # connected roads at 6.5%, sharing a single value at each junction.
    links = defaultdict(list)
    height = {}
    for key,r in roads.items():
        # Keep the service divergence level with I-90 across the full
        # shared pavement. Independent shortest paths tilt their overlap.
        if key in ('879681128','1507620853'):
            for n,(x,z) in zip(r['nodes'],r['points']):
                if 1876<x<1930:
                    height[n] = 6.2
        for i,(a,b) in enumerate(zip(r['points'],r['points'][1:])):
            u,v = r['nodes'][i:i+2]
            fall = math.dist(a,b)*.065
            links[u].append((v,fall))
            links[v].append((u,fall))
            if key in UPPER:
                for bore in bores.values():
                    radius = (r['width']+bore['width'])/2 + 4.
                    if any(overlaps(a,b,c,d,radius) for c,d in zip(bore['points'],bore['points'][1:])):
                        height[u] = height[v] = 6.2
                        break
    todo = [(-h,n) for n,h in height.items()]
    heapq.heapify(todo)
    while todo:
        cost,n = heapq.heappop(todo)
        if -cost<height[n]:
            continue
        for other,fall in links[n]:
            h = -cost-fall
            if h>height.get(other,0.):
                height[other] = h
                heapq.heappush(todo,(-h,other))
    for key,r in roads.items():
        if key in WAYS:
            continue
        values = [round(height.get(n,0.),3) for n in r['nodes']]
        if any(values):
            r['lid_lift'] = values
    for r in bores.values():
        if any(n in height for n in r['nodes']):
            raise ValueError('Lift reaches lower deck '+r['id'])
    if any('lid_lift' not in roads[k] for k in UPPER):
        raise ValueError('Missing lid crossing')


def apply(folder=OUT):
    catalog = json.loads((folder/'catalog.json').read_bytes())
    bores = extract()
    packs = {}
    roads = {}
    # Limit the working set to the covers and adjoining bands.
    for key,spec in catalog['bands'].items():
        x,z = map(int,key.split('_'))
        if not (-2<=x<=10 and -4<=z<=6 or 10<=x<=12 and 3<=z<=6 or 6<=x<=9 and 2<=z<=5
                or 0<=x<=3 and -8<=z<=-6 or 0<=x<=3 and 2<=z<=5
                or 9<=x<=12 and -1<=z<=2):
            continue
        blob = (folder/(key+'.bin')).read_bytes()
        if sha256(blob).hexdigest()!=spec['sha']:
            raise ValueError(key)
        pack = json.loads(gzip.decompress(blob))
        packs[key] = pack
        for r in pack['roads']:
            if r['id'] not in WAYS:
                r.pop('lid_lift',None)
                r.pop('stack_lift',None)
                r.pop('crossing',None)
                roads[r['id']] = r
    profiles(roads,bores)
    # Move all upper levels together. Exclude the lower approaches and
    # the short open-air link between the two Roanoke bores. Extend the
    # plateau west along Roanoke so the fade avoids the existing steep hill.
    for west,east,z,lower in [
        (945,1030,-2210,{'4637359','1067912206','4848619'}),
        (12130,12130,4745,{'4744413','4744417','4744405','31884808'}),
    ]:
        for key,r in roads.items():
            if key in lower:
                continue
            radius = 190 + r['width']/2 + 5
            if any(overlaps(a,b,(west,z),(east,z),radius)
                   for a,b in zip(r['points'],r['points'][1:])):
                r['stack_lift'] = [west,east,z]
    # Raise the surface streets across the shallow mouths. Include
    # neighboring streets on the same plane to keep shared nodes level.
    for x,z,rise,start,end,ids in [
        (2542,3671,4.6,20,87,{'337742188'}),
        (6473,3604,5.7,19,87,{'344300161'}),
        (421,1132,6.1,39,108,None),
        (-635,104,5.6,18,97,None),
        (47,3240,3.6,17,74,{'635755148'}),
    ]:
        for key,r in {**roads,**bores}.items():
            if key in bores and r.get("cut")!="passage": continue
            if ids is not None:
                if key not in ids: continue
            elif r['tags']['highway'].startswith('motorway') and key not in (
                    '243738297','243738305','531638072','124940792','4755239'):
                continue
            if any(near(a,b,(x,z))<end+15 for a,b in zip(r['points'],r['points'][1:])):
                r['crossing'] = [x,z,rise,start,end]
    for key,pack in packs.items():
        pack['roads'] = [roads[r['id']] for r in pack['roads'] if r['id'] not in WAYS]
        for r in bores.values():
            for a,b in zip(r['points'],r['points'][1:]):
                x,z = map(int,key.split('_'))
                if all(min(p,q)//SPAN<=k<=max(p,q)//SPAN for p,q,k in zip(a,b,[x,z])):
                    pack['roads'].append(r)
                    break
        raw = encode(pack)
        path = folder/(key+'.bin')
        if raw==gzip.decompress(path.read_bytes()):
            continue
        blob = gzip.compress(raw,compresslevel=6,mtime=0)
        catalog['bands'][key] = dict(sha=sha256(blob).hexdigest(),size=len(blob),raw_size=len(raw))
        path.write_bytes(blob)
        print('Updated',key)
    # The terrain mesh is generated before streaming the roads. Store
    # the mouth outlines in the same snapshot as the new pavements.
    catalog['cuts'] = [[r['cut'],r['width'],r['points']] for r in bores.values()
                       if r.get('cut') in ('aurora','arch','baker','island','seneca')]
    blob = encode(catalog)
    (folder/'catalog.json').write_bytes(blob)
    (folder/'catalog.sha256').write_text(sha256(blob).hexdigest())


if __name__=='__main__':
    apply()
