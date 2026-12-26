"""Extend two Seattle pack edges across the complete reviewed interchanges."""
import gzip
from hashlib import sha256
import json
import os
from pathlib import Path
import subprocess
import tempfile
import xml.etree.ElementTree as ET

from .seattle import AUTO, CACHE, OUT, P, SPAN, encode, profiles, street, tags

SOURCE = 'b578869a9d18aac49f3984b465448646c7b9dfe684714839585cb2ab59590fed'
# Two columns and four rows of 250 m cells. The bounds are inside the
# existing Seattle DEM. Keep complete OSM ways in the outer render margin.
RECTS = [(44, -54), (2, 58)]
# Only include links reaching a junction on each side. The next set of
# northbound ramps extends beyond the 160th Street study area.
LINKS = set("""
986179115 159941962 1094500412 1094500413 159942540 679646110
428239628 885780594 885780595 428239632 6337786 746395735
""".split())


def band(x,z):
    return f'{int(x//SPAN)}_{int(z//SPAN)}'


def extract():
    source = CACHE/'washington-latest.osm.pbf'
    if sha256(source.read_bytes()).hexdigest()!=SOURCE:
        raise ValueError('Review changed Washington snapshot')
    env = os.environ.copy()
    for k,d in [('PATH','bin'),('LD_LIBRARY_PATH','lib64')]:
        env[k] = str(CACHE.parent/'usr'/d)+':'+env.get(k,'')
    with tempfile.TemporaryDirectory() as tmp:
        for x,z in RECTS:
            nw = P.geographic(x*250-100,z*250-100)
            se = P.geographic((x+2)*250+100,(z+4)*250+100)
            box = ','.join(map(str,[nw[0],se[1],se[0],nw[1]]))
            path = Path(tmp)/f'{x}.osm'
            subprocess.run(['osmium','extract','-b',box,str(source),'-o',str(path)],check=True,env=env)
            yield ET.parse(path)


def apply(folder=OUT):
    raw = (folder/'catalog.json').read_bytes()
    if sha256(raw).hexdigest()!=(folder/'catalog.sha256').read_text().strip():
        raise ValueError('Invalid Seattle catalog')
    catalog = json.loads(raw)
    tiles = {(x,z):dict(x=x,z=z,buildings=[],trees=[],parking=[])
             for i,j in RECTS for x in range(i,i+2) for z in range(j,j+4)}
    packs = {}
    original = {}
    for key in sorted({band(x*250,z*250) for x,z in tiles}):
        pack = dict(tiles=[],roads=[],junctions=[])
        if key in catalog['bands']:
            blob = (folder/f'{key}.bin').read_bytes()
            if sha256(blob).hexdigest()!=catalog['bands'][key]['sha']:
                raise ValueError('Invalid band '+key)
            pack = json.loads(gzip.decompress(blob))
            for r in pack['roads']:
                if not r.get('edge_fill'):
                    original[r['id']] = r
        pack['roads'] = [r for r in pack['roads'] if not r.get('edge_fill')]
        pack['tiles'] = [t for t in pack['tiles'] if (t['x'],t['z']) not in tiles]
        pack['junctions'] = [j for j in pack['junctions'] if not j.get('edge_fill')]
        packs[key] = pack
    for (x,z),t in tiles.items():
        packs[band(x*250,z*250)]['tiles'].append(t)
    signals = {}
    roads = {}
    for xml in extract():
        coords = {}
        for node in xml.findall('node'):
            key = node.get('id')
            x,z = P.local(float(node.get('lon')),float(node.get('lat')))
            coords[key] = [x,z]
            if (x//250,z//250) in tiles and tags(node).get('highway')=='traffic_signals':
                signals[key] = []
        for way in xml.findall('way'):
            key = way.get('id')
            refs = [n.get('ref') for n in way.findall('nd')]
            if len(refs)<2:
                continue
            pts = [coords[n] for n in refs]
            t = tags(way)
            kind = t.get('highway','')
            if kind in AUTO and t.get('area')!='yes' and t.get('tunnel','no')=='no':
                if key in original:
                    roads[key] = original[key]
                    continue
                if key not in LINKS:
                    if kind.endswith('_link') or not any((x//250,z//250) in tiles for x,z in pts):
                        continue
                road = street(way,refs,coords)
                road['edge_fill'] = True
                roads[key] = road
            elif len(pts)>3 and refs[0]==refs[-1]:
                pts.pop()
                cell = tuple(sum(v)//(250*len(pts)) for v in zip(*pts))
                if cell not in tiles:
                    continue
                item = dict(id=key,points=pts)
                if t.get('building','no')!='no':
                    item.update(version=way.get('version'),height=4.2 if t['building'] in
                                ('house','garage','shed') else 7.,evidence='estimate',
                                tags={k:t[k] for k in ('building','name') if k in t})
                    tiles[cell]['buildings'].append(item)
                elif t.get('amenity')=='parking':
                    tiles[cell]['parking'].append(item)
    if not LINKS.issubset(roads):
        raise ValueError('Missing ramp '+str(LINKS-roads.keys()))
    profiles([r for r in roads.values() if r.get('edge_fill')])
    for key,r in sorted(roads.items()):
        for n in r['nodes']:
            if n in signals: signals[n].append(key)
        owners = set()
        for a,b in zip(r['points'],r['points'][1:]):
            for i in range(int(min(a[0],b[0])//SPAN),int(max(a[0],b[0])//SPAN)+1):
                for j in range(int(min(a[1],b[1])//SPAN),int(max(a[1],b[1])//SPAN)+1):
                    owners.add(f'{i}_{j}')
        for owner in owners & packs.keys():
            pack = packs[owner]
            if not any(other['id']==key for other in pack['roads']):
                pack['roads'].append(r)
    for n,ids in sorted(signals.items()):
        if not ids:
            continue
        r = roads[ids[0]]
        p = r['points'][r['nodes'].index(n)]
        js = packs[band(*p)]['junctions']
        if not any(j['id']==n for j in js):
            js.append(dict(id=n,signal=True,point=p,roads=ids,edge_fill=True))
    for key,pack in packs.items():
        pack["roads"].sort(key=lambda r:r["id"])
        data = encode(pack)
        blob = gzip.compress(data,compresslevel=6,mtime=0)
        catalog['bands'][key] = dict(size=len(blob),sha=sha256(blob).hexdigest(),raw_size=len(data))
        (folder/f'{key}.bin').write_bytes(blob)
    catalog['cells'].extend(list(k) for k in tiles if list(k) not in catalog['cells'])
    raw = encode(catalog)
    (folder/'catalog.json').write_bytes(raw)
    (folder/'catalog.sha256').write_text(sha256(raw).hexdigest())
