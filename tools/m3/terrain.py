"""Fit USGS 3DEP elevations to streamed US 93 roads and join the original city."""
from array import array
from hashlib import file_digest
import json
import math
from pathlib import Path
import struct
import sys
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
GAME = ROOT/'game'
BOUNDS = -28800, -112000, 25600, 83200
STEP = 40


def dem(origin, base, north_edge=47, west_edge=114):
    images = {}
    for north in (north_edge,north_edge+1):
        for west in (west_edge,west_edge+1):
            path = ROOT/'.deps/geo'/f'n{north}w{west}.tif'
            with path.open('rb') as fp:
                print(path.name,file_digest(fp,'sha256').hexdigest(),flush=True)
            image=Image.open(path)
            sx,sy,_=image.tag_v2[33550]
            lon,lat=image.tag_v2[33922][3:5]
            images[north,west]=(image.load(),lon,lat,sx,sy)

    def sample(x,z):
        lon=origin['lon']+x/origin['east_per_degree']
        lat=origin['lat']-z/origin['north_per_degree']
        pixels,left,top,dx,dz=images[math.floor(lat)+1,math.ceil(-lon)]
        u,v=(lon-left)/dx-.5,(top-lat)/dz-.5
        i,j=int(u),int(v)
        u,v=u-i,v-j
        h=((1-u)*pixels[i,j]+u*pixels[i+1,j])*(1-v)+((1-u)*pixels[i,j+1]+u*pixels[i+1,j+1])*v
        if not 600<h<3600:
            raise ValueError((x,z,h))
        return h-base
    return sample


def fitted(roads,sample):
    # Carry the M2 55 m Gaussian fit along roads to soften raster cuts.
    grades={}
    for road in roads:
        weight=5 if road['tags']['highway'] in ('motorway','trunk','primary') else 1
        for a,b in zip(road['points'],road['points'][1:]):
            length=math.dist(a,b)
            if length<=0:
                continue
            count=math.ceil(length/24)
            for k in range(count):
                t=(k+.5)/count
                x,z=(r*(1-t)+s*t for r,s in zip(a,b))
                h=sample(x,z)
                cx,cz=round(x/STEP)*STEP,round(z/STEP)*STEP
                for xx in range(cx-200,cx+201,STEP):
                    for zz in range(cz-200,cz+201,STEP):
                        d=(xx-x)**2+(zz-z)**2
                        if d>200**2:
                            continue
                        w=math.exp(-d/(2*55**2))*weight*length/count
                        acc=grades.setdefault((xx,zz),[0.,0.,math.inf])
                        acc[0]+=w*h
                        acc[1]+=w
                        acc[2]=min(acc[2],d)
    return grades


def main():
    valley=json.loads((GAME/'valley.json').read_bytes())
    regions=[json.loads((GAME/'m3'/(name+'.json')).read_bytes()) for name in ('bitterroot','mission')]
    sample=dem(regions[0]['origin'],valley['base'])
    grades=fitted([r for data in regions for r in data['roads']],sample)
    write_dem(GAME/'m3/terrain.bin',BOUNDS,sample,grades,valley['corridor'])


def write_dem(output,bounds,sample,grades,grid=None,*,blend_end=200):
    if not grid:
        grid=dict(bounds=(1,1,0,0),spacing=STEP)
    left,top,right,bottom=grid['bounds']
    assert STEP==grid['spacing']
    heights=array('H')
    x0,z0,x1,z1=bounds
    for z in range(z0,z1+1,STEP):
        for x in range(x0,x1+1,STEP):
            if left<=x<=right and top<=z<=bottom:
                h=grid['heights'][(z-top)//STEP+grid['z0']][(x-left)//STEP+grid['x0']]
            else:
                h=sample(x,z)
                if (x,z) in grades:
                    total,weight,dist=grades[x,z]
                    # Keep the full 70 m collision corridor. Fade out beyond
                    # it before the fitted grade can flatten distant slopes.
                    t=max(0.,min(1.,(blend_end-math.sqrt(dist))/(blend_end-70)))
                    h+=(total/weight-h)*t*t*(3-2*t)
            heights.append(round((h+500)*20))
    if sys.byteorder!='little':
        heights.byteswap()
    payload=struct.pack('<4s5i',b'DEM1',*bounds,STEP)+heights.tobytes()
    tmp=output.with_suffix('.tmp')
    tmp.write_bytes(payload)
    tmp.replace(output)
    print(output,len(payload),'bytes')


if __name__=='__main__':
    main()
