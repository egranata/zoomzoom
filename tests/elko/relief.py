"""Compare distant terrain posts to 3DEP and tabulate the I-80 approaches."""
import json
import math
from pathlib import Path
from statistics import median
import struct
import sys
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
CACHE = Path(sys.argv[1]) if len(sys.argv)>1 else ROOT/'.deps/geo'
data = json.loads((ROOT/'.deps/geo/elko/elko.json').read_bytes())
roads = {r['id']:r for r in data['roads']}
grid = (ROOT/'game/m3/elko/terrain.bin').read_bytes()
left,top,right,bottom,step = struct.unpack_from('<5i',grid,4)
assert step==40
images = {}


def elevations(x,z):
    assert left<=x<=right and top<=z<=bottom
    pos = (z-top)//step*((right-left)//step+1)+(x-left)//step
    stored = struct.unpack_from('<H',grid,24+2*pos)[0]/20+1050
    origin = data['origin']
    lon = origin['lon']+x/origin['east_per_degree']
    lat = origin['lat']-z/origin['north_per_degree']
    name = f'n{math.ceil(lat)}w{-math.floor(lon)}.tif'
    if name not in images:
        images[name] = Image.open(CACHE/name)
    dem = images[name]
    west,north = dem.tag_v2[33922][3:5]
    dx,dy = dem.tag_v2[33550][:2]
    # Interpolate pixel centers at the same coordinate as the grid post.
    u,v = (lon-west)/dx-.5,(north-lat)/dy-.5
    raw = sum(dem.getpixel((i,j))*(1-abs(i-u))*(1-abs(j-v))
              for i in (math.floor(u),math.ceil(u)) for j in (math.floor(v),math.ceil(v)))
    return raw,stored


for direction in ('route','west'):
    path = data[direction]
    lengths = [0.]
    for a,b in zip(path,path[1:]):
        lengths.append(lengths[-1]+math.dist(a,b))
    print(direction,'km from chart endpoint, exit, destination')
    ramps = {r['nodes'][0]:r['tags'] for r in roads.values()
             if r['tags']['highway']=='motorway_link' and 'junction:ref' in r['tags']}
    for distance,node in zip(lengths,data[direction+'_nodes']):
        if node in ramps:
            print(round(distance/1000,2),ramps[node]['junction:ref'],ramps[node]['destination'])
    print('bridge ways',sum('bridge' in roads[k]['tags'] for k in data[direction+'_roads']))
east,west = (set(data[k+'_nodes']) for k in ('route','west'))
print('ways directly touching both',[(r['id'],r['tags']['highway']) for r in roads.values()
                                     if east.intersection(r['nodes']) and west.intersection(r['nodes'])])

# Sample coarse mesh posts on radial transects at the four menu views.
errors = []
worst = (0,0,0)
for spawn in data['spawns']:
    peaks = []
    for degrees in range(0,360,10):
        angle = math.radians(degrees)
        profile = []
        for radius in range(2000,14001,160):
            x = round((spawn['point'][0]+radius*math.sin(angle))/160)*160
            z = round((spawn['point'][1]-radius*math.cos(angle))/160)*160
            raw,stored = elevations(x,z)
            profile.append((raw,stored))
            errors.append(abs(raw-stored))
            worst = max(worst,(errors[-1],x,z))
        peaks.append((max(a for a,b in profile),max(b for a,b in profile),degrees))
    print(spawn['name'],'highest sampled ridge (3DEP m, grid m, bearing)',max(peaks))
print('posts',len(errors),'median / p95 / max m',median(errors),sorted(errors)[int(len(errors)*.95)],max(errors))
print("worst",worst)
assert sorted(errors)[int(len(errors)*.95)]<5
