"""Offline westbound I-90 scale test. Outputs survey strips, not playable packs."""
from collections import defaultdict
from functools import lru_cache
import gzip
from hashlib import sha256
import heapq
import math
import xml.etree.ElementTree as ET

from PIL import Image
from .bitterroot import Projection, tags
from .pack_drive import ROOT, encode

CACHE = ROOT.parents[1]/'.deps/geo'
OUT = CACHE/'i90'


def graph():
    points,ways = {},{}
    edges = defaultdict(list)
    for state in ('montana','idaho','washington'):
        for _,obj in ET.iterparse(CACHE/(state+'.osm')):
            if obj.tag=='node':
                p = float(obj.get('lon')),float(obj.get('lat'))
                if points.setdefault(obj.get('id'),p)!=p:
                    raise ValueError('Conflicting node '+obj.get('id'))
            elif obj.tag=='way':
                t = tags(obj)
                if 'I 90' in t.get('ref','').split(';') and t['highway']=='motorway':
                    refs = [nd.get('ref') for nd in obj.findall('nd')]
                    if t.get('oneway')=='-1':
                        refs.reverse()
                    way = obj.get('id')
                    if ways.setdefault(way,(refs,t))!=(refs,t):
                        raise ValueError('Conflicting way '+way)
                    for a,b in zip(refs,refs[1:]):
                        edges[a].append((b,way))
            else:
                continue
            obj.clear()
    return points,ways,edges


def route(points,edges):
    def near(lon,lat):
        frame = Projection(lon,lat)
        return min((a for a in edges if points[edges[a][0][0]][0]<points[a][0]),key=lambda n:math.hypot(*frame.local(*points[n])))
    start,end = near(-114.05,46.915),near(-122.316,47.591)
    todo = [(0,start)]
    previous = {start:None}
    distances = {start:0}
    while todo:
        d,n = heapq.heappop(todo)
        if n==end:
            break
        if d>distances[n]:
            continue
        for b,way in edges[n]:
            cost = d+math.hypot(*Projection(*points[n]).local(*points[b]))
            if cost<distances.get(b,math.inf):
                distances[b] = cost
                previous[b] = n,way
                heapq.heappush(todo,(cost,b))
    else:
        raise ValueError((points[start],points[end],min(points[k] for k in previous)))
    result = []
    while end!=start:
        n,way = previous[end]
        result.append((n,end,way))
        end = n
    return result[::-1]


@lru_cache(4)
def raster(name):
    im = Image.open(CACHE/name)
    return im.load(),im.tag_v2[33922][3:5],im.tag_v2[33550][:2]


def sample(lon,lat):
    name = f'n{math.ceil(lat)}w{math.ceil(-lon)}.tif'
    pixels,(left,top),(dx,dy) = raster(name)
    h = pixels[int((lon-left)/dx),int((top-lat)/dy)]
    if not -50<h<3000:
        raise ValueError((lon,lat,h))
    return round(h,1)


def transect(points,path,index):
    # Use the same WGS84 transect on both sides of a chart change.
    origin = points[path[index][0] if index<len(path) else path[-1][1]]
    frame = Projection(*origin)
    x,z = frame.local(*points[path[max(0,index-1)][0]])
    u,v = frame.local(*points[path[min(len(path)-1,index)][1]])
    span = math.hypot(u-x,v-z)
    return [frame.geographic(-(v-z)*d/span,(u-x)*d/span) for d in range(-240,241,40)]


def build():
    OUT.mkdir(exist_ok=True)
    points,ways,edges = graph()
    path = route(points,edges)
    total,rows,parts = 0,[],[]
    print(len(path),points[path[0][0]],points[path[-1][1]])
    for i,(a,b,way) in enumerate(path):
        if not rows:
            origin = points[a]
            frame = Projection(*origin)
            start = a
            first = transect(points,path,i)
            refs = {}
            length = 0
        t = ways[way][1]
        refs[way] = {k:t[k] for k in ('lanes','bridge','tunnel','layer','name','ref') if k in t}
        x,z = frame.local(*points[a])
        u,v = frame.local(*points[b])
        span = math.hypot(u-x,v-z)
        if not span:
            raise ValueError((a,b))
        steps = math.ceil(span/40)
        last = length+span>=20000 or i==len(path)-1
        for j in range(steps+int(last)):
            px,pz = x+(u-x)*j/steps,z+(v-z)*j/steps
            if not rows:
                line = first
            elif j==steps:
                line = transect(points,path,i+1)
            else:
                line = [frame.geographic(px-(v-z)*d/span,pz+(u-x)*d/span) for d in range(-240,241,40)]
            heights = [sample(*p) for p in line]
            rows.append([way,round(px,3),round(pz,3),heights])
        length += span
        if last:
            blob = gzip.compress(encode(dict(origin=origin,roads=refs,sections=rows,first=first,last=line)),mtime=0)
            file = f'{len(parts):02}.gz'
            (OUT/file).write_bytes(blob)
            parts.append(dict(file=file,sha=sha256(blob).hexdigest(),size=len(blob),start=start,end=b,
                              distance=round(length,1),samples=len(rows)))
            total += length
            rows = []
    (OUT/'catalog.json').write_bytes(encode(parts))
    print(len(parts),total,sum(p['size'] for p in parts))


if __name__=='__main__':
    build()
