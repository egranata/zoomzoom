"""Turn the Seattle complete-ways extract into reproducible city chunks."""
from collections import defaultdict
import gzip
import json
from pathlib import Path
from hashlib import sha256
import math
import pickle
import struct
import xml.etree.ElementTree as ET

from PIL import Image, ImageDraw
from .bitterroot import AUTO, Projection, street, tags
from .pack_drive import ROOT, blocked_trees, encode
from .regions import lookup
import shapefile

CACHE = ROOT.parents[1]/'.deps/geo'
OUT = ROOT/'seattle'
P = Projection(-122.336,47.623)
BOUNDS = -9600,-14400,14400,17600
SPAN = 1000
# Mercer bores are modeled only for these reviewed centerlines. Other
# tunnel interiors still need clearance and portal checks before activation.
BORES = {'22768206':'7','22768212':'9'}
GUIDES = {'22768205':'14','393047829':'5','402084479':'2','1483717350':'2'}



def read():
    coords, signals, trees, roads, parks, buildings, lots = {},set(),[],[],[],[],[]
    portals = set()
    for _,obj in ET.iterparse(CACHE/'seattle.osm'):
        if obj.tag not in ('node','way','relation'):
            continue
        key = obj.get('id')
        t = tags(obj)
        if obj.tag == 'node':
            p = P.local(float(obj.get('lon')),float(obj.get('lat')))
            coords[key] = p
            if t.get('highway') == 'traffic_signals':
                signals.add(key)
            if t.get('natural') == 'tree':
                trees.append(p)
        elif obj.tag == 'way':
            refs = [n.get('ref') for n in obj.findall('nd')]
            if key in BORES or key in GUIDES:
                if obj.get('version')!=(BORES|GUIDES)[key]:
                    raise ValueError('Review changed Mercer alignment '+key)
            if key in ('1456184508','1456184509') and t.get('access')=='no':
                continue
            if key not in BORES and len(refs)>1 and t.get('highway') in AUTO and t.get('tunnel')=='yes':
                portals.update((refs[0],refs[-1]))
            if len(refs)>1 and t.get('highway') in AUTO and t.get('area')!='yes' and (t.get('tunnel','no')=='no' or key in BORES):
                try:
                    road = street(obj,refs,coords)
                    if not road['lanes']:
                        raise ValueError
                except ValueError:
                    for tag in obj.findall('tag'):
                        if tag.get('k').startswith('lanes'):
                            obj.remove(tag)
                    road = street(obj,refs,coords)
                if key in BORES:
                    road['bore'] = True
                if key in GUIDES:
                    road['guide'] = True
                roads.append(road)
            elif len(refs)>3 and refs[0]==refs[-1]:
                pts = [coords[n] for n in refs[:-1]]
                if t.get('building') and t['building']!='no':
                    h, source = (4.2 if t['building'] in ('house','shed','garage') else 7), 'estimate'
                    for field,factor in [('height',1),('building:levels',3.4)]:
                        try:
                            value = float(t.get(field,'').removesuffix('m'))*factor
                            if 2<value<350:
                                h,source = round(value,2),field
                                break
                        except ValueError:
                            continue
                    buildings.append(dict(id=key,version=obj.get('version'),points=pts,height=h,
                                          evidence=source,tags={k:t[k] for k in ('name','building') if k in t}))
                elif t.get('amenity')=='parking':
                    lots.append(dict(id=key,points=pts))
                elif t.get('leisure')=='park':
                    parks.append(pts)
        obj.clear()
    for road in roads:
        if road['tags']['highway']=='motorway' and road['nodes'][-1] in portals:
            road['portal'] = True
    print(len(roads), len(buildings),len(trees))
    with (CACHE/'city.pickle').open('wb') as f:
        pickle.dump((signals,trees,roads,parks,buildings,lots),f)


def key(x,z):
    return f'{int(x//SPAN)}_{int(z//SPAN)}'


def spawn(road,a,b,offset):
    ax,az = a
    dx,dz = (v/math.dist(a,b) for v in (b[0]-ax,b[1]-az))
    return dict(road=road,name=road,direction=[dx,dz],
                point=[(ax+b[0])/2-dz*offset,(az+b[1])/2+dx*offset])


def terrain():
    image = Image.open(CACHE/'n48w123.tif')
    dx,dy,_ = image.tag_v2[33550]
    left,top = image.tag_v2[33922][3:5]
    pixels = image.load()
    x0,z0,x1,z1 = BOUNDS
    data = bytearray(struct.pack('<4s5i',b'DEM1',*BOUNDS,40))
    for z in range(z0,z1+1,40):
        for x in range(x0,x1+1,40):
            lon,lat = P.geographic(x,z)
            i,j = int((lon-left)/dx), int((top-lat)/dy)
            h = sum(pixels[i+a,j+b] for a in (-1,0,1) for b in (-1,0,1))/9
            assert -50<h<600, (x,z,h)
            # The coarse raster samples the hillside above the tunnels.
            # Fit the lower ramp floor and taper back into the mapped slope.
            if 280<x<1100 and -1100<z<840:
                bend = max(0,-z-400)
                east = 640 + min(320,bend*bend*.0012)
                west = 280 + min(180,bend*.18)
                w = max(0,min(1,(x-west)/160,(east+140-x)/140,
                              (z+1100)/260,(840-z)/320))
                floor = 24+.045*(min(x,520)-400)+.024*(z+260)
                h += (floor-h)*w*w*(3-2*w)
            data.extend(struct.pack('<H',round((500+h)*20)))
    # Remove isolated DEM ridges along the steep downtown part of Fifth.
    # Smooth the triangular grid itself so wheels and terrain agree at seams.
    original = bytes(data)
    stride = (x1-x0)//40+1
    for z in range(1360,2600,40):
        for x in range(-160,1000,40):
            distance = abs(x-314.2-(z-1829.594)*.61)
            weight = min(1,(200-distance)/110,(z-1360)/160,(2600-z)/160)
            if weight<=0:
                continue
            index = 24+2*((z-z0)//40*stride+(x-x0)//40)
            def sample(i,j):
                return struct.unpack_from('<H',original,index+2*(j*stride+i))[0]
            kernel = [1,4,6,4,1]
            avg = sum(a*b*sample(i-2,j-2) for i,a in enumerate(kernel)
                      for j,b in enumerate(kernel))/256
            struct.pack_into('<H',data,index,round(sample(0,0)*(1-weight)+avg*weight))
    (OUT/'terrain.bin').write_bytes(data)
    return sha256(data).hexdigest()


def cover(parks,roads):
    mask = Image.new('RGB',(3000,4000))
    draw = ImageDraw.Draw(mask)
    def xy(p):
        return (round((p[0]+9600)/8),round((p[1]+14400)/8))
    for park in parks:
        draw.polygon(list(map(xy,park)),(255,0,0))
    for shape in shapefile.Reader(str(CACHE/'water.zip')).iterShapes():
        points = [xy(P.local(*p)) for p in shape.points]
        for a,b in zip(shape.parts,list(shape.parts[1:])+[len(points)]):
            ring = points[a:b]
            outer = sum(x*v-u*z for (x,z),(u,v) in zip(ring,ring[1:]))>0
            draw.polygon(ring,(0,0,255) if outer else (0,0,0))
    mask.save(ROOT.parent/'art/seattle_cover.png')
    view = Image.new('RGB',(1560,1440),'#112c36')
    draw = ImageDraw.Draw(view)
    view.paste('#184c62',(0,0,1560,1440),mask.getchannel('B').crop((225,900,2175,2700)).resize(view.size))
    for major in (False,True):
        for r in roads:
            if (r['tags']['highway'] in ('motorway','trunk')) != major or r['tags']['highway']=='service':
                continue
            draw.line([(780+x*.1,720+z*.1) for x,z in r['points']], '#80f1c0' if major else '#567883',4 if major else 1)
    view.save(ROOT.parent/'art/seattle.png')


def profiles(roads):
    # A shared node has one lift, even where OSM changes the layer number.
    # Propagate ramp grades by road distance, never in a radius across streets.
    import heapq
    links = defaultdict(list)
    lift = defaultdict(float)
    for r in roads:
        ns = r['nodes']
        if r['tags'].get('bridge','no')!='no':
            level = r['tags'].get('layer','1')
            minimum = 5.65*max(1,int(level) if level.isdigit() else 1)
            # Lower the short exit overpass so its shoulder meets the
            # adjacent westbound lane before the two centerlines converge.
            if r["id"]=="22768210":
                minimum = 5.1
            r['clearance'] = minimum
            for n in ns:
                lift[n] = max(minimum,lift[n])
        # Two overlying I-5 decks above the Mercer bores. Eastlake
        # and Lakeview cross over the western portals at street level.
        if r['id'] in ('402084473','4755256','107327846','533094634',
                       '1372589694','332357213','51475824'):
            level = 2 if r['id']=='402084473' else 1
            r['clearance'] = level*5.65
            for n in ns:
                lift[n] = max(r['clearance'],lift[n])
        for a,b,p,q in zip(ns,ns[1:],r['points'],r['points'][1:]):
            drop = math.dist(p,q)*.085
            links[a].append((b,drop))
            links[b].append((a,drop))
    todo = [(-h,n) for n,h in lift.items()]
    heapq.heapify(todo)
    while todo:
        cost,n = heapq.heappop(todo)
        if -cost<lift[n]:
            continue
        for b,drop in links[n]:
            if -cost-drop>lift[b]:
                lift[b] = -cost-drop
                heapq.heappush(todo,(-lift[b],b))
    for r in roads:
        heights = [round(lift[n],3) for n in r['nodes']]
        if any(heights):
            r['lift'] = heights


def street_trees(trees, buildings, roads):
    """Infer planted verges on the reviewed streets, leaving all junctions open."""
    occupied = Image.new('1',(2100,3000))
    pen = ImageDraw.Draw(occupied)
    for b in buildings:
        x,z = b['points'][0]
        if -1800<x<900 and -900<z<2700:
            pts = [(x+1500,z+600) for x,z in b['points']]
            pen.polygon(pts,1)
            pen.line(pts+[pts[0]],1,width=5)
    def reserve(x,z):
        pen.ellipse((x+1491,z+591,x+1509,z+609),1)
    for x,z in trees:
        reserve(x,z)
    corridors = {'Mercer Street','Westlake Avenue North','Fairview Avenue North',
                 'Denny Way','Republican Street','5th Avenue North','Alaskan Way',
                 'Terry Avenue North','Harrison Street','Thomas Street','John Street'}
    for r in roads:
        if r['name'] not in corridors or r.get('clearance'):
            continue
        for (x,z),(u,v) in zip(r['points'],r['points'][1:]):
            length = math.hypot(u-x,v-z)
            if length<28:
                continue
            for side in (-1,1):
                shift = (r['width']/2+2.7)*side/length
                for station in range(14 if side==1 else 19,int(length)-10,19):
                    a = round(x+(u-x)*station/length-(v-z)*shift,2)
                    b = round(z+(v-z)*station/length+(u-x)*shift,2)
                    if not (-1110<a<340 and -295<b<545 or
                            r['name']=='Alaskan Way' and 1450<b<2150 and a>-650):
                        continue
                    if not occupied.getpixel((round(a+1500),round(b+600))):
                        trees.append([a,b])
                        reserve(a,b)


def bake():
    OUT.mkdir(exist_ok=True)
    signals,trees,roads,parks,buildings,lots = pickle.load(open(CACHE/'city.pickle','rb'))
    # Include the city and its eastern approach, with a source buffer on all sides.
    cells = [(x,z) for x in range(-32,52) for z in range(-50,58)]
    tiles = {(x,z):dict(x=x,z=z,trees=[],parking=[],buildings=[]) for x,z in cells}
    packs = {key(x*250,z*250):dict(tiles=[],roads=[],junctions=[]) for x,z in cells}
    for (x,z),tile in tiles.items():
        packs[key(x*250,z*250)]['tiles'].append(tile)
    starts = [('6435402',353.217,True,1.75),('885733670',-645.339,True,3.5),
              ('173554614',1411.435,False,0),('465797046',3698.68,False,1.75),
              ('331765682',-172.812,False,0),
              ('1168929305',-16.922,False,1.75),('1166041039',1746.696,True,1.75)]
    spawns = []
    for way,z,reverse,offset in starts:
        r = next(r for r in roads if r['id']==way)
        i = next(i for i,p in enumerate(r['points']) if p[1]==z)
        a,b = r['points'][i:i+2]
        spawns.append(spawn(way,b if reverse else a,a if reverse else b,offset))
    profiles(roads)
    lights = {}
    for road in roads:
        owners = set()
        for n,p in zip(road['nodes'],road['points']):
            if n in signals:
                lights.setdefault(n,dict(id=n,signal=True,point=p,roads=[]))['roads'].append(road['id'])
        for a,b in zip(road['points'],road['points'][1:]):
            for i in range(int(min(a[0],b[0])//SPAN),int(max(a[0],b[0])//SPAN)+1):
                for j in range(int(min(a[1],b[1])//SPAN),int(max(a[1],b[1])//SPAN)+1):
                    owners.add(f'{i}_{j}')
        for name in owners:
            if name in packs:
                packs[name]['roads'].append(road)
    for j in lights.values():
        k = key(*j['point'])
        if k in packs:
            packs[k]['junctions'].append(j)
    # Place trees only in clear, green right-of-way clusters in the
    # aerial photo, away from pavement, roofs and existing mapped trees.
    photo = Image.open(ROOT.parent/'art/slu.jpg')
    mask = Image.new('1',(720,800))
    pen = ImageDraw.Draw(mask)
    for b in buildings:
        if -900<b['points'][0][1]<500:
            pen.polygon([(x,z+600) for x,z in b['points']],1)
    for x,z in trees:
        pen.ellipse((x-6,z+594,x+6,z+606),1)
    for r in roads:
        if any(0<x<850 and -650<z<300 for x,z in r['points']):
            pen.line([(x,z+600) for x,z in r['points']],1,width=round(r['width']+11))
    for x in range(160,660,8):
        for z in range(-540,120,8):
            if mask.getpixel((x,z+600)):
                continue
            rgb = [photo.getpixel((round((x+1500+i)*1.024),round((z+1700+j)*1.024)))
                   for i in (-2,0,2) for j in (-2,0,2)]
            if sum(g>r*1.12 and g>b*1.12 and 35<g<150 for r,g,b in rgb)>=7:
                trees.append([x,z])
    street_trees(trees, buildings, roads)
    blocked = set(blocked_trees(dict(trees=trees),roads))
    for x,z in trees:
        cell = x//250,z//250
        if cell in tiles and (x,z) not in blocked:
            tiles[cell]['trees'].append([x,z])
    buildings.extend(json.loads(Path(__file__).with_name("seattle_parts.json").read_text()))
    heroes = {'25985380':('22','armory'),'49747361':('11','boats')}
    for kind,items in [('buildings',buildings),('parking',lots)]:
        for item in items:
            cell = tuple((sum(axis)/len(axis))//250 for axis in zip(*item['points']))
            if item['id'] in heroes:
                version,model = heroes.pop(item['id'])
                if item['version']!=version or any(lookup(*P.geographic(*p)[::-1])!='south_lake_union' for p in item['points']):
                    raise ValueError(item)
                item['model'] = model
                print(model,item['points'][:12],flush=True)
            if cell in tiles:
                tiles[cell][kind].append(item)
    assert not heroes
    origin = dict(id='seattle',lon=P.lon,lat=P.lat,east_per_degree=P.x,north_per_degree=P.z)
    meta = dict(origin=origin,terrain=terrain(),cells=cells,span=SPAN,bands={},spawns=spawns)
    cover(parks,roads)
    meta['portals'] = [r['points'][-2:] for r in roads if r.get('portal')]
    for name,pack in packs.items():
        raw = encode(pack)
        blob = gzip.compress(raw,compresslevel=6,mtime=0)
        meta['bands'][name] = dict(sha=sha256(blob).hexdigest(),size=len(blob),raw_size=len(raw))
        (OUT/(name+'.bin')).write_bytes(blob)
    blob = encode(meta)
    (OUT/'catalog.json').write_bytes(blob)
    (OUT/'catalog.sha256').write_text(sha256(blob).hexdigest())
    print(spawns)


if __name__=='__main__':
    read()
    bake()
    from . import lids, edges
    lids.apply(OUT)
    edges.apply(OUT)
