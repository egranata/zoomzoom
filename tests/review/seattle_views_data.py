"""Independent collision guard around new Seattle visual assets."""
import gzip
from hashlib import sha256
import json
import math
from pathlib import Path
import subprocess
import sys

pack = Path('game/m3/seattle')
catalog = json.loads((pack / 'catalog.json').read_bytes())
roads = {}
trees = set()
towers = []
buildings = []


def load(blob):
    return json.loads(gzip.decompress(blob))


def vegetation(data):
    return {tuple(p) for t in data['tiles'] for p in t['trees']}


for x in range(-2, 2):
    for z in range(-1, 3):
        key = f'{x}_{z}'
        band = pack / (key + '.bin')
        blob = band.read_bytes()
        assert sha256(blob).hexdigest() == catalog['bands'][key]['sha']
        data = load(blob)
        old = load(subprocess.check_output(['git', 'show', f'355a38f:{band}']))
        trees.update(vegetation(data) - vegetation(old))
        roads.update((r['id'], r) for r in data['roads'])
        for tile in data['tiles']:
            for item in tile['buildings']:
                if item.get('tower'):
                    towers.append(item)
                points = item['points']
                xs, zs = zip(*points)
                buildings.append((min(xs), max(xs), min(zs), max(zs), points))

print('Additional trees', len(trees), 'tower parts', len(towers))
assert len(trees) > 0 and len(towers) == len({r['id'] for r in towers}) == 18
for r in towers:
    assert r['height'] > 0 and len(r['points']) >= 3


def inside(p, boundary):
    x, z = p
    odd = False
    for (a, b), (c, d) in zip(boundary, boundary[1:] + boundary[:1]):
        if (b > z) != (d > z) and (c - a) * (z - b) / (d - b) + a > x:
            odd = not odd
    return odd


def clearance(p):
    best = math.inf
    x, z = p
    for r in roads.values():
        for a, b in zip(r['points'], r['points'][1:]):
            if not (min(a[0], b[0])-25 < x < max(a[0], b[0])+25 and
                    min(a[1], b[1])-25 < z < max(a[1], b[1])+25):
                continue
            dx, dz = b[0]-a[0], b[1]-a[1]
            if not (dx or dz):
                continue
            t = max(0., min(1., ((x-a[0])*dx+(z-a[1])*dz)/(dx*dx+dz*dz)))
            best = min(best, math.hypot(x-a[0]-dx*t, z-a[1]-dz*t)-r['width']/2)
    return best


in_walls = [p for p in trees for l, r, t, b, poly in buildings
            if l <= p[0] <= r and t <= p[1] <= b and inside(p, poly)]
print('Trees inside buildings', in_walls)
assert not in_walls
distance = min(clearance(p) for p in trees)
print('Minimum distance of new trees from pavement', distance)
assert distance >= 1.59

if len(sys.argv) > 1:
    columns = json.loads(Path(sys.argv[1]).read_text())
    distance = min((clearance(p), p) for p in columns)
    print('Columns', len(columns), 'minimum distance to road', distance)
    assert len(columns) > 30 and distance[0] > .54
