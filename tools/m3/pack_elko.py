"""Build the Elko grid, its height raster and overview in the same projection."""
import json
from hashlib import sha256
from PIL import Image, ImageDraw
from .pack_drive import encode, ROOT, SPAN
from .terrain import dem, fitted, write_dem

INPUT = ROOT.parents[1] / '.deps/geo/elko/elko.json'
OUT = ROOT / 'elko'
BOUNDS = -35200, -32000, 35200, 32000


def key(x,z):
    return f'{int(x//SPAN)}_{int(z//SPAN)}'


def bake(data, out):
    cells=data['coverage']['cells']
    tiles={key(x*250,z*250) for x,z in cells}
    packs={k:dict(roads=[],junctions=[],tiles=[]) for k in sorted(tiles)}
    for road in data['roads']:
        # A whole way can touch several chunks. Shared IDs keep a single live mesh.
        owners=set()
        for a,b in zip(road['points'],road['points'][1:]):
            for x in range(int(min(a[0],b[0])//SPAN),int(max(a[0],b[0])//SPAN)+1):
                for z in range(int(min(a[1],b[1])//SPAN),int(max(a[1],b[1])//SPAN)+1):
                    owners.add(f'{x}_{z}')
        for owner in owners & tiles:
            packs[owner]['roads'].append(road)
    for junction in data['junctions']:
        owner=key(*junction['point'])
        if owner in packs:
            packs[owner]['junctions'].append(junction)
    for t in data['tiles']:
        owner=key(t['x']*250,t['z']*250)
        if owner not in packs:
            continue
        tile=dict(x=t['x'],z=t['z'])
        for kind in ('trees','buildings','parking'):
            tile[kind]=[data[kind][i] for i in t[kind]]
        if any(tile[k] for k in ('trees','buildings','parking')):
            packs[owner]['tiles'].append(tile)
    existing={(t['x'],t['z']) for pack in packs.values() for t in pack['tiles']}
    for x,z in cells:
        if (x,z) not in existing:
            packs[key(x*250,z*250)]['tiles'].append(dict(x=x,z=z,trees=[],parking=[],buildings=[]))
    catalog=dict(origin=data['origin'],cells=cells,spawns=data['spawns'],span=SPAN,bands={},
                 terrain=sha256((out/'terrain.bin').read_bytes()).hexdigest())
    for name,pack in packs.items():
        blob=encode(pack)
        (out/(name+'.bin')).write_bytes(blob)
        catalog['bands'][name]=dict(sha=sha256(blob).hexdigest(),size=len(blob))
    content=encode(catalog)
    (out/'catalog.json').write_bytes(content)
    (out/'catalog.sha256').write_text(sha256(content).hexdigest())
    print(len(packs),'chunks',sum(i['size'] for i in catalog['bands'].values()),'bytes')


def cover(data):
    # Per-channel masks store vegetation, exposed stone and surface water.
    mask=Image.new("RGB",(4608,3840))
    draw=ImageDraw.Draw(mask)
    def pixels(feature):
        return [(round(x/10+2304),round(z/10+1920)) for x,z in feature['points']]
    for feature in sorted(data['landcover'],key=lambda f:f['kind']=='water'):
        kind=feature['kind']
        color=(255,0,0) if kind in ('wood','forest','wetland') else (135,0,0)
        if kind in ('bare_rock','scree'):
            color=(0,255,0)
        if kind=='water':
            color=(0,0,255)
        draw.polygon(pixels(feature),color)
    for line in data['rivers']:
        draw.line(pixels(line),(210,0,0),width=6)
    for line in data['rivers']:
        draw.line(pixels(line),(0,0,255),width=max(1,round(line['width']/10)))
    mask.save(ROOT.parent/'art/elko_cover.png')


def overview(data):
    scale=.015
    layers=[[],[],[],[]]
    for way in data['roads']:
        kind=way['tags']['highway']
        index=3 if kind=='motorway' else 2 if kind in ('primary','motorway_link','trunk') else 1 if kind in ('secondary','tertiary') else 0
        layers[index].append('M'+' '.join(f'{390+x*scale:.1f},{360+z*scale:.1f}' for x,z in way['points']))
    with (ROOT.parent/'art/elko.svg').open('w') as f:
        print('<svg xmlns="http://www.w3.org/2000/svg" width="1560" height="1440" viewBox="0 0 780 720"><rect width="780" height="720" fill="#112c36"/>',file=f)
        for i in range(16):
            print(f'<path d="M{i*60+30} 0v720M0 {i*60}h780" stroke="#183742"/>',file=f)
        print('<circle cx="390" cy="360" r="241.4" fill="#16343d" stroke="#326363"/>',file=f)
        for index,color,width in [(0,'#3c5862',.65),(1,'#689190',1),(2,'#91b2b5',1.45),(3,'#224c56',10),(3,'#80f1c0',3)]:
            path=''.join(layers[index])
            print(f'<path d="{path}" stroke="{color}" stroke-width="{width}" stroke-linecap="round" fill="none"/>',file=f)
        print('<path d="M38 659v6h120.7v-6" stroke="#adc4cc" stroke-width="2" fill="none"/></svg>',file=f)


def build():
    OUT.mkdir(exist_ok=True)
    data=json.loads(INPUT.read_bytes())
    sample=dem(data['origin'],1550,41,116)
    write_dem(OUT/'terrain.bin',BOUNDS,sample,fitted(data['roads'],sample),blend_end=130)
    bake(data,OUT)
    overview(data)
    cover(data)


if __name__=='__main__':
    build()
