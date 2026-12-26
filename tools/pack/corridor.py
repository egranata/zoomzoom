"""Extend the frozen Missoula sample south to Lolo on real US 93 geometry."""
import argparse
import collections
import hashlib
import json
import math
import os
from pathlib import Path
import random
import subprocess
import xml.etree.ElementTree as ET

from pack import (ROOT, TILE, ORIGIN, DRIVE, Projection, tags, road_data, height,
                  partition, restrictions, movements, distance2, near_polygon, lane_center, curve)

CACHE = ROOT/'.deps/geo'
BBOX = '-114.14,46.725,-114.025,46.85'
LOLO = '150950805'
END = '92508189'


def cell(p):
    return math.floor(p[0]/TILE),math.floor(p[1]/TILE)


def trace(ways, coords):
    """Follow the mainline south, respecting direction on divided sections."""
    node = ORIGIN
    path, ids = [node], []
    while True:
        choices = []
        for key,(way,refs,t) in ways.items():
            if key in ids or t.get('highway') not in ('trunk','primary'):
                continue
            if 'US 93' not in t.get('ref','') and t.get('name') != 'Brooks Street':
                continue
            if refs[-1]==node and t.get('oneway')!='yes':
                refs = refs[::-1]
            if refs[0]==node and coords[refs[-1]][1]>coords[node][1]:
                choices.append((key,refs))
        if len(choices)!=1:
            raise ValueError(f'Expected a single southbound route at {node}, got {len(choices)}')
        key,refs = choices[0]
        ids.append(key)
        path.extend(n for n in refs[1:] if coords[n][1]<12250)
        node = path[-1]
        if key==END:
            break
    if coords[node][1]<12000:
        raise ValueError('Highway did not reach southern outskirts')
    return [coords[n] for n in path],ids


def coverage(route):
    cells = {(x,z) for x in range(-3,3) for z in range(-3,3)}
    # Include adjacent 250 m cells even when the highway is sparsely noded.
    for a,b in zip(route,route[1:]):
        steps = max(1, math.ceil(math.dist(a,b)/50))
        for i in range(steps+1):
            x,z = cell([u+(v-u)*i/steps for u,v in zip(a,b)])
            cells.update((x+dx,z+dz) for dx in (-1,0,1) for dz in (-1,0,1) if z+dz<49)
    # Lolo residential grid, US 12 west and both approaches beyond town.
    for west,east,north,south in [(-18,-7,27,31),(-24,-7,31,38),(-19,-8,38,41),(-18,-10,41,44)]:
        cells.update((x,z) for x in range(west,east) for z in range(north,south))
    return cells


def spawn(road, z, backward, name):
    pts = road['points'][::-1] if backward else road['points']
    a,b = next((a,b) for a,b in zip(pts,pts[1:]) if min(a[1],b[1])<=z<=max(a[1],b[1]))
    direction = [(v-u)/math.dist(a,b) for u,v in zip(a,b)]
    offset = road['width']/2 * (1-1/road['lanes'])
    x = a[0]+(b[0]-a[0])*(z-a[1])/(b[1]-a[1])
    return dict(name=name, point=[round(x-offset*direction[1],3),round(z+offset*direction[0],3)],
                direction=direction, road=road['id'])


def plant(pack, cells):
    rng = random.Random(930012)
    grid = collections.defaultdict(list)
    def insert(points, margin, kind):
        xs,zs = zip(*points)
        for x in range(math.floor((min(xs)-margin)/50),math.floor((max(xs)+margin)/50)+1):
            for z in range(math.floor((min(zs)-margin)/50),math.floor((max(zs)+margin)/50)+1):
                grid[x,z].append((points,margin,kind))
    for r in pack['roads']:
        for a,b in zip(r['points'],r['points'][1:]):
            insert([a,b],r['width']/2+5,'road')
    for p in pack['buildings']+pack['parking']:
        insert(p['points'],2,'polygon')
    def place(p):
        if cell(p) not in cells or max(map(abs,p))<720:
            return
        for points,pad,kind in grid[p[0]//50,p[1]//50]:
            if kind=='road' and distance2(p,*points)<pad**2:
                return
            if kind=='polygon' and near_polygon(p,points):
                return
            if kind=='tree' and math.dist(p,points[0])<11:
                return
        pack['trees'].append(p)
        insert([p],11,'tree')
    for a,b in zip(pack['route'],pack['route'][1:]):
        length = math.dist(a,b)
        if not length:
            continue
        dx,dz = (b[0]-a[0])/length,(b[1]-a[1])/length
        for i in range(0,math.ceil(length),18):
            for side in [-1,1]:
                offset = side*rng.uniform(16,55)
                place([round(a[0]+i*dx-offset*dz,2),round(a[1]+i*dz+offset*dx,2)])
    for x,z in sorted(cells):
        for _ in range(3):
            place([x*TILE+rng.randrange(TILE),z*TILE+rng.randrange(TILE)])


def lolo_paths(paths, roads):
    # Longer tangent lead-ins prevent turning almost in place where the wide
    # US 93 carriageway meets a narrow cross street.
    for path in paths:
        def port(which):
            road = roads[path[which]]
            i = road['nodes'].index(path['junction'])
            step = 1 if path[which+'_direction']=='forward' else -1
            other = i-step if which=='from' else i+step
            a,b = road['points'][i],road['points'][other]
            axis = [(v-u)/math.dist(a,b) for u,v in zip(a,b)]
            point = [v+14*f for v,f in zip(a,axis)]
            forward = [-v for v in axis] if which=='from' else axis
            count = road[path[which+'_direction']]
            return lane_center(point,forward,road,count,path[which+'_lane']),forward
        a,f = port('from')
        b,g = port('to')
        path['points'] = curve(a,f,b,g,True)
        yield path


def build(xml):
    sample = ROOT/'game/missoula.json'
    data = json.loads(sample.read_text())
    projection = Projection(data['origin']['lon'],data['origin']['lat'])
    root = ET.parse(xml).getroot()
    coords = {n.get('id'):projection.local(float(n.get('lon')),float(n.get('lat'))) for n in root.iter('node')}
    ways = {w.get('id'):(w,[n.get('ref') for n in w.findall('nd')],tags(w)) for w in root.iter('way')}
    route,ids = trace(ways,coords)
    cells = coverage(route)
    sections = ('roads','buildings','parking')
    indexed = {k:{r['id']:r for r in data[k]} for k in sections}
    for key,(w,refs,t) in ways.items():
        selected = [i for i,n in enumerate(refs) if cell(coords[n]) in cells]
        if not selected:
            continue
        if t.get('highway') in DRIVE and t.get('area')!='yes':
            lo,hi = min(selected),max(selected)
            if key in indexed['roads']:
                old = indexed['roads'][key]
                if refs[lo] in old['nodes'] and refs[hi] in old['nodes']:
                    continue
                lo = min(lo,refs.index(old['nodes'][0]))
                hi = max(hi,refs.index(old['nodes'][-1]))
            if hi==lo:
                continue
            road = road_data(w,refs[lo:hi+1],coords,{})
            if key in indexed['roads']:
                indexed['roads'][key].update(road)
            else:
                indexed['roads'][key]=road
                data['roads'].append(road)
        elif len(refs)>3 and refs[0]==refs[-1]:
            poly = dict(id=key,points=[coords[n] for n in refs[:-1]])
            if t.get('building') and t['building']!='no' and key not in indexed['buildings']:
                data['buildings'].append(dict(**poly, tags=t,height=height(t)))
            elif t.get('amenity')=='parking' and key not in indexed['parking']:
                data['parking'].append(poly)
    for n in root.iter('node'):
        p = coords[n.get('id')]
        if cell(p) in cells and tags(n).get('highway')=='traffic_signals' and p not in data['signals']:
            data['signals'].append(p)
    for rule in restrictions(root,indexed['roads']):
        if rule not in data['restrictions']:
            data['restrictions'].append(rule)
    old_nodes = {j['id'] for j in data['junctions']}
    refs = collections.defaultdict(list)
    for r in data['roads']:
        for i,n in enumerate(r['nodes']):
            if n not in old_nodes:
                refs[n].append((r,i))
    for n,arms in refs.items():
        if len(arms)<2 or n not in coords:
            continue
        data['junctions'].append(dict(id=n,point=coords[n],roads=[r['id'] for r,i in arms],
                                       signal=any(math.dist(coords[n],s)<12 for s in data['signals'])))
        paths = movements(n,arms,data['restrictions'])
        if n=='44806155':
            paths = lolo_paths(paths,indexed['roads'])
        data['connectors'].extend(paths)
    xs,zs = zip(*cells)
    bounds = [min(xs)*TILE,min(zs)*TILE,(max(xs)+1)*TILE,(max(zs)+1)*TILE]
    data.update(route=route,route_roads=ids,
                coverage=dict(bounds=bounds,cells=sorted(cells),lolo=coords[LOLO]),
                corridor_sha256=hashlib.sha256(xml.read_bytes()).hexdigest(),
                spawns=[spawn(indexed['roads']['812750478'],155,True,'US 93 to Lolo'),
                        spawn(indexed['roads']['1293559298'],10100,True,'US 93 to Missoula')])
    data['diagnostics']['inferred_roads'] = [r['id'] for r in data['roads'] if r['inferred']]
    plant(data,cells)
    data['tiles']=partition(data)
    return data


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--cache',type=Path,default=CACHE)
    parser.add_argument('--output',type=Path,default=ROOT/'game/corridor.json')
    args=parser.parse_args()
    xml=args.cache/'corridor.osm'
    if not xml.exists():
        env=os.environ.copy()
        env['LD_LIBRARY_PATH']=str(ROOT/'.deps/usr/lib64')+':'+env.get('LD_LIBRARY_PATH','')
        env['PATH']=str(ROOT/'.deps/usr/bin')+':'+env['PATH']
        subprocess.run(['osmium','extract','-b',BBOX,'-s','complete_ways','-o',str(xml),
                        str(args.cache/'montana-latest.osm.pbf')],env=env,check=True)
    pack=build(xml)
    args.output.write_text(json.dumps(pack,sort_keys=True,separators=(',',':'),allow_nan=False)+'\n')
    print({k:len(v) for k,v in pack.items() if isinstance(v,list)})
    print(pack['coverage']['bounds'],pack['spawns'])
