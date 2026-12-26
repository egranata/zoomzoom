"""Build an offline valley height field using USGS one-arc-second 3DEP GeoTIFFs."""
import hashlib
import json
import math
from pathlib import Path
from urllib.request import urlretrieve
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
CACHE = ROOT / '.deps/geo'
LAT, LON = 46.8365919, -114.0394796


def corridor(data, height, base, grade):
    """40 m collision grid plus a graded, lower density horizon mesh.

    Fit elevations from road-aligned DEM samples near pavement. This avoids
    pulling canyon walls into the highway. Return to the full terrain outside
    the road corridor and retain the original reference junction's fitted grade.
    """
    spacing = 40
    left, top, right, bottom = -8000, -13600, 10800, 12800

    def axis(lo, hi):
        before, after = [], []
        for i in range(1, 99):
            gap = 80*i + 3*i*i
            if lo-gap >= -17500:
                before.append(lo-gap)
            if hi+gap <= 17500:
                after.append(hi+gap)
        return [*reversed(before), *range(lo, hi+1, spacing), *after]

    xs, zs = axis(left, right), axis(top, bottom)
    x0, z0 = xs.index(left), zs.index(top)
    grades = {}
    for road in data["roads"]:
        weight = 5 if road["tags"]["highway"] == "trunk" else 1
        for a,b in zip(road["points"],road["points"][1:]):
            length = math.dist(a,b)
            count = max(1, math.ceil(length / 24))
            for k in range(count):
                t = (k+.5)/count
                x,z = (r*(1-t)+s*t for r,s in zip(a,b))
                if not (left < x < right and top < z < bottom):
                    continue
                y = height(x,z)-base
                cx, cz = round((x-left)/spacing)+x0, round((z-top)/spacing)+z0
                for j in range(cz-5,cz+6):
                    for i in range(cx-5,cx+6):
                        dist = (x-xs[i])**2+(z-zs[j])**2
                        if dist > 200**2:
                            continue
                        w = math.exp(-dist/(2*55**2))*weight*length/count
                        sample = grades.setdefault((i,j),[0.,0.,math.inf])
                        sample[0] += w*y
                        sample[1] += w
                        sample[2] = min(sample[2],dist)

    def smooth(v):
        u = max(0,min(1,v))
        return u*u*(3-2*u)

    # Carve shallow channels at 3DEP grid resolution under mapped river spans.
    channels = {}
    for river in data.get('rivers', []):
        half = max(34, river['width']*.5)
        for a,b in zip(river['points'],river['points'][1:]):
            steps = max(1, math.ceil(math.dist(a,b)/10))
            for k in range(steps+1):
                x,z = (r+(s-r)*k/steps for r,s in zip(a,b))
                cx,cz = round((x-left)/spacing)+x0, round((z-top)/spacing)+z0
                radius = math.ceil(half/spacing)
                for j in range(max(0,cz-radius),min(len(zs),cz+radius+1)):
                    for i in range(max(0,cx-radius),min(len(xs),cx+radius+1)):
                        w = smooth(1-math.hypot(xs[i]-x,zs[j]-z)/half)
                        channels[i,j] = max(channels.get((i,j),0),2*w)

    def fitted(i,j):
        x,z = xs[i],zs[j]
        h = height(x,z)-base
        if (i,j) in grades:
            accum,weight,dist = grades[i,j]
            h += (accum/weight-h)*smooth((200-math.sqrt(dist))/130)
        plane = x*grade[0]+z*grade[1]
        return round(plane+(h-channels.get((i,j),0)-plane)*smooth((max(abs(x),abs(z))-760)/480),4)

    return dict(xs=xs, zs=zs, x0=x0, z0=z0, spacing=spacing, bounds=[left,top,right,bottom],
                heights=[[fitted(i,j) for i in range(len(xs))] for j in range(len(zs))])


def main():
    CACHE.mkdir(parents=True, exist_ok=True)
    images, sources = {}, {}
    for key in ('n47w114','n47w115'):
        path = CACHE / (key+'.tif')
        url = f'https://prd-tnm.s3.amazonaws.com/StagedProducts/Elevation/1/TIFF/current/{key}/USGS_1_{key}.tif'
        if not path.exists():
            temp = path.with_suffix('.tmp')
            urlretrieve(url,temp)
            Image.open(temp).load()
            temp.replace(path)
        with path.open('rb') as f:
            sources[url] = hashlib.file_digest(f, 'sha256').hexdigest()
        images[key] = Image.open(path)

    def height(x,z):
        lon,lat = LON+x/76290, LAT-z/111160
        im = images['n47w114' if lon>=-114 else 'n47w115']
        sx,sy,_ = im.tag_v2[33550]
        west,north = im.tag_v2[33922][3:5]
        u,v = (lon-west)/sx-.5,(north-lat)/sy-.5
        assert 0<=u<im.width-1 and 0<=v<im.height-1
        h = sum(im.getpixel((int(u)+i,int(v)+j)) * abs(1-i-u%1)*abs(1-j-v%1)
                for i in range(2) for j in range(2))
        assert 850 < h < 3500
        return h

    # Fit a single low grade through the small neighborhood. This also avoids
    # treating buildings and noisy raster samples as road-surface bumps.
    samples = [(x,z,height(x,z)) for x in range(-500,501,50) for z in range(-500,501,50)]
    grade = [sum(p[i]*p[2] for p in samples)/sum(p[i]**2 for p in samples) for i in (0,1)]
    base = height(0,0)
    axis = [0]+[round(700+90*i+1.55*i*i) for i in range(80)]
    axis = [-n for n in reversed(axis[1:])]+axis
    def y(x,z):
        plane = x*grade[0]+z*grade[1]
        w = min(1,max(0,(max(abs(x),abs(z))-700)/500))
        return round(plane*(1-w)+w*(height(x,z)-base),3)
    obj = dict(axis=axis,grade=grade,base=base,sources=sources,
               heights=[[y(x,z) for x in axis] for z in axis])
    map_path = ROOT/'game/city.json'
    if map_path.exists():
        obj['corridor'] = corridor(json.loads(map_path.read_text()),height,base,grade)
    print(base,grade,min(map(min,obj['heights'])),max(map(max,obj['heights'])))
    (ROOT/'game/valley.json').write_text(json.dumps(obj,separators=(',',':'))+'\n')


if __name__ == '__main__':
    main()
