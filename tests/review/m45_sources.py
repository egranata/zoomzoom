"""Check installed street coordinates independently against the packed road segments."""
from collections import Counter, defaultdict
import gzip
import hashlib
import json
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / 'game'
city = json.loads((ROOT/'city.json').read_bytes())
streets = json.loads((ROOT/'places/streets.json').read_bytes())
assert streets
assert len({row['label'].casefold() for row in streets}) == len(streets)
assert len({(row['lat'], row['lon']) for row in streets}) == len(streets)


def distance(p, a, b):
    dx, dy = b[0] - a[0], b[1] - a[1]
    if dx == dy == 0:
        return math.inf
    t = ((p[0]-a[0])*dx + (p[1]-a[1])*dy) / (dx*dx + dy*dy)
    return math.dist(p, (a[0]+t*dx, a[1]+t*dy)) if 0 < t < 1 else math.inf


def roads(pack):
    cells = {tuple(c) for c in pack['cells']}
    names = defaultdict(list)
    roads_seen = set()
    bands = 0
    for token, spec in pack['bands'].items():
        data = (folder/(token+'.bin')).read_bytes()
        assert hashlib.sha256(data).hexdigest() == spec['sha']
        tile = json.loads(gzip.decompress(data) if data[:2]==b'\x1f\x8b' else data)
        bands += 1
        for way in tile['roads']:
            if way['id'] not in roads_seen:
                names[way['name']].append(way)
                roads_seen.add(way['id'])
    if folder.name == 'pack':
        cells.update(map(tuple, city['coverage']['cells']))
        for way in city['roads']:
            names[way['name']].append(way)
            roads_seen.add(way['id'])
    print(folder.name, 'verified bands', bands, 'cells', len(cells), 'unique roads', len(roads_seen))
    return names, cells


def public(way):
    return (way['tags'].get('access') not in ('no', 'private', 'customers')
            and way['tags'].get('tunnel', 'no') == 'no'
            and (way['forward'] or way['backward']))


failures = []
checked = 0
for region in ['seattle', 'elko', 'pack']:
    folder = ROOT/'m3'/region
    pack = json.loads((folder/'catalog.json').read_bytes())
    origin = pack.get('origin', city['origin'])
    names, cells = roads(pack)
    count = Counter()
    max_error = 0
    for row in streets:
        if abs(row['lat']-origin['lat'])>1.5 or abs(row['lon']-origin['lon'])>1.5:
            continue
        checked += 1
        p = ((row['lon']-origin['lon'])*origin['east_per_degree'],
             (origin['lat']-row['lat'])*origin['north_per_degree'])
        cell = tuple(math.floor(v/250) for v in p)
        if cell not in cells:
            failures.append(('outside', row['label'], cell))
        nearby = [way for way in names[row['label'].split(',')[0]] if public(way)]
        d = min((distance(p, a, b) for way in nearby for a, b in zip(way['points'], way['points'][1:])), default=math.inf)
        if d > .05:
            failures.append(('off public street', row['label'], d))
        max_error = max(max_error, d)
        edge = any((cell[0]+dx, cell[1]+dy) not in cells for dx,dy in [(-1,0),(1,0),(0,-1),(0,1)])
        count['boundary' if edge else 'interior'] += 1
    print(region, 'street anchors', dict(count), 'max deviation', round(max_error, 6))
print('Checked', checked, 'failures',len(failures), failures[:12])
assert not failures and checked == len(streets)
