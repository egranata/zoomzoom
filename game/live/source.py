"""Runtime public input reader. No downloaded code, services or preprocessing."""
import datetime
import gzip
import hashlib
import io
import json
import math
from pathlib import Path
import resource
import struct
import sys
import time
import urllib.parse
import urllib.request
from PIL import Image

PLANET = 'https://tiles.openfreemap.org/planet'
NAIP = 'https://apps.geo.fpac.usda.gov/geo-imagery/rest/services/naip/conus_naip/ImageServer'
DEM = 'https://s3.amazonaws.com/elevation-tiles-prod/terrarium'
ZOOM = 14
N = 1 << ZOOM
SPAN = 40075016.68557849/N
GRID = 64


def integer(buf, i):
    value = 0
    for shift in range(0, 70, 7):
        b = buf[i]
        i += 1
        value |= (b & 127) << shift
        if b < 128:
            return value, i
    raise ValueError('invalid varint')


def numbers(buf):
    i = 0
    while i < len(buf):
        n, i = integer(buf, i)
        yield n


def fields(buf):
    i = 0
    while i < len(buf):
        token, i = integer(buf, i)
        wire = token & 7
        if wire == 0:
            value, i = integer(buf, i)
        else:
            if wire == 2:
                size, i = integer(buf, i)
            else:
                size = {1:8, 5:4}[wire]
            if i+size > len(buf):
                raise ValueError('short protobuf')
            value = buf[i:i+size]
            i += size
        yield token >> 3, value


def signed(n):
    return (n >> 1) ^ -(n & 1)


def scalar(buf):
    t, v = next(fields(buf))
    if t == 1:
        return v.decode()
    if t in (2, 3):
        return struct.unpack('<f' if t == 2 else '<d', v)[0]
    return signed(v) if t == 6 else v


def paths(buf, extent):
    line = []
    x = y = 0
    it = numbers(buf)
    for cmd in it:
        op = cmd & 7
        if op == 7:
            if cmd != 15 or len(line)<3:
                raise ValueError("invalid ring")
            yield line
            line = []
            continue
        if (op==2 and not line) or not (cmd >> 3) or op not in (1, 2) or cmd >> 3 > 100000:
            raise ValueError('invalid geometry')
        for _ in range(cmd >> 3):
            if op == 1 and line:
                yield line
                line = []
            x += signed(next(it))
            y += signed(next(it))
            if not (-extent <= x <= 2*extent and -extent <= y <= 2*extent):
                raise ValueError('invalid tile coordinate')
            line.append((x/extent, y/extent))
    if line:
        yield line


def vectors(buf):
    for field, layer in fields(buf):
        if field != 3:
            continue
        parts = list(fields(layer))
        meta = dict(parts)
        name = meta[1].decode()
        if name not in ('transportation','building','landcover','landuse','water','transportation_name','waterway','poi'):
            continue
        if meta[15] not in (1, 2):
            raise ValueError('unknown vector version')
        keys = [v.decode() for k,v in parts if k == 3]
        values = [scalar(v) for k,v in parts if k == 4]
        for k,v in parts:
            if k != 2:
                continue
            feature = dict(fields(v))
            indexes = numbers(feature.get(2,b''))
            attrs = {keys[i]:values[next(indexes)] for i in indexes}
            for line in paths(feature[4],meta.get(5,4096)):
                yield name, feature.get(1,0), attrs, line

class Source:
    def __init__(self, root, limit):
        self.root = root
        self.left = limit
        self.used = 0
        self.inputs = []
        self.attempts = 0

    def fetch(self, name, url, maximum):
        if self.left <= 0:
            raise ValueError('Transfer exhausted')
        self.attempts += 1
        (self.root/"attempts").write_text(str(self.attempts))
        request = urllib.request.Request(url, headers={'User-Agent':'Zoomzoom/3.7 (+https://github.com/egranata/zoomzoom)'})
        with urllib.request.urlopen(request, timeout=12) as response:
            if not response.url.startswith('https://'):
                raise ValueError('Unverified origin')
            length = int(response.headers.get('Content-Length',0))
            if length > self.left:
                raise ValueError(f'Need {length:,} bytes for {name}')
            if length > maximum:
                raise ValueError('Oversize '+name)
            body = bytearray()
            while True:
                cap = min(65536,self.left,maximum-len(body))
                if not cap:
                    if length and length == len(body):
                        break
                    raise ValueError('Transfer limit reached for '+name)
                part = response.read(cap)
                if not part:
                    break
                body.extend(part)
                self.left -= len(part)
                self.used += len(part)
                (self.root/'usage').write_text(str(self.used))
            if not body or length and length != len(body):
                raise ValueError('Incomplete '+name)
            item = dict(name=name,url=url,sha=hashlib.sha256(body).hexdigest(),size=len(body),
                        version=response.headers.get('ETag') or response.headers.get('Last-Modified'))
            (self.root/name).write_bytes(body)
            self.inputs.append(item)
            if body[:2] == b'\x1f\x8b':
                body = gzip.GzipFile(fileobj=io.BytesIO(body)).read(16000001)
                if len(body) > 16000000:
                    raise ValueError('Oversize vector')
            return body


def image(data, size, fmt):
    photo = Image.open(io.BytesIO(data),formats=[fmt])
    if photo.size != (size,size):
        raise ValueError('Unexpected raster size')
    return photo.convert('RGB')


def elevation(src, x, y):
    # Sample a common lattice, including the same pixel on each shared edge.
    tiles = {}
    heights = []
    for j in range(GRID+1):
        for i in range(GRID+1):
            a, u = divmod((x*GRID+i)*2,256)
            b, v = divmod((y*GRID+j)*2,256)
            key = (a%8192,b)
            if key not in tiles:
                name = 'dem%d'%len(tiles)
                tiles[key] = image(src.fetch(name,f'{DEM}/13/{key[0]}/{b}.png',300000),256,'PNG')
            r,g,h = tiles[key].getpixel((u,v))
            z = r*256+g+h/256-32768
            if not -11000 <= z <= 9000:
                raise ValueError('Invalid elevation')
            heights.append(round(z,3))
    return heights


def aerial(src, x, y):
    bbox = ','.join(str(round(t*SPAN,2)) for t in [x-N/2,N/2-1-y,x+1-N/2,N/2-y])
    query = urllib.parse.urlencode(dict(geometry=json.dumps(dict(zip(('xmin','ymin','xmax','ymax'),map(float,bbox.split(',')))) | {'spatialReference':{'wkid':3857}}),spatialRel='esriSpatialRelIntersects',geometryType='esriGeometryEnvelope',
                                        outFields='year_ts,QQDATE',returnGeometry='false',where='Category=1',f='json'))
    records = json.loads(src.fetch('dates',NAIP+'/query?'+query,200000))
    years = [int(r['attributes']['year_ts']) for r in records['features'] if r['attributes'].get('year_ts')]
    year = datetime.date.today().year
    if not years or min(years)<year-4 or max(years)>year or records.get('exceededTransferLimit'):
        raise ValueError('No recent NAIP coverage')
    url = NAIP+f'/exportImage?bbox={bbox}&bboxSR=3857&imageSR=3857&size=3072,3072&format=jpg&f=image'
    ids = [r['attributes']['OBJECTID'] for r in records['features'] if r['attributes'].get('year_ts')]
    url += '&'+urllib.parse.urlencode(dict(mosaicRule=json.dumps(dict(mosaicMethod='esriMosaicLockRaster',lockRasterIds=ids))))
    return image(src.fetch('photo',url,6000000),3072,'JPEG'),min(years)


def clip(a,b):
    if a==b or a[0]==b[0]==1 or a[1]==b[1]==1:
        return
    lo, hi = 0.,1.
    for p,q in zip(a,b):
        if p==q:
            if p<0 or p>1:
                return
        else:
            t,u = sorted((-p/(q-p),(1-p)/(q-p)))
            lo,hi = max(lo,t),min(hi,u)
    if lo<hi:
        return [tuple(round(p+(q-p)*s,8) for p,q in zip(a,b)) for s in (lo,hi)]


def pixel(photo, x, y):
    if 0 <= x < 1 and 0 <= y < 1:
        return photo.getpixel((int(x*3072),int(y*3072)))
    return (0,0,0)


def roof(photo, points):
    # Require consistent interior samples with contrasting edges on two sides.
    x,y = (sum(c)/len(points) for c in zip(*points))
    samples = []
    edges = 0
    for a,b in zip(points,points[1:]+points[:1]):
        dx,dy = (a[0]+b[0])/2-x,(a[1]+b[1])/2-y
        if math.hypot(dx,dy)*3072 < 5:
            continue
        inside = pixel(photo,x+dx*.65,y+dy*.65)
        outside = pixel(photo,x+dx*1.25,y+dy*1.25)
        if min(outside)>12 and abs(sum(inside)-sum(outside))>75:
            edges += 1
        if 50<min(inside) and max(inside)<235 and inside[1]<inside[0]*1.18:
            samples.append(inside)
    if edges<2 or len(samples)<3:
        return
    color = [sorted(c)[len(samples)//2] for c in zip(*samples)]
    if sum(math.dist(c,color)<50 for c in samples)<len(samples)*.75:
        return
    return ''.join('%02x'%v for v in color)


def evidence(photo, a,b,width,span):
    dx,dy = b[0]-a[0],b[1]-a[1]
    length = math.hypot(dx,dy)
    if length*span<15:
        return {}
    rx,ry = -dy/length/span,dx/length/span
    rows = []
    for i in range(17):
        t = .1+.8*i/16
        row = []
        for j in range(-16,17):
            rgb = pixel(photo,a[0]+dx*t+rx*j*.5,a[1]+dy*t+ry*j*.5)
            row.append(sum(rgb)//3 if max(rgb)-min(rgb)<40 else 0)
        if 55<row[16]<190:
            rows.append(row)
    if len(rows)<11:
        return {}
    profile = [sorted(c)[len(rows)//2] for c in zip(*rows)]
    # A symmetric, persistent transition near both mapped edges. Never move
    # the centerline or alter collision based on photography.
    sides = []
    for sign in (-1,1):
        candidates = [i for i in range(4,16) if abs(i-width)<3]
        if not candidates:
            return {}
        edge = max(candidates,key=lambda i: abs(profile[16+sign*i]-profile[16+sign*(i+1)]))
        if min(profile[16+sign*edge],profile[16+sign*(edge+1)])<35 or abs(profile[16+sign*edge]-profile[16+sign*(edge+1)])<23:
            return {}
        sides.append(edge)
    if abs(sides[0]-sides[1])>2:
        return {}
    lines = [i-16 for i in range(10,23) if profile[i]>150 and profile[i]>max(profile[i-1],profile[i+1])+30]
    result = dict(edges=sides,lines=lines)
    # A pale continuous center strip bordered by dark asphalt can indicate
    # a raised divider. Only widen the painted buffer, never add a collider.
    if width>=10 and min(profile[15:18])>145 and max(profile[12],profile[20])<115:
        result['median'] = True
    # Transverse groups of bright stripes require support at several offsets.
    if 20<length*span<220:
        bright = []
        for i in range(int(length*span*2)):
            t = i*.5/(length*span)
            samples = [pixel(photo,a[0]+dx*t+rx*j,a[1]+dy*t+ry*j) for j in (-2,-1,0,1,2)]
            bright.append(sum(min(rgb)>155 and max(rgb)-min(rgb)<35 for rgb in samples)>=4)
        runs = [i for i in range(1,len(bright)) if bright[i] and not bright[i-1]]
        for i in range(3,len(runs)):
            if all(2<=runs[j]-runs[j-1]<=4 for j in range(i-2,i+1)):
                result['crossing'] = [n*.5 for n in runs[i-3:i+1]]
                break
    return result


WIDTHS = dict(motorway=11,trunk=11,primary=13,secondary=11,tertiary=9,minor=7,service=5,track=4,busway=7)


def roof_shape(photo, points):
    # A ridge must divide the footprint into two internally consistent planes.
    if len(points)!=4:
        return -1
    for axis in (0,1):
        a,b,c,d = points[axis:]+points[:axis]
        if math.dist(a,b)*3072<13:
            continue
        sides = []
        for s in (.22,.78):
            samples = []
            for t in (.24,.38,.52,.66,.78):
                p = [(1-t)*(a[k]*(1-s)+b[k]*s)+t*(d[k]*(1-s)+c[k]*s) for k in (0,1)]
                rgb = pixel(photo,*p)
                if min(rgb)<60 or max(rgb)>225:
                    return -1
                samples.append(sum(rgb)/3)
            if max(samples)-min(samples)>16:
                break
            sides.append(sum(samples)/len(samples))
        if len(sides)==2 and 19<abs(sides[0]-sides[1])<55:
            return axis
    return -1


def lot_stripes(photo, points, span):
    if len(points)!=4:
        return []
    a,b,c,d = points
    # Accept repeated narrow stripes on a mapped lot, never isolated cars.
    for _ in range(2):
        n = int(math.dist(a,b)*span*2)
        if 30<n<600:
            def at(t,s):
                return tuple((1-s)*(a[k]*(1-t)+b[k]*t)+s*(d[k]*(1-t)+c[k]*t) for k in (0,1))
            depth = min(.8,4/max(1,math.dist(a,d)*span))
            highs = []
            for j in range(1,n-1):
                v = [min(pixel(photo,*at(j/n,depth*k/6))) for k in range(1,7)]
                if min(v)>135 and max(v)-min(v)<60:
                    highs.append(j)
            for k in range(3,len(highs)):
                if all(4<=highs[m]-highs[m-1]<=7 for m in range(k-2,k+1)):
                    return [(at(j/n,0),at(j/n,depth)) for j in highs[k-3:k+1]]
        a,b,c,d = b,c,d,a
    return []


# Widths in metres for mapped waterway centre lines. Polygon water retains
# its measured outline. Skip culverts and underground portions.
CHANNELS = dict(river=12.,canal=5.,stream=2.5,ditch=1.2,drain=1.2)


def nearest(p, a, b):
    dx, dy = b[0]-a[0], b[1]-a[1]
    denom = dx*dx+dy*dy
    if not denom:
        return a
    t = min(1.,max(0.,((p[0]-a[0])*dx+(p[1]-a[1])*dy)/denom))
    return a[0]+dx*t, a[1]+dy*t


def canopy_at(p, building, span):
    # OpenMapTiles can encode a pump canopy as a solid default-height
    # building. Require a small, rectangular, low footprint centred on the
    # fuel point. Leave adjacent stores and ambiguous structures solid.
    ring, height = building[:2]
    if len(ring)!=4 or not 3<=height<=8 or not all(0<=v<1 for q in ring for v in q):
        return False
    center = tuple(sum(axis)/4 for axis in zip(*ring))
    if math.dist(p,center)*span>2:
        return False
    for i, q in enumerate(ring):
        a, b = ring[i-1], ring[(i+1)%4]
        if not 5<=math.dist(a,q)*span<=45:
            return False
        dot = sum((x-z)*(y-z) for x,y,z in zip(a,b,q))
        if abs(dot)>.16*math.dist(a,q)*math.dist(b,q):
            return False
    return True


def stations(points, lanes, buildings, span):
    if not lanes:
        return []
    result = []
    for p in points:
        lane = min(lanes,key=lambda pair:math.dist(p,nearest(p,*pair)))
        if math.dist(p,nearest(p,*lane))*span>20:
            continue
        roof = []
        for building in buildings:
            if canopy_at(p,building,span):
                roof = building[0]
                if len(building)==6:
                    building.append('canopy')
                break
        result.append(dict(point=p,roof=roof,lane=lane))
    return result


def add_land(scene, rows, span):
    aisles, streams, spaces, pumps, lanes = [], [], [], [], []
    cover = []
    prior = None
    # Cover order is identical in old and new tiles. Keep any stripes
    # detected from the photograph when converting rings to polygons.
    old = iter(scene['cover'])
    for layer, _, attrs, points in rows:
        kind = attrs.get('class','')
        if layer in ('landcover','landuse','water') and len(points)>=3:
            record = next(old)
            # MVT uses positive signed area for outer rings in screen
            # coordinates. An inner ring belongs to its preceding outer
            # ring within the same feature (shared attrs object).
            if prior is attrs and sum(a[0]*b[1]-a[1]*b[0] for a,b in zip(points,points[1:]+points[:1]))<0:
                if len(cover[-1])==3:
                    cover[-1].append([])
                cover[-1][3].append(record[1])
            else:
                cover.append(record)
            prior = attrs
            continue
        if attrs.get('brunnel')=='tunnel' or attrs.get('access') in ('private','no'):
            continue
        if layer=='poi' and len(points)==1 and all(0<=v<1 for v in points[0]):
            subtype = attrs.get('subclass',kind)
            if subtype=='fuel' and kind=='fuel':
                pumps.append(points[0])
            elif subtype=='parking' and kind=='parking':
                spaces.append(points[0])
        if layer=='waterway' and kind in CHANNELS:
            for a,b in zip(points,points[1:]):
                edge = clip(a,b)
                if edge:
                    streams.append([*edge, CHANNELS[kind]])
        if layer=='transportation' and kind=='service':
            for a,b in zip(points,points[1:]):
                edge = clip(a,b)
                if edge:
                    lanes.append(edge)
                    if attrs.get('service')=='parking_aisle':
                        aisles.append(edge)
    if next(old,None) is not None:
        raise ValueError('Mismatched cover geometry')
    scene.update(cover=cover,land_version=1,streams=streams,aisles=aisles,
                 parking_points=spaces,fuel=stations(pumps,lanes,scene['buildings'],span))
    return scene


def crosses(a,b,c,d):
    def side(p,q,r):
        return (q[0]-p[0])*(r[1]-p[1])-(q[1]-p[1])*(r[0]-p[0])
    return side(a,b,c)*side(a,b,d)<0 and side(c,d,a)*side(c,d,b)<0


def add_underpasses(scene, features, span):
    # Only short straight spans with both portals in this tile. Render
    # above the road surface, so stacked streets cannot share this model.
    scene['underpass_version'] = 1
    def open_road(t):
        return not t.get('ramp') and all(t.get(k) in (None,'yes','public')
            for k in ('access','vehicle','motor_vehicle','motorcar'))

    ways = [(i,t,p) for layer,i,t,p in features if layer=='transportation']
    tunnels = [(i,t,p) for i,t,p in ways if t.get('brunnel')=='tunnel'
               and t.get('class') in ('primary','secondary','tertiary')
               and t.get('layer')==-1 and len(p)==2 and open_road(t)]
    if not tunnels:
        return scene
    rails, roads, approaches, links, names = [], [], set(), set(), {}
    for i,t,path in ways:
        kind = t.get('class')
        edges = list(zip(path,path[1:]))
        if kind=='rail' and t.get('brunnel')!='tunnel':
            rails.extend(edges)
        if kind not in WIDTHS:
            continue
        roads.extend(edges)
        if t.get('brunnel') or not open_road(t):
            continue
        for a,b in edges:
            if a!=b:
                approaches.update(((kind,a),(kind,b)))
                if math.dist(a,b)*span<=15:
                    links.update(((kind,a,b),(kind,b,a)))
    for layer,i,t,path in features:
        if layer=='transportation_name':
            names[i,t.get('class')] = t.get('name',t.get('ref',''))
    candidates = []
    for i,t,path in tunnels:
        kind = t['class']
        a,b = path
        margin = (WIDTHS[kind]/2+1)/span
        if not 0<math.dist(a,b)*span<=60 or any(
                (kind,p) not in approaches or any(v<=margin or v>=1-margin for v in p) for p in path):
            continue
        if any(crosses(a,b,c,d) or min(math.dist(p,nearest(p,a,b)) for p in (c,d))<margin
               or min(math.dist(p,nearest(p,c,d)) for p in path)<margin
               for c,d in roads if c not in path and d not in path):
            continue
        def blocks(ring):
            # Reject buildings touching the deck or enclosing a portal.
            inside = False
            for j,d in enumerate(ring):
                c = ring[j-1]
                if crosses(a,b,c,d) or min(math.dist(c,nearest(c,a,b)),
                        *(math.dist(p,nearest(p,c,d)) for p in path))<=margin:
                    return True
                if (c[1]>a[1])!=(d[1]>a[1]) and a[0]<c[0]+(a[1]-c[1])*(d[0]-c[0])/(d[1]-c[1]):
                    inside = not inside
            return inside
        if any(blocks(ring) for layer,_,_,ring in features if layer=='building'):
            continue
        candidates.append((i,t,path,any(crosses(a,b,c,d) for c,d in rails)))
    for i,t,path,rail in candidates:
        kind = t['class']
        # Simplified rail lines can miss one span of a divided crossing.
        if not rail and not (i and any(other==i and confirmed and attrs['class']==kind
                and any((kind,p,q) in links for p in path for q in ends)
                for other,attrs,ends,confirmed in candidates)):
            continue
        scene['roads'].append([*clip(*path),WIDTHS[kind],kind,names.get((i,kind),''),
                               {'underpass':True},t.get('oneway',0)])
    return scene


def enrich(vector, scene, span):
    if scene.get('underpass_version')==1:
        return scene
    if vector[:2]==b'\x1f\x8b':
        vector = gzip.GzipFile(fileobj=io.BytesIO(vector)).read(16000001)
    if len(vector)>16000000:
        raise ValueError('Oversize vector')
    features = list(vectors(vector))
    if scene.get('land_version')!=1:
        add_land(scene,features,span)
    return add_underpasses(scene,features,span)


def generate(vector, photo, span):
    roads,buildings,cover = [],[],[]
    names = {}
    features = list(vectors(vector))
    for layer,ident,attrs,points in features:
        kind = attrs.get('class','')
        if layer=='transportation_name':
            for p in points:
                names[p,kind] = attrs.get('name',attrs.get('ref',''))
        if layer=='transportation' and kind in WIDTHS and attrs.get('brunnel')!='tunnel':
            width = WIDTHS[kind]
            if attrs.get('ramp'):
                width = 5
            for a,b in zip(points,points[1:]):
                edge = clip(a,b)
                if edge:
                    obs = evidence(photo,*edge,width,span) if photo else {}
                    roads.append([*edge,width,kind,a,obs,attrs.get('oneway',0)])
        if len(points)<3:
            continue
        if layer in ('landcover','water','landuse'):
            stripes = lot_stripes(photo,points,span) if photo and kind=='parking' else []
            cover.append(['water' if layer=='water' else kind,points,stripes])
        if layer=='building' and len(points)<=256:
            x,y = (sum(c)/len(points) for c in zip(*points))
            if not (0<=x<1 and 0<=y<1):
                continue
            h = attrs.get('render_height',0)
            if not 0<h<=800:
                continue
            tint = roof(photo,points) if photo else None
            ridge = roof_shape(photo,points) if tint else -1
            buildings.append([points,h,ident%997,tint,ridge])
    for road in roads:
        road[4] = names.get((road[4],road[3]),'')
    if not (roads or buildings or cover):
        raise ValueError('No verified vector coverage')
    # Rasterise mapped uses only for material selection, never for collision.
    from PIL import ImageDraw
    uses = Image.new('L',(512,512))
    draw = ImageDraw.Draw(uses)
    classes = ['residential','commercial','industrial','retail','school']
    for kind,points,_ in cover:
        if kind in classes:
            draw.polygon([(int(x*512),int(y*512)) for x,y in points],fill=1+classes.index(kind))
    for item in buildings:
        center = tuple(int(sum(c)/len(item[0])*512) for c in zip(*item[0]))
        item.append(uses.getpixel(center))
    scene = dict(roads=roads,buildings=buildings,cover=cover, inferred=['facade','lane_width','storeys','furniture'])
    add_land(scene,features,span)
    return add_underpasses(scene,features,span)


def run(src,x,y,photos,version):
    start = time.monotonic()
    if not version:
        meta = json.loads(src.fetch('planet',PLANET,100000))
        if meta['maxzoom']!='14' and meta['maxzoom']!=14:
            raise ValueError('Unknown vector coverage')
        if not all(s in meta['attribution'] for s in ('OpenFreeMap','OpenMapTiles','OpenStreetMap')):
            raise ValueError('Unknown attribution')
        version = meta['tiles'][0].split('/')[-4]
        if meta['tiles'][0]!=PLANET+'/'+version+'/{z}/{x}/{y}.pbf':
            raise ValueError('Unknown vector provider')
    if not version.replace('_','').isalnum() or len(version)>40:
        raise ValueError('Unknown vector revision')
    vector = src.fetch('vectors',f'{PLANET}/{version}/14/{x}/{y}.pbf',6000000)
    heights = elevation(src,x,y)
    photo,year,reason = None,0,'disabled'
    if photos:
        try:
            photo,year = aerial(src,x,y)
            reason = ''
        except Exception as e:
            reason = str(e)[:100]
    acquired = time.monotonic()
    result = generate(vector,photo,SPAN/math.cosh(math.pi*(1-2*(y+.5)/N)))
    result.update(x=x,y=y,version=version,heights=heights,year=year,fallback=reason,
                  inputs=src.inputs,acquire=acquired-start,build=time.monotonic()-acquired)
    return result


if __name__ == '__main__':
    root, x, y, photos, version, limit, memory = sys.argv[1:]
    src = Source(Path(root),int(limit))
    resource.setrlimit(resource.RLIMIT_DATA,(int(memory),int(memory)))
    try:
        legacy = src.root/'legacy.json'
        if legacy.is_file():
            scene = json.loads(legacy.read_text())
            if scene['x']!=int(x) or scene['y']!=int(y) or (version and scene['version']!=version):
                raise ValueError('Mismatched cached tile')
            span = SPAN/math.cosh(math.pi*(1-2*(int(y)+.5)/N))
            result = enrich((src.root/'vectors').read_bytes(),scene,span)
        else:
            result = run(src,int(x),int(y),int(photos),version)
        (src.root/'scene').write_text(json.dumps(result,separators=(',',':'),allow_nan=False))
        status = {}
    except Exception as exc:
        status = {'error':str(exc)[:120] or type(exc).__name__}
    status.update(used=src.used,attempts=src.attempts)
    (src.root/'status').write_text(json.dumps(status))
