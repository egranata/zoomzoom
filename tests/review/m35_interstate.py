"""Read the I-90 survey against a separate raw PBF selection and DEM lookups."""
from collections import Counter, defaultdict
from functools import lru_cache
import gzip
from hashlib import sha256
import json
import math
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET

from PIL import Image

DEPS = Path(__file__).resolve().parents[2]/'.deps'
SOURCE = DEPS/'geo'
TRIP = SOURCE/'i90'


def load_source(used):
    points = {}
    ways = {}
    origins = defaultdict(set)
    for state in ['montana', 'idaho', 'washington']:
        raw = subprocess.check_output(
            [DEPS/'usr/bin/osmium', 'tags-filter', SOURCE/f'{state}-latest.osm.pbf',
             'w/ref=*90*', '-f', 'osm'], env=dict(os.environ, LD_LIBRARY_PATH=str(DEPS/'usr/lib64')))
        data = ET.fromstring(raw)
        required = set()
        for obj in data.findall('way'):
            way = obj.get('id')
            if way not in used:
                continue
            tags = {i.get('k'):i.get('v') for i in obj.findall('tag')}
            assert 'I 90' in tags['ref'].split(';') and tags['highway']=='motorway'
            assert tags.get('access') not in ('private','no')
            refs = [n.get('ref') for n in obj.findall('nd')]
            if tags.get('oneway')=='-1':
                refs.reverse()
            assert ways.setdefault(way, (tags, refs)) == (tags, refs)
            origins[way].add(state)
            required.update(refs)
        for obj in data.findall('node'):
            key = obj.get('id')
            if key in required:
                p = float(obj.get('lon')),float(obj.get('lat'))
                assert points.setdefault(key, p) == p
        assert required <= points.keys()
    assert ways.keys() == used
    return points,ways,origins


def scale(lat):
    # Independent WGS84 degree-length series adequate to a few cm in a strip.
    c = lambda m: math.cos(math.radians(m*lat))
    return (111412.84*c(1)-93.5*c(3)+.118*c(5),
            111132.92-559.82*c(2)+1.175*c(4)-.0023*c(6))


@lru_cache(4)
def image(path):
    return Image.open(path)


def review():
    catalog = json.loads((TRIP/'catalog.json').read_bytes())
    strips = []
    for entry in catalog:
        blob = (TRIP/entry['file']).read_bytes()
        assert len(blob)==entry['size'] and sha256(blob).hexdigest()==entry['sha']
        strips.append(json.loads(gzip.decompress(blob)))
    points,ways,origins = load_source({r for strip in strips for r in strip['roads']})
    counts = Counter()
    samples = []
    rasters = set()
    joins = []
    lengths = []
    steps = []
    offsets = []
    seen = set()
    previous = None
    for info,strip in zip(catalog,strips):
        lon,lat = strip['origin']
        sx,sz = scale(lat)
        def local(key):
            a,b = points[key]
            return (a-lon)*sx,(lat-b)*sz
        assert local(info['start'])==(0,0)
        rows = strip['sections']
        assert len(rows)==info['samples']
        if previous:
            assert info['start']==previous[0]
            assert rows[0][3]==previous[1] and strip["first"]==previous[2]
            joins.append(max(abs(x-y) for x,y in zip(rows[0][3],previous[1])))
        previous = info["end"],rows[-1][3],strip["last"]
        key = info['start']
        dist = 0
        for i,(way,x,z,h) in enumerate(rows):
            assert len(h)==13 and all(-50<k<3000 for k in h)
            samples.extend(h)
            a,b = lon+x/sx,lat-z/sz
            path = SOURCE/f'n{math.floor(b)+1}w{-math.floor(a)}.tif'
            rasters.add(path.name)
            im = image(path)
            west,north = im.tag_v2[33922][3:5]
            dx,dy = im.tag_v2[33550][:2]
            # An approximate inverse may land on the next pixel at an edge.
            nearby = {round(im.getpixel((int((a-west)/dx+j),int((north-b)/dy+k))),1)
                      for j in (-.002,.002) for k in (-.002,.002)}
            assert h[6] in nearby, (path,i,x,z,h[6],nearby)
            if math.dist((x,z),local(key))<.025:
                offsets.append(math.dist((x,z),local(key)))
                if i==len(rows)-1:
                    assert key==info['end']
                    break
                assert key not in seen
                seen.add(key)
                tags,refs = ways[way]
                assert strip['roads'][way].items()<=tags.items()
                counts[tuple(sorted(origins[way]))]+=1
                j = refs.index(key)
                key = refs[j+1]
                current = way
            assert way==current and i<len(rows)-1
            u,v = rows[i+1][1:3]
            step = math.hypot(u-x,v-z)
            assert 0<step<=40.003
            steps.append(step)
            dist += step
            end = local(key)
            assert abs(math.dist((x,z),end) - step - math.dist((u,v),end))<.03
        assert abs(dist-info['distance'])<.1
        lengths.append(dist)
    assert -114.1<strips[0]['origin'][0]<-114 and -122.34<points[key][0]<-122.30
    assert 740000<sum(lengths)<770000
    assert all(counts[s,]>100 for s in ('montana','idaho','washington'))
    print(len(ways),'ways',len(seen),'edges',counts)
    print(len(strips),'strips',sum(lengths),'m, largest sample spacing',max(steps),
          'm, largest node discrepancy',max(offsets),'m')
    print(len(samples),'heights',min(samples),max(samples),'m',len(rasters),'DEM files',sorted(rasters))
    print('Cross-sections with different side samples',sum(k>0 for k in joins),
          'of',len(joins),'largest lateral difference',max(joins),'m')
    print('Total bytes including catalog',sum(i['size'] for i in catalog)+(TRIP/'catalog.json').stat().st_size)


def adversarial_build():
    sys.path.insert(0, str(DEPS.parent))
    from tools.m3 import interstate
    with tempfile.TemporaryDirectory() as td:
        interstate.OUT = Path(td)
        interstate.build()
        for p in interstate.OUT.iterdir():
            assert p.read_bytes() == (TRIP/p.name).read_bytes(), p
        print('Identical bytes after regeneration')
        interstate.CACHE = Path(td)
        xml = ('<osm><node id="1" lat="46" lon="-114"/><node id="2" lat="46" lon="-115"/>'
               '<way id="9"><nd ref="1"/><nd ref="2"/><tag k="ref" v="I 90"/>'
               '<tag k="oneway" v="-1"/><tag k="highway" v="motorway"/></way></osm>')
        for state in ('montana','idaho','washington'):
            (interstate.CACHE/f'{state}.osm').write_text(xml)
        edges = interstate.graph()[2]
        assert set(edges)=={'2'} and set(edges['2'])=={('1','9')}
        for inconsistent in (xml.replace('-115','-116'),xml.replace('v="-1"','v="yes"')):
            (interstate.CACHE/'idaho.osm').write_text(inconsistent)
            try:
                interstate.graph()
            except ValueError as e:
                print('Rejected',e)
            else:
                raise AssertionError('Accepted conflicting state input')
        interstate.raster.cache_clear()
        try:
            interstate.sample(-116.5,47.2)
        except FileNotFoundError:
            print('Missing DEM rejected')
        else:
            raise AssertionError('Accepted missing DEM')


if __name__=='__main__':
    review()
    adversarial_build()
