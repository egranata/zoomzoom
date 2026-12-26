"""Extract automatic US 93 scenery from the Montana OSM snapshot."""
import argparse
from collections import defaultdict
import heapq
import json
import math
import os
from pathlib import Path
import subprocess
import sys
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT/'tools/pack'))
from pack import Projection, tags, TILE, height, partition
from corridor import CACHE, cell
from city import STYLE, AUTO, street, plant, junctions, digest

REGIONS = {
    'bitterroot': ('-114.27,46.215,-113.97,46.77','44558263','45789359','Hamilton'),
    'mission': ('-114.45,46.88,-113.93,47.73','1384825800','7475039290','Polson'),
}


def extract(name, cache):
    path = cache / (name+'.osm')
    if not path.exists():
        env = os.environ.copy()
        for var,subdir in [('PATH','bin'), ('LD_LIBRARY_PATH','lib64')]:
            env[var] = str(ROOT/'.deps/usr'/subdir)+':'+env.get(var,'')
        subprocess.run(['osmium','extract','-s','complete_ways','-b',REGIONS[name][0],
                        str(cache/'montana-latest.osm.pbf'),'-o',str(path)],env=env,check=True)
    return path


def read(path, projection):
    coords, ways, signals, trees, restrictions = {}, [], [], [], []
    for _, obj in ET.iterparse(path):
        if obj.tag not in ('node','way','relation'):
            continue
        key = obj.get('id')
        t = tags(obj)
        if obj.tag == 'node':
            p = projection.local(float(obj.get('lon')),float(obj.get('lat')))
            coords[key] = p
            if t.get('highway') == 'traffic_signals':
                signals.append(p)
            if t.get('natural') == 'tree':
                trees.append(p)
        elif obj.tag == 'way' and (t.get('highway') in AUTO or t.get('building')
                or t.get('amenity') == 'parking' or t.get('waterway') == 'river'):
            refs = [n.get('ref') for n in obj.findall('nd')]
            if len(refs)>1 and t.get('area')!='yes' and t.get('highway') in AUTO:
                ways.append((key, refs, t, True))
            elif len(refs)>2:
                ways.append((key, refs, t, False))
        elif obj.tag=='relation' and t.get('type')=='restriction' and 'restriction' in t:
            parts={e.get('role'):e.get('ref') for e in obj.findall('member')}
            if {'from','to','via'} <= parts.keys() and parts['via'] in coords:
                restrictions.append(dict(id=key,restriction=t['restriction'],**parts))
        obj.clear()
    return coords, ways, signals, trees, restrictions


def route(ways,coords,start,end):
    graph = defaultdict(list)
    for key, refs, t, road in ways:
        if not road or t['highway'] not in ('motorway','trunk','primary','motorway_link',
                                            'trunk_link','primary_link','secondary'):
            continue
        cost = 1 if 'US 93' in t.get('ref','') or 'I 90' in t.get('ref','') else 8
        for a,b in zip(refs,refs[1:]):
            length = math.dist(coords[a], coords[b])*cost
            if t.get('oneway')!='-1':
                graph[a].append((b,key,length))
            if t.get('oneway') not in ('1','true','yes') and t.get('junction')!='roundabout':
                graph[b].append((a,key,length))
    dist, prev, queue = {start:0}, {}, [(0,start)]
    while queue:
        d,u = heapq.heappop(queue)
        if u==end:
            break
        if d!=dist[u]:
            continue
        for v,key,length in graph[u]:
            if d+length<dist.get(v,math.inf):
                dist[v]=d+length
                prev[v]=u,key
                heapq.heappush(queue,(d+length,v))
    if end not in prev:
        raise ValueError(f'Heading to {end}, stopped near {coords[min(dist,key=lambda u:math.dist(coords[u],coords[end]))]}')
    nodes, roads = [end], []
    while nodes[-1]!=start:
        u,key = prev[nodes[-1]]
        nodes.append(u)
        roads.append(key)
    return nodes[::-1], roads[::-1]


def buffer(points):
    cells=set()
    for a,b in zip(points,points[1:]):
        count=max(1,math.ceil(math.dist(a,b)/40))
        for i in range(count+1):
            x,z=cell([u+(v-u)*i/count for u,v in zip(a,b)])
            cells.update((x+dx,z+dz) for dx in (-1,0,1) for dz in (-1,0,1))
    return cells


def slices(refs, coords, cells, previous, required):
    """Maximal contiguous ranges of new OSM edges, including the seam node."""
    first = None
    for i,(a,b) in enumerate(zip(refs,refs[1:])):
        selected = ((a,b) in required or (b,a) in required or
                    cell(coords[a]) in cells or cell(coords[b]) in cells)
        if selected and (a,b) not in previous and (b,a) not in previous:
            if first is None:
                first = i
        elif first is not None:
            yield refs[first:i+1]
            first = None
    if first is not None:
        yield refs[first:]


def launch(nodes,edge_ids,coords,roads,index,name):
    a,b = coords[nodes[index]],coords[nodes[index+1]]
    delta = [(v-u)/math.dist(a,b) for u,v in zip(a,b)]
    way = roads[edge_ids[index]]
    offset = way['width']/2*(1-1/way['lanes'])
    point = [round((a[0]+b[0])/2-offset*delta[1],3),
             round((a[1]+b[1])/2+offset*delta[0],3)]
    return dict(point=point,name=name,direction=delta,road=way['id'])


def build(name, cache):
    xml=extract(name,cache)
    city=json.loads((ROOT/'game/city.json').read_bytes())
    origin=city['origin']
    coords,ways,signals,mapped,rules=read(xml,Projection(origin['lon'],origin['lat']))
    _,start,end,town=REGIONS[name]
    nodes,keys=route(ways,coords,start,end)
    points=[coords[n] for n in nodes]
    cells=buffer(points)
    if name=="bitterroot":
        for _,refs,t,road in ways:
            if road and t.get("name") in {"Sweeney Creek Loop","Upper Sweeney Creek Loop"}:
                cells.update(buffer([coords[n] for n in refs]))
    cells.difference_update(map(tuple,city["coverage"]["cells"]))
    xs,zs=zip(*cells)
    bounds=[min(xs)*TILE,min(zs)*TILE,(max(xs)+1)*TILE,(max(zs)+1)*TILE]
    data=dict(schema=1,tile_size=TILE,attribution=city['attribution'],origin=origin,
              source_sha256=digest(xml),region=name,route=points,route_nodes=nodes,
              coverage=dict(cells=sorted(cells),bounds=bounds),resident_road_count=0,
              roads=[],trees=[],parking=[],junctions=[],connectors=[],rivers=[],buildings=[],
              signals=[p for p in signals if cell(p) in cells],diagnostics={})
    prior={r['id']:set(zip(r['nodes'],r['nodes'][1:])) for r in city['roads']}
    existing={r['id'] for r in city['parking']+city['buildings']}
    required=defaultdict(set)
    for key,a,b in zip(keys,nodes,nodes[1:]):
        required[key].add((a,b))
    aliases,segments={},{}
    for key,refs,t,road in ways:
        if not road:
            if key in existing or cell(coords[refs[0]]) not in cells or refs[0]!=refs[-1]:
                continue
            feature=dict(id=key,points=[coords[n] for n in refs[:-1]])
            if t.get('building') and t['building']!='no':
                props={k:v for k,v in t.items() if k in STYLE}
                data['buildings'].append(dict(**feature,height=height(t),tags=props))
            elif t.get('amenity')=='parking':
                data['parking'].append(feature)
            continue
        for index,part in enumerate(slices(refs,coords,cells,prior.get(key,()),required.get(key,()))):
            way=ET.Element('way',id=key)
            for k,v in t.items():
                ET.SubElement(way,'tag',k=k,v=v)
            r=street(way,part,coords)
            if key in prior or index:
                r.update(osm_id=key,id=f'{key}-{name}-{index}')
            data['roads'].append(r)
            for n in part:
                aliases[key,n]=r['id']
            for a,b in zip(part,part[1:]):
                segments[key,a,b]=segments[key,b,a]=r['id']
    data['restrictions']=[{**rule,'from':aliases[rule['from'],rule['via']],
                            'to':aliases[rule['to'],rule['via']]} for rule in rules
                          if all((rule[field],rule['via']) in aliases for field in ('from','to'))]
    roads={r['id']:r for r in data['roads']}
    edge_ids=[segments[k,a,b] for k,a,b in zip(keys,nodes,nodes[1:])]
    data['route_roads']=[r for i,r in enumerate(edge_ids) if not i or r!=edge_ids[i-1]]
    data['route_edges']=edge_ids
    distances=[0.]
    for a,b in zip(points,points[1:]):
        distances.append(distances[-1]+math.dist(a,b))
    data['spawns']=[]
    for target,label in [(650,'US 93 to '+town),(distances[-1]-750,town+' approach')]:
        options=[i for i,(a,b) in enumerate(zip(points,points[1:])) if math.dist(a,b)>38
                 and cell(a) in cells and cell(b) in cells and 'bridge' not in roads[edge_ids[i]]['tags']]
        i=min(options,key=lambda i:abs((distances[i]+distances[i+1])/2-target))
        data['spawns'].append(launch(nodes,edge_ids,coords,roads,i,label))
    junctions(data)
    seen={j['id'] for j in city['junctions']}
    data['junctions']=[j for j in data['junctions'] if j['id'] not in seen]
    plant(data,mapped,cells)
    data['tiles']=partition(data)
    print(name,bounds,round(distances[-1]),'m',data['spawns'],flush=True)
    print({k:len(v) for k,v in data.items() if isinstance(v,list)},flush=True)
    return data


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--cache',type=Path,default=CACHE)
    parser.add_argument('--output',type=Path,default=ROOT/'game/m3')
    parser.add_argument('--region',choices=REGIONS)
    args=parser.parse_args()
    args.output.mkdir(parents=True,exist_ok=True)
    for name in ([args.region] if args.region else REGIONS):
        data=build(name,args.cache)
        (args.output/(name+'.json')).write_text(json.dumps(data,sort_keys=True,separators=(',',':'),
                                                         allow_nan=False,ensure_ascii=False)+'\n')
