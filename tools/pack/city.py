"""Merge TIGER/Line Missoula and its road halo with the frozen Lolo corridor."""
import argparse
import collections
import hashlib
import json
import math
import os
from pathlib import Path
import random
import subprocess
import sys
import xml.etree.ElementTree as ET

from corridor import CACHE, cell, spawn
from pack import ROOT, TILE, Projection, DRIVE, height, tags, road_data, partition, movements, distance2, near_polygon
from places import make_places

sys.path.insert(0, str(ROOT/'.deps/usr/lib'/f'python{sys.version_info.major}.{sys.version_info.minor}'/'site-packages'))
import shapefile

BBOX = '-114.142,46.78,-113.895,46.96'
BRIDGE = '164017663'
COURT = '124767159'
AUTO = DRIVE | {'motorway','motorway_link','secondary_link','primary_link','tertiary_link','living_street'}
STREET_TAGS = {'highway','name','ref','bridge','bridge:name','layer','tunnel','oneway','junction',
               'width','maxspeed','surface','access','service','sidewalk','cycleway','motor_vehicle'}
STYLE = {'name','brand','building','height','building:levels','building:colour','building:material',
         'roof:shape','roof:colour','roof:material','shop','amenity','tourism','leisure','office','craft','healthcare'}


def digest(path):
    with path.open('rb') as f:
        return hashlib.file_digest(f,'sha256').hexdigest()


def city_cells(boundary, projection):
    with shapefile.Reader(str(boundary)) as reader:
        record, = (row for row in reader.iterShapeRecords() if row.record['GEOID']=='3050200')
    shape=record.shape
    cuts=list(shape.parts)+[len(shape.points)]
    cells=set()
    crossings=collections.defaultdict(list)
    for start,end in zip(cuts,cuts[1:]):
        ring=[projection.local(x,y) for x,y in shape.points[start:end]]
        for a,b in zip(ring,ring[1:]):
            steps=max(1,math.ceil(math.dist(a,b)/50))
            for i in range(steps):
                cells.add(cell([x+(y-x)*i/steps for x,y in zip(a,b)]))
            lo,hi=sorted((a,b),key=lambda p:p[1])
            for row in range(math.ceil(lo[1]/TILE-.5), math.ceil(hi[1]/TILE-.5)):
                ratio=((row+.5)*TILE-lo[1])/(hi[1]-lo[1])
                crossings[row].append(lo[0]+ratio*(hi[0]-lo[0]))
    for row,xx in crossings.items():
        xx.sort()
        if len(xx)%2:
            raise ValueError('Unpaired TIGER/Line edges')
        for a,b in zip(xx[::2],xx[1::2]):
            cells.update((x,row) for x in range(math.floor(a/TILE),math.floor(b/TILE)+1))
    return {(x+dx,z+dz) for x,z in cells for dx in [-1,0,1] for dz in [-1,0,1]}


def extract(cache):
    xml=cache/'city.osm'
    if not xml.exists():
        env=os.environ.copy()
        env['PATH']=str(ROOT/'.deps/usr/bin')+':'+env['PATH']
        env['LD_LIBRARY_PATH']=str(ROOT/'.deps/usr/lib64')+':'+env.get('LD_LIBRARY_PATH','')
        subprocess.run(['osmium','extract','-s','complete_ways','-b',BBOX,'-o',str(xml),
                        str(cache/'montana-latest.osm.pbf')],check=True,env=env)
    return xml


def street(way,refs,coords):
    t=tags(way)
    if "lanes:backward" in t and "lanes:forward" not in t and "lanes" in t:
        forward=int(t["lanes"])-int(t["lanes:backward"])-int(t.get("lanes:both_ways",0))
        ET.SubElement(way,"tag",k="lanes:forward",v=str(forward))
    r=road_data(way,refs,coords,{})
    t=r['tags']
    r['tags']={k:v for k,v in t.items() if k in STREET_TAGS or 'lanes' in k}
    if r['id']==BRIDGE:
        r.update(lanes=3,forward=1,backward=1,width=10.5,inferred=True,buffer=True)
    elif r['lanes']%2 and r['lanes']>1 and r['forward'] and r['backward'] and not any(
            k in t for k in ['lanes:forward','lanes:backward','lanes:both_ways']):
        r.update(forward=r['lanes']//2,backward=r['lanes']//2,inferred=True)
    return r


def read_city(data,xml,projection,cells):
    coords={}
    roads={r['id']:r for r in data['roads']}
    existing={b['id'] for b in data['buildings']+data['parking']}
    rivers=[]
    mapped=[]
    with xml.open('rb') as stream:
        for _,obj in ET.iterparse(stream):
            if obj.tag not in ('node','way','relation'):
                continue
            key=obj.get('id')
            t=tags(obj)
            if obj.tag=='node':
                p=projection.local(float(obj.get('lon')),float(obj.get('lat')))
                coords[key]=p
                if cell(p) in cells:
                    if t.get('highway')=='traffic_signals' and p not in data['signals']:
                        data['signals'].append(p)
                    if t.get('natural')=='tree':
                        mapped.append(p)
            elif obj.tag=='way':
                refs=[n.get('ref') for n in obj.findall('nd')]
                if len(refs)>1:
                    selected=[i for i,n in enumerate(refs) if cell(coords[n]) in cells]
                    if selected and t.get('highway') in AUTO and t.get('area')!='yes':
                        lo,hi=selected[0],selected[-1]
                        if key in roads:
                            old=roads[key]
                            if refs[lo] in old['nodes'] and refs[hi] in old['nodes']:
                                obj.clear()
                                continue
                            lo=min(lo,refs.index(old['nodes'][0]))
                            hi=max(hi,refs.index(old['nodes'][-1]))
                            expanded=refs[lo:hi+1]
                            old.update(nodes=expanded,points=[coords[n] for n in expanded])
                        elif lo!=hi:
                            r=street(obj,refs[lo:hi+1],coords)
                            data['roads'].append(r)
                            roads[key]=r
                    elif selected and t.get('waterway')=='river' and t.get('name')=='Clark Fork':
                        points=[coords[n] for n in refs if -7200<coords[n][0]<10400]
                        if len(points)>1:
                            rivers.append(dict(id=key,name=t['name'],points=points,width=float(t.get('width',30))))
                    elif selected and key not in existing and len(refs)>3 and refs[0]==refs[-1]:
                        if t.get('building') and t['building']!='no':
                            props={k:v for k,v in t.items() if k in STYLE}
                            data['buildings'].append(dict(id=key,points=[coords[n] for n in refs[:-1]],
                                                          tags=props,height=height(t)))
                        elif t.get('amenity')=='parking':
                            data['parking'].append(dict(id=key,points=[coords[n] for n in refs[:-1]]))
            elif t.get('type')=='restriction' and 'restriction' in t:
                parts={e.get('role'):e.get('ref') for e in obj.findall('member')}
                if (parts.get('from') in roads and parts.get('to') in roads and
                        parts.get('via') in coords and not any(x['id']==key for x in data['restrictions'])):
                    data['restrictions'].append(dict(id=key,restriction=t['restriction'],**parts))
            obj.clear()
    data['rivers']=rivers
    return roads,mapped


def junctions(data):
    seen={j['id']:j for j in data['junctions']}
    shared=collections.defaultdict(list)
    for r in data['roads']:
        for i,n in enumerate(r['nodes']):
            if n not in seen:
                shared[n].append((r,i))
            elif r['id'] not in seen[n]['roads']:
                # A previously clipped arm can now reach a resident junction.
                seen[n]['roads'].append(r['id'])
    lamps=collections.defaultdict(list)
    for p in data['signals']:
        lamps[cell(p)].append(p)
    for n,arms in shared.items():
        if len(arms)<2:
            continue
        p=arms[0][0]['points'][arms[0][1]]
        x,z=cell(p)
        signal=any(math.dist(p,s)<12 for i in range(x-1,x+2) for k in range(z-1,z+2) for s in lamps[i,k])
        data['junctions'].append(dict(id=n,point=p,signal=signal,roads=[r['id'] for r,i in arms]))
        if signal or any('Higgins Avenue' in r['name'] for r,_ in arms):
            data['connectors'].extend(movements(n,arms,data['restrictions']))


def plant(data,mapped,cells):
    rng=random.Random(3050200)
    occupied=collections.defaultdict(list)
    def block(points,pad,kind):
        xs,zs=zip(*points)
        for x in range(math.floor((min(xs)-pad)/50),math.floor((max(xs)+pad)/50)+1):
            for z in range(math.floor((min(zs)-pad)/50),math.floor((max(zs)+pad)/50)+1):
                occupied[x,z].append((kind,points,pad))
    for r in data['roads']+data['rivers']:
        for a,b in zip(r['points'],r['points'][1:]):
            block([a,b],r['width']/2+3.1,'line')
    for b in data['buildings']+data['parking']:
        block(b['points'],2,'area')
    for t in data['trees']:
        block([t],9,'tree')
    def add(p):
        if cell(p) not in cells:
            return False
        for kind,pts,pad in occupied[p[0]//50,p[1]//50]:
            if kind=='tree' and math.dist(p,pts[0])<pad:
                return False
            if kind=='line' and distance2(p,*pts)<pad**2:
                return False
            if kind=='area' and near_polygon(p,pts):
                return False
        data['trees'].append(p)
        block([p],9,'tree')
        return True
    count=sum(add(p) for p in mapped)
    data['diagnostics']['city_mapped_trees']=count
    for road in data['roads'][data['resident_road_count']:]:
        if road['tags']['highway'] not in ('residential','primary','secondary','tertiary'):
            continue
        for a,b in zip(road['points'],road['points'][1:]):
            length=math.dist(a,b)
            if length<15:
                continue
            dx,dz=(b[0]-a[0])/length,(b[1]-a[1])/length
            for pos in range(12,int(length),42):
                offset=rng.choice([-1,1])*(road['width']/2+rng.uniform(3.8,6.5))
                add([round(a[0]+dx*pos-dz*offset,2),round(a[1]+dz*pos+dx*offset,2)])
    for x,z in sorted(cells):
        for i in range(6):
            add([x*TILE+rng.randrange(TILE),z*TILE+rng.randrange(TILE)])


def build(cache):
    xml=extract(cache)
    data=json.loads((ROOT/'game/corridor.json').read_text())
    for group in ('roads','junctions','trees','buildings'):
        data['resident_'+group[:-1]+'_count']=len(data[group])
    p=Projection(data['origin']['lon'],data['origin']['lat'])
    boundary=cache/'tl_2025_30_place.zip'
    cells=city_cells(boundary,p)
    old=set(map(tuple,data['coverage']['cells']))
    roads,mapped=read_city(data,xml,p,cells)
    print('roads',len(roads),'buildings',len(data['buildings']),flush=True)
    junctions(data)
    data['spawns'].extend([spawn(roads['5773898'],-3788,False,'Downtown Higgins'),
                           spawn(roads[BRIDGE],-3460,False,'Beartracks Bridge'),
                           spawn(roads['562522907'],-4074,False,'County Courthouse')])
    for entry in data['spawns'][-3:]:
        print(entry)
    data['diagnostics']['inferred_roads']=[r['id'] for r in data['roads'] if r['inferred']]
    data['city_sha256']=digest(xml)
    data['boundary_sha256']=digest(boundary)
    plant(data,mapped,cells-old)
    cells |= old
    xs,zs=zip(*cells)
    bounds=[min(xs)*TILE,min(zs)*TILE,(max(xs)+1)*TILE,(max(zs)+1)*TILE]
    data['coverage'].update(bounds=bounds,cells=sorted(cells))
    data['tiles']=partition(data)
    return data


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--cache',type=Path,default=CACHE)
    parser.add_argument('--output',type=Path,default=ROOT/'game/city.json')
    parser.add_argument('--places',type=Path,default=ROOT/'game/city_places.json')
    args=parser.parse_args()
    data=build(args.cache)
    print(data['coverage']['bounds'],{k:len(v) for k,v in data.items() if isinstance(v,list)},flush=True)
    args.output.write_text(json.dumps(data,sort_keys=True,separators=(',',':'),allow_nan=False)+'\n')
    del data
    places=make_places(args.output,[args.cache/'city.osm'])
    places.update(json.loads((ROOT/'game/places.json').read_text()))
    places[COURT].update(type='civic',height=15,height_source='estimate')
    args.places.write_text(json.dumps(places,sort_keys=True,separators=(',',':'),ensure_ascii=False)+'\n')
