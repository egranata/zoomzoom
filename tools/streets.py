"""Refresh the offline street index from the road geometry shipped with the game."""
from collections import defaultdict
import gzip
from hashlib import sha256
import json
from math import dist, floor
from pathlib import Path

GAME = Path(__file__).resolve().parents[1] / 'game'
OUTPUT = GAME / 'places' / 'streets.json'
PUBLIC = {'yes', 'permissive', 'official', 'designated'}
STREETS = {'motorway', 'trunk', 'primary', 'secondary', 'tertiary', 'unclassified',
           'residential', 'living_street'}
UNPAVED = {'gravel', 'compacted', 'unpaved', 'dirt', 'ground', 'sand', 'earth', 'grass',
           'fine_gravel', 'mud', 'rock', 'woodchips'}


def eligible(road):
    tags = road['tags']
    return (road['name'].strip() and tags['highway'] in STREETS
            and road['width'] >= 4 and (road['forward'] or road['backward'])
            and 'tunnel' not in tags and 'junction' not in tags
            and tags.get('surface') not in UNPAVED
            and all(tags.get(k, 'yes') in PUBLIC for k in ('access', 'vehicle', 'motor_vehicle', 'motorcar')))


def packed(folder):
    root = GAME / 'm3' / folder
    raw = (root / 'catalog.json').read_bytes()
    if sha256(raw).hexdigest() != (root / 'catalog.sha256').read_text().strip():
        raise ValueError(f'Invalid catalog in {folder}')
    catalog = json.loads(raw)
    roads = {}
    for band, spec in sorted(catalog['bands'].items()):
        data = (root / f'{band}.bin').read_bytes()
        if len(data) != spec['size'] or sha256(data).hexdigest() != spec['sha']:
            raise ValueError(f'Invalid band {folder}/{band}')
        if 'raw_size' in spec:
            data = gzip.decompress(data)
        for road in json.loads(data)['roads']:
            roads.setdefault(road['id'], road)
    return catalog, list(roads.values())


def regions():
    city = json.loads((GAME / 'city.json').read_bytes())
    yield 'Missoula, MT', city['origin'], city['coverage']['cells'], city['roads']
    for folder, suffix in [('pack', 'Montana'), ('elko', 'Elko, NV'), ('seattle', 'Seattle, WA')]:
        catalog, roads = packed(folder)
        yield suffix, catalog.get('origin', city['origin']), catalog['cells'], roads


def near(x, z, a, b, radius):
    dx, dz = b[0]-a[0], b[1]-a[1]
    length2 = dx*dx + dz*dz
    t = min(1., max(0., ((x-a[0])*dx + (z-a[1])*dz) / length2)) if length2 else 0.
    return (x-a[0]-t*dx)**2 + (z-a[1]-t*dz)**2 < radius**2


def select(cells, roads):
    # All roads, including driveways, can cross a candidate. Bucket their
    # padded bounding boxes to limit precise intersection tests to neighbours.
    grid = defaultdict(list)
    for road in roads:
        radius = road['width'] / 2 + 3.
        for a, b in zip(road['points'], road['points'][1:]):
            for i in range(floor((min(a[0], b[0])-radius)/32), floor((max(a[0], b[0])+radius)/32)+1):
                for j in range(floor((min(a[1], b[1])-radius)/32), floor((max(a[1], b[1])+radius)/32)+1):
                    grid[i, j].append((road['id'], a, b, radius))

    covered = set(map(tuple, cells))
    best = {}
    for road in roads:
        if not eligible(road):
            continue
        name = road['name'].strip()
        key = name.casefold()
        for a, b in zip(road['points'], road['points'][1:]):
            length = dist(a, b)
            if length < 20:
                continue
            x, z = (a[0]+b[0])/2, (a[1]+b[1])/2
            if any((floor((x+u)/250), floor((z+v)/250)) not in covered
                   for u in (-20, 0, 20) for v in (-20, 0, 20)):
                continue
            # Prefer long straight sections on ordinary ground, then proximity
            # to the regional origin. Geometry beyond 90 m adds no benefit.
            score = ('bridge' not in road['tags'], min(length, 90.), -(x*x+z*z))
            if key in best and score <= best[key][0]:
                continue
            if any(other != road['id'] and near(x, z, c, d, radius)
                   for other, c, d, radius in grid[floor(x/32), floor(z/32)]):
                continue
            best[key] = (score, name, x, z)
    return [best[k][1:] for k in sorted(best)]


def build():
    places = []
    for suffix, origin, cells, roads in regions():
        points = select(cells, roads)
        print(suffix, len(points))
        for name, x, z in points:
            places.append(dict(label=f'{name}, {suffix}',
                               lat=round(origin['lat']-z/origin['north_per_degree'], 7),
                               lon=round(origin['lon']+x/origin['east_per_degree'], 7)))
    return places


def encode(places):
    return '[\n' + ',\n'.join(json.dumps(p, ensure_ascii=False, separators=(',', ':')) for p in places) + '\n]\n'


if __name__ == '__main__':
    OUTPUT.write_text(encode(build()), encoding='utf-8')
