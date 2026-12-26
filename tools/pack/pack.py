"""Compile the M2 Missoula OSM sample. Geometry is in local east/south meters."""
import argparse
import collections
import hashlib
import json
import math
from pathlib import Path
import random
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[2]
ORIGIN = '7579296340'
HALF = 700  # 600 m core and 100 m overlap on each side
DRIVE = {'trunk', 'trunk_link', 'primary', 'secondary', 'tertiary', 'residential', 'unclassified', 'service'}
WIDTH = {'service': 2.7, 'residential': 3.1, 'unclassified': 3.1}


class Projection:
    """WGS84 first-order tangent frame, exact inverse within this local chart."""
    def __init__(self, lon, lat):
        self.lon, self.lat = lon, lat
        phi = math.radians(lat)
        e2 = 0.0066943799901413165
        w = math.sqrt(1 - e2 * math.sin(phi)**2)
        self.x = math.radians(6378137 * math.cos(phi) / w)
        self.z = math.radians(6378137 * (1 - e2) / w**3)

    def local(self, lon, lat):
        return [round((lon - self.lon)*self.x, 3), round((self.lat - lat)*self.z, 3)]

    def geographic(self, x, z):
        return self.lon + x / self.x, self.lat - z / self.z


def tags(item):
    return {t.get('k'): t.get('v') for t in item.findall('tag')}


def inside(p):
    return max(map(abs, p)) <= HALF


def road_data(way, refs, coords, changes):
    key = way.get('id')
    t = tags(way)
    original = dict(t)
    if key in changes:
        patch = changes[key]
        if patch['version'] != way.get('version') or not patch['expect'].items() <= t.items():
            raise ValueError(f'Stale patch for way {key}, review against source first')
        t.update(patch['set'])
    reverse = t.get('oneway') == '-1'
    if reverse:
        refs = refs[::-1]
    one = t.get('oneway') in ('yes', 'true', '1', '-1')
    lanes = int(t.get('lanes', 1 if one else 2))
    moving = lanes - int(t.get('lanes:both_ways', 0))
    fw = int(t.get('lanes:forward', moving if one else (moving+1)//2))
    bw = int(t.get('lanes:backward', moving-fw))
    if reverse and 'lanes:backward' in t:
        fw, bw = bw, fw
    if min(fw, bw) < 0 or fw+bw > lanes:
        raise ValueError(f'Invalid lane counts for {key}')
    inferred = ['width']
    if 'lanes' not in t:
        inferred.append('lanes')
    if 'lanes:forward' not in t and not one:
        inferred.append('split')
    return dict(id=key, nodes=refs, points=[coords[n] for n in refs], tags=t,
                name=t.get('name', ''), lanes=lanes, forward=fw, backward=bw,
                width=round(lanes*WIDTH.get(t['highway'], 3.5), 2),
                inferred='lanes' in inferred or key in changes, estimates=inferred,
                **({'source_tags': original, 'patch': changes[key]} if key in changes else {}))


def inside_range(refs, coords):
    # Retain a full adjacent segment beyond both borders for seamless overlap.
    selected = [i for i,n in enumerate(refs) if inside(coords[n])]
    if not selected:
        return []
    return refs[max(0,selected[0]-1):selected[-1]+2]


def height(t):
    for key, factor in [('height', 1.0), ('building:levels', 3.4)]:
        try:
            value = float(t.get(key, '').removesuffix(' m'))*factor
            if 2 < value < 100:
                return value
        except ValueError:
            pass
    return 4.2 if t['building'] in ('house','garage','shed') else 6.0


def mesh_data(root, coords, changes):
    roads, buildings, parking = [], [], []
    for way in root.iter('way'):
        t = tags(way)
        refs = [n.get('ref') for n in way.findall('nd')]
        if len(refs) < 2:
            continue
        if t.get('highway') in DRIVE and t.get('area') != 'yes':
            clipped = inside_range(refs, coords)
            if len(clipped) >= 2:
                roads.append(road_data(way, clipped, coords, changes))
        elif refs[0] == refs[-1] and len(refs) > 3 and any(inside(coords[n]) for n in refs):
            polygon = dict(id=way.get('id'), points=[coords[n] for n in refs[:-1]])
            if t.get('building') and t['building'] != 'no':
                buildings.append(dict(**polygon, tags=t, height=height(t)))
            elif t.get('amenity') == 'parking':
                parking.append(polygon)
    if changes.keys() - {r['id'] for r in roads}:
        raise ValueError('Patched way missing from source')
    return roads, buildings, parking


def restrictions(root, road_ids):
    result = []
    for rel in root.iter('relation'):
        t = tags(rel)
        if t.get('type') != 'restriction':
            continue
        roles = {m.get('role'): m.get('ref') for m in rel.findall('member')}
        if roles.get('from') in road_ids and roles.get('to') in road_ids:
            result.append(dict(id=rel.get('id'), restriction=t['restriction'], **roles))
    return result


def distance2(p, a, b):
    dx, dz = b[0]-a[0], b[1]-a[1]
    u, v = p[0]-a[0], p[1]-a[1]
    t = max(0, min(1, (u*dx+v*dz)/max(dx*dx+dz*dz,1e-8)))
    return (u-t*dx)**2 + (v-t*dz)**2


def near_polygon(p, polygon):
    inside_ring = False
    x,z = p
    for a,b in zip(polygon, polygon[1:]+polygon[:1]):
        if distance2(p,a,b) < 2.0**2:
            return True
        if (a[1]>z) != (b[1]>z) and x < a[0]+(b[0]-a[0])*(z-a[1])/(b[1]-a[1]):
            inside_ring = not inside_ring
    return inside_ring


def vegetation(roads, buildings, parking):
    # Street trees go first. A 20 m index keeps exact road and polygon
    # exclusions inexpensive even for long, diagonal parking lots.
    rng = random.Random(7579296340)
    blocked = collections.defaultdict(list)
    def register(points, pad, feature):
        xs,zs = zip(*points)
        for i in range(math.floor((min(xs)-pad)/20),math.floor((max(xs)+pad)/20)+1):
            for j in range(math.floor((min(zs)-pad)/20),math.floor((max(zs)+pad)/20)+1):
                blocked[i,j].append(feature)
    def place(x,z):
        p = [round(x,2),round(z,2)]
        if not inside(p) or math.hypot(*p)<36:
            return
        for kind,item,pad in blocked[p[0]//20,p[1]//20]:
            if kind == 'ring' and near_polygon(p,item):
                return
            if kind == 'line' and distance2(p,*item)<pad*pad:
                return
            if kind == 'tree' and math.dist(p,item)<pad:
                return
        trees.append(p)
        register([p],9,('tree',p,9))
    trees = []
    for feature in buildings + parking:
        register(feature['points'],2,('ring',feature['points'],2))
    for road in roads:
        limit = road['width']/2+3.75
        for a,b in zip(road['points'],road['points'][1:]):
            register([a,b],limit,('line',(a,b),limit))
    for road in roads:
        if road['name'] not in ('Brooks Street', 'South Reserve Street'):
            continue
        for a,b in zip(road['points'],road['points'][1:]):
            span = math.dist(a,b)
            if span<1:
                continue
            dx,dz = (b[0]-a[0])/span,(b[1]-a[1])/span
            for side in (-1,1):
                for step in range(0,int(span),12):
                    offset = side*(road['width']/2+rng.uniform(4.1,6.4))
                    place(a[0]+step*dx-offset*dz,a[1]+step*dz+offset*dx)
    for radius, count in [(260,1700),(HALF,2350)]:
        for _ in range(count):
            place(rng.randrange(-radius,radius),rng.randrange(-radius,radius))
    return trees


TILE = 250


def partition(pack):
    """Store global geometry once and reference intersecting neighbors by index."""
    tiles = {}
    groups = ('roads','buildings','parking','trees','junctions','connectors','signals')

    def cell(key):
        if key not in tiles:
            tiles[key] = dict(x=key[0], z=key[1], overlap={},
                              **{g:[] for g in groups})
        return tiles[key]

    for group in groups:
        for index, feature in enumerate(pack[group]):
            if group in ('trees','signals'):
                points = [feature]
            elif group == 'junctions':
                points = [feature['point']]
            else:
                points = feature['points']
            owner = tuple(math.floor(v/TILE) for v in points[0])
            cell(owner)[group].append(index)
            padding = feature['width']/2+2 if group == 'roads' else 0
            xs,zs = zip(*points)
            for x in range(math.floor((min(xs)-padding)/TILE),math.floor((max(xs)+padding)/TILE)+1):
                for z in range(math.floor((min(zs)-padding)/TILE),math.floor((max(zs)+padding)/TILE)+1):
                    if (x,z) != owner:
                        cell((x,z))['overlap'].setdefault(group,[]).append(index)
    return [tiles[key] for key in sorted(tiles)]


def compile_pack(path, changes):
    root = ET.parse(path).getroot()
    center = root.find(f"node[@id='{ORIGIN}']")
    if center is None:
        raise ValueError('Missing Brooks/Reserve node')
    projection = Projection(float(center.get('lon')), float(center.get('lat')))
    coords = {n.get('id'): projection.local(float(n.get('lon')), float(n.get('lat')))
              for n in root.iter('node')}
    signals = [coords[n.get('id')] for n in root.iter('node')
               if inside(coords[n.get('id')]) and tags(n).get('highway') == 'traffic_signals']
    roads, buildings, parking = mesh_data(root, coords, changes)
    rules = restrictions(root, {road['id'] for road in roads})
    junctions, connectors = graph(roads, signals, rules)
    result = dict(schema=1,tile_size=TILE, source_sha256=hashlib.sha256(path.read_bytes()).hexdigest(),
                attribution='© OpenStreetMap contributors, ODbL 1.0, https://www.openstreetmap.org/copyright',
                origin=dict(id=ORIGIN, lat=projection.lat, lon=projection.lon,
                            east_per_degree=projection.x, north_per_degree=projection.z),
                roads=roads, buildings=buildings, parking=parking, signals=signals,
                trees=vegetation(roads, buildings, parking), junctions=junctions,
                connectors=connectors, restrictions=rules,
                diagnostics=dict(inferred_roads=[r['id'] for r in roads if r['inferred']],
                                 patched=sorted(changes), tree_source='procedural'))
    result['tiles'] = partition(result)
    return result


def arms(refs, main):
    for road, i in refs:
        for step in (-1,1):
            path = road['points'][i::step]
            if len(path)<2:
                continue
            # Use the full approach axis for the central stop bar and paint.
            center = path[0]
            target = path[-1] if main else path[1]
            span = math.dist(center, target)
            if span < .01:
                continue
            axis = [(b-a)/span for a,b in zip(center,target)]
            distance = min(span*.95,24 if main else 7)
            point = [x+v*distance for x,v in zip(center,axis)]
            yield road, step, axis, point


def lane_center(point, direction, road, count, lane):
    step = road['width']/road['lanes']
    offset = road['width']/2 - step*(count-lane-.5)
    return [point[0]-offset*direction[1],point[1]+offset*direction[0]]


def curve(a, f, b, g, detail):
    # Cubic tangent to both lane centers. Use tighter handles for sharp turns.
    chord = math.dist(a,b)
    length = chord * (.34 if sum(u*v for u,v in zip(f,g))>.9 else .52)
    steps = 24 if detail else 5
    return [[round((1-t)**3*x+3*(1-t)**2*t*(x+u*length)
                   +3*(1-t)*t**2*(y-v*length)+t**3*y,3)
             for x,u,y,v in zip(a,f,b,g)] for t in (i/steps for i in range(steps+1))]


def movements(node, refs, rules):
    paths = list(arms(refs, node==ORIGIN))
    for src, step, axis, entry in paths:
        incoming = 'forward' if step<0 else 'backward'
        count = src[incoming]
        f = [-axis[0],-axis[1]]
        arrows = src['tags'].get('turn:lanes:'+incoming,src['tags'].get('turn:lanes',''))
        slots = [set(s.split(';')) for s in arrows.split('|')] if arrows else []
        for dst, outstep, g, exit_point in paths:
            if src is dst and step == outstep:
                continue
            exits = dst['forward' if outstep>0 else 'backward']
            if not count or not exits:
                continue
            if any(rule['via']==node and rule['from']==src['id']
                   and (rule['to']==dst['id']) != rule['restriction'].startswith('only_')
                   for rule in rules):
                continue
            angle = math.degrees(math.atan2(f[0]*g[1]-f[1]*g[0],f[0]*g[0]+f[1]*g[1]))
            if abs(angle)>155:
                continue
            turn = 'through' if abs(angle)<40 else ('left' if angle<0 else 'right')
            # A slip diverges at a shallow angle. The turn slots on the
            # upstream through road describe the next signal, so retain
            # the full lane order along the continuing main carriageway.
            slip = dst['tags']['highway'].endswith('_link')
            if slip and src['tags']['highway'] != 'service' and abs(angle)>5:
                turn = 'right' if angle>0 else 'left'
            if src['tags']['highway'].endswith('_link') and abs(angle)>115:
                continue
            signal_slots = node == ORIGIN or slip
            explicit = signal_slots and len(slots)==count and src is not dst
            if explicit:
                lanes = [i for i,s in enumerate(slots) if turn in s or 'none' in s or '' in s]
            elif turn == 'through':
                lanes = list(range(count))
            else:
                lanes = [0 if turn=='left' else count-1]
            for rank,i in enumerate(lanes):
                j = max(0,exits-len(lanes)+rank) if turn=='right' else min(exits-1,rank)
                if src["tags"]["highway"].endswith("_link") and turn == "through":
                    j = exits-1  # right-side slip joins the outer receiving lane
                a = lane_center(entry,f,src,count,i)
                b = lane_center(exit_point,g,dst,exits,j)
                yield {'junction':node, 'from':src['id'], 'to':dst['id'], 'turn':turn,
                       'from_lane':i,'to_lane':j,'inferred':not explicit,
                       'from_direction':incoming,'to_direction':'forward' if outstep>0 else 'backward',
                       'points':curve(a,f,b,g,node==ORIGIN)}


def graph(roads, signals, rules):
    by_node = collections.defaultdict(list)
    for road in roads:
        for i,n in enumerate(road['nodes']):
            if inside(road['points'][i]):
                by_node[n].append((road,i))
    junctions, connectors = [], []
    for n,refs in by_node.items():
        if len(refs) < 2:
            continue
        point = refs[0][0]['points'][refs[0][1]]
        connectors.extend(movements(n,refs,rules))
        junctions.append(dict(id=n,point=point,roads=[r['id'] for r,i in refs],
                              signal=any(math.dist(point,s)<12 for s in signals)))
    return junctions, connectors


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--input', type=Path, default=ROOT/'.deps/geo/missoula.osm')
    parser.add_argument('--output', type=Path, default=ROOT/'game/missoula.json')
    parser.add_argument('--patches', type=Path, default=Path(__file__).with_name('patches.json'))
    args = parser.parse_args()
    data = compile_pack(args.input, json.loads(args.patches.read_text()))
    args.output.write_text(json.dumps(data, sort_keys=True, separators=(',', ':'), allow_nan=False)+'\n')
    print({k:len(v) for k,v in data.items() if isinstance(v,list)})
