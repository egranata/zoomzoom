"""Compile the M3 Elko disk and two I-80 approaches from frozen OSM geometry."""
import argparse
import collections
import json
import math
import os
from pathlib import Path
import random
import subprocess
import sys
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0,str(Path(__file__).resolve().parent))
from bitterroot import CACHE, Projection, TILE, cell, buffer, launch, route, partition
from pack import height, tags, near_polygon, distance2
from city import AUTO, STYLE, street, junctions, digest
from regions import _nearby_distance

BBOX = '-116.09,40.61,-115.425,41.06'
ENDPOINTS = [('139666691','1369161451'), ('1369161479','1897425702')]
ROAD_TYPES = AUTO | {'track'}
SIGNS = {'junction:ref','exit_to','tracktype','destination','destination:ref',
         'destination:street','destination:lanes','destination:ref:lanes'}
COVER = {'water','grass','grassland','wood','heath','scrub','wetland','forest',
         'farmland','meadow','bare_rock','sand','scree'}


def extract(cache):
    directory=cache/'elko'
    directory.mkdir(parents=True,exist_ok=True)
    xml=directory/'map.osm'
    if not xml.exists():
        env=os.environ.copy()
        for var,subdir in [('PATH','bin'),('LD_LIBRARY_PATH','lib64')]:
            env[var]=str(ROOT/'.deps/usr'/subdir)+':'+env.get(var,'')
        subprocess.run(['osmium','extract','-s','complete_ways','-b',BBOX,
                        str(cache/'nevada-latest.osm.pbf'),'-o',str(xml)],env=env,check=True)
    return xml


def parse(xml,projection):
    stops=set()
    coords, ways, signals, trees, rules = {},[],[],[],[]
    for _,obj in ET.iterparse(xml):
        if obj.tag not in ('node','way','relation'):
            continue
        key=obj.get('id')
        t=tags(obj)
        if obj.tag=='node':
            p=projection.local(float(obj.get('lon')),float(obj.get('lat')))
            coords[key]=p
            if t.get('highway')=='stop' and t.get('direction')!='backward':
                stops.add(key)
            if t.get('highway')=='traffic_signals':
                signals.append(p)
            if t.get('natural')=='tree':
                trees.append(p)
        elif obj.tag=='way':
            refs=[n.get('ref') for n in obj.findall('nd')]
            road=t.get('area')!='yes' and t.get('highway') in ROAD_TYPES
            if len(refs)>1:
                ways.append((key,refs,t,road))
        elif t.get('type')=='restriction' and 'restriction' in t:
            parts={e.get('role'):e.get('ref') for e in obj.findall('member')}
            if {'from','to','via'}<=parts.keys() and parts['via'] in coords:
                rules.append(dict(id=key,restriction=t['restriction'],**parts))
        obj.clear()
    return coords,ways,signals,trees,rules,stops


def disk_cells(projection,center,radius):
    # A half-cell diagonal plus margin bounds the distance from cell center
    # to the furthest cell corner in this local WGS84 chart.
    cells=set()
    n=math.ceil(radius/TILE)+2
    for x in range(-n,n):
        for z in range(-n,n):
            lon,lat=projection.geographic((x+.5)*TILE,(z+.5)*TILE)
            if _nearby_distance(lat,lon,center)<=radius+185:
                cells.add((x,z))
    return cells


def pieces(refs,coords,cells):
    first=None
    for i,(a,b) in enumerate(zip(refs,refs[1:])):
        p,q=coords[a],coords[b]
        active=cell(p) in cells or cell(q) in cells
        if not active:
            count=math.ceil(math.dist(p,q)/100)
            active=any(cell([x+(y-x)*j/count for x,y in zip(p,q)]) in cells for j in range(1,count))
        if active:
            if first is None:
                first=i
        elif first is not None:
            yield refs[first:i+1]
            first=None
    if first is not None:
        yield refs[first:]


def make_road(key,part,t,index,coords):
    way=ET.Element('way',id=key)
    for k,v in t.items():
        ET.SubElement(way,'tag',k=k,v=v)
    r=street(way,part,coords)
    r['tags'].update({k:v for k,v in t.items() if k in SIGNS})
    if t['highway']=='track':
        r.update(width=4.6,inferred=True)
    if index:
        r.update(osm_id=key,id=f'{key}-elko-{index}')
    return r


def plant(data,mapped,cells):
    # Scatter a little street and riparian canopy, leave desert slopes open.
    grid=collections.defaultdict(list)
    def block(points,pad,kind):
        xs,zs=zip(*points)
        for x in range(math.floor((min(xs)-pad)/50),math.floor((max(xs)+pad)/50)+1):
            for z in range(math.floor((min(zs)-pad)/50),math.floor((max(zs)+pad)/50)+1):
                grid[x,z].append((kind,points,pad))
    for r in data['roads']+data['rivers']:
        for a,b in zip(r['points'],r['points'][1:]):
            block([a,b],r['width']/2+5,'line')
    for b in data['buildings']+data['parking']:
        block(b['points'],2,'area')
    def add(p):
        if cell(p) not in cells: return False
        for kind,points,pad in grid[p[0]//50,p[1]//50]:
            if kind=='line' and distance2(p,*points)<pad**2: return False
            if kind=='area' and near_polygon(p,points): return False
            if kind=='tree' and math.dist(p,points[0])<pad: return False
        data['trees'].append(p)
        block([p],9,'tree')
        return True
    data['diagnostics']['mapped_trees']=sum(add(p) for p in mapped)
    developed={cell(b['points'][0]) for b in data['buildings']}
    rng=random.Random(150960267)
    for road in data['roads']+data['rivers']:
        river='tags' not in road
        if not river and road['tags']['highway']!='residential': continue
        gap=95 if river else 78
        remaining=rng.uniform(0,gap)
        for a,b in zip(road['points'],road['points'][1:]):
            length=math.dist(a,b)
            if not length: continue
            dx,dz=(b[0]-a[0])/length,(b[1]-a[1])/length
            while remaining<length:
                offset=rng.choice((-1,1))*(road['width']/2+rng.uniform(6,14))
                p=[round(a[0]+dx*remaining-dz*offset,2),round(a[1]+dz*remaining+dx*offset,2)]
                if river or cell(p) in developed:
                    add(p)
                remaining+=rng.uniform(.6,1.4)*gap
            remaining-=length


def build(cache):
    policy=json.loads((ROOT/'docs/geo/coverage.json').read_bytes())['elko']
    center=policy['center']
    p=Projection(center['lon'],center['lat'])
    xml=extract(cache)
    coords,ways,signals,mapped,rules,stops=parse(xml,p)
    origin=dict(id=center['osm_node'],lat=p.lat,lon=p.lon,east_per_degree=p.x,north_per_degree=p.z)
    data=dict(schema=1,tile_size=TILE,region='elko',origin=origin,source_sha256=digest(xml),
              attribution='© OpenStreetMap contributors, ODbL 1.0, https://www.openstreetmap.org/copyright',
              resident_road_count=0,resident_junction_count=0,roads=[],junctions=[],connectors=[],
              rivers=[],landcover=[],trees=[],buildings=[],parking=[],diagnostics={},spawns=[])
    radius=policy['boundary']['geodesic_radius_m']
    cells=disk_cells(p,center,radius)
    mainline=[w for w in ways if w[2].get('highway')=='motorway' and w[2].get('ref')=='I 80']
    for prefix,(start,end) in zip(('route','west'), ENDPOINTS):
        nodes,edges=route(mainline,coords,start,end)
        points=[coords[n] for n in nodes]
        cells.update(buffer(points))
        data[prefix]=points
        data[prefix+'_edges']=edges
        data[prefix+'_nodes']=nodes
        data[prefix+'_roads']=[r for i,r in enumerate(edges) if not i or r!=edges[i-1]]
    xs,zs=zip(*cells)
    bounds=[min(xs)*TILE,min(zs)*TILE,(max(xs)+1)*TILE,(max(zs)+1)*TILE]
    data['coverage']=dict(bounds=bounds,cells=sorted(cells),radius_m=radius)
    data['signals']=[s for s in signals if cell(s) in cells]
    aliases={}
    for key,refs,t,road in ways:
        if road:
            for index,part in enumerate(pieces(refs,coords,cells)):
                r=make_road(key,part,t,index,coords)
                if t['highway']=='motorway_link' and t.get('oneway')=='yes':
                    controls=[n for n in part[1:] if n in stops]
                    if controls:
                        r['stops']=controls
                data['roads'].append(r)
                for n in part:
                    aliases[key,n]=r['id']
        elif t.get('waterway')=='river':
            for index,part in enumerate(pieces(refs,coords,cells)):
                data['rivers'].append(dict(id=key if not index else f'{key}-{index}',
                    width=19 if t.get('name')=='Humboldt River' else 9,
                    name=t.get('name',''),points=[coords[n] for n in part]))
        elif len(refs)>3 and refs[0]==refs[-1] and any(cell(coords[n]) in cells for n in refs):
            feature=dict(id=key,points=[coords[n] for n in refs[:-1]])
            kind=t.get('natural',t.get('landuse'))
            if t.get('building') and t['building']!='no':
                props={k:v for k,v in t.items() if k in STYLE}
                data['buildings'].append(dict(**feature,height=height(t),tags=props))
            elif t.get('amenity')=='parking':
                data['parking'].append(feature)
            elif kind in COVER:
                data['landcover'].append(dict(**feature,kind=kind))
    data['restrictions']=[{**r,'from':aliases[r['from'],r['via']],'to':aliases[r['to'],r['via']]}
                          for r in rules if all((r[k],r['via']) in aliases for k in ('from','to'))]
    roads={r['id']:r for r in data['roads']}
    for prefix,target,label in [('route',-19000,'I-80 Eastbound'),('west',18500,'I-80 Westbound'),
                                ('route',4000,'East of Elko')]:
        pts=data[prefix]
        keys=data[prefix+'_edges']
        options=[i for i,(a,b) in enumerate(zip(pts,pts[1:])) if math.dist(a,b)>60 and
                 'bridge' not in roads[keys[i]]['tags']]
        i=min(options,key=lambda i:abs((pts[i][0]+pts[i+1][0])/2-target))
        data['spawns'].append(launch(data[prefix+'_nodes'],keys,coords,roads,i,label))
    downtown=roads['14359133']
    i=max(range(len(downtown['points'])-1),key=lambda i:math.dist(*downtown['points'][i:i+2]))
    data['spawns'].append(launch(downtown['nodes'],[downtown['id']]*len(downtown['nodes']),
                                 coords,roads,i,'Downtown Elko'))
    junctions(data)
    plant(data,mapped,cells)
    data['tiles']=partition(data)
    return data


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--cache',type=Path,default=CACHE)
    args=parser.parse_args()
    data=build(args.cache)
    output=args.cache/'elko/elko.json'
    output.write_text(json.dumps(data,sort_keys=True,ensure_ascii=False,separators=(',',':'),allow_nan=False)+'\n')
    print(output,data['coverage']['bounds'],len(data['coverage']['cells']))
    print({k:len(v) for k,v in data.items() if isinstance(v,list)})
    print(data['spawns'])
