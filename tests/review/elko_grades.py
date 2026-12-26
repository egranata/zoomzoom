"""Verify the Elko grade transition against the original binary and source 3DEP."""
import json
from hashlib import sha256
from math import ceil, floor, hypot
from pathlib import Path
import struct
import subprocess
import sys
from PIL import Image

ROOT=Path(__file__).resolve().parents[2]
PACK=ROOT/"game/m3/elko"
BASELINE="b30a9202f55eba2b8e5c672f7fd82902171b0f8b373ad63beb42889d87658062"
base=subprocess.check_output(["git","show","80521b0:game/m3/elko/terrain.bin"],cwd=ROOT)
candidate=(Path(sys.argv[1]) if len(sys.argv)>1 else PACK/"terrain.bin").read_bytes()
assert sha256(base).hexdigest()==BASELINE
assert len(base)==len(candidate) and base[:24]==candidate[:24]
x0,z0,x1,z1,step=struct.unpack_from("<5i",base,4)
assert step==40 and sys.byteorder=="little"
stride=(x1-x0)//step+1
old,new=[memoryview(blob)[24:].cast("H") for blob in (base,candidate)]
changed={i for i,(a,b) in enumerate(zip(old,new)) if a!=b}
print("Raster",sha256(candidate).hexdigest(),"changed posts",len(changed))
assert changed
meta=json.loads((PACK/"catalog.json").read_bytes())
roads={}
for key in meta["bands"]:
    for road in json.loads((PACK/(key+".bin")).read_bytes())["roads"]:
        roads[road["id"]]=road

# Nearest distance from a modified vertex to any source segment. If all
# vertices within one grid diagonal of a strip are identical, so are both
# interpolated triangles beneath that strip, for any sampling interval.
minimum=float("inf")
clearance=float("inf")
for road in roads.values():
    width=road["width"]/2+1.2
    assert width+hypot(step,step)+2<100
    for (x,z),(u,v) in zip(road["points"],road["points"][1:]):
        a,b=complex(x,z),complex(u,v)
        if a==b: continue
        for j in range(ceil((min(z,v)-z0-100)/step),floor((max(z,v)-z0+100)/step)+1):
            for i in range(ceil((min(x,u)-x0-100)/step),floor((max(x,u)-x0+100)/step)+1):
                if j*stride+i not in changed: continue
                p=complex(x0+step*i,z0+step*j)
                t=min(1,max(0,((p-a)/(b-a)).real))
                distance=abs(p-(a+(b-a)*t))
                minimum=min(minimum,distance)
                gap=distance-width-hypot(step,step)
                if gap<1:
                    # Tighten the diagonal bound with the actual adjacent
                    # 80 m square, including at road endpoints.
                    corners=[p+complex(f,g) for f in (-step,step) for g in (-step,step)]
                    candidates=[hypot(max(0,abs((q-p).real)-step),max(0,abs((q-p).imag)-step)) for q in (a,b)]
                    for q in corners:
                        t=min(1,max(0,((q-a)/(b-a)).real))
                        candidates.append(abs(q-(a+(b-a)*t)))
                    if distance<=hypot(step,step):
                        raise AssertionError("potential intersection with altered post")
                    gap=min(candidates)-width
                clearance=min(clearance,gap)
print(len(roads),"roads, min distance to changed sample",minimum,"m, guaranteed margin",clearance,"m")
assert clearance>0

images={}
def source(k):
    j,i=divmod(k,stride)
    x,z=x0+i*step,z0+j*step
    lon=-115.7630942+x/84347.57754632861
    lat=40.83269-z/111050.67529165931
    tile=f"n{ceil(lat)}w{ceil(-lon)}.tif"
    if tile not in images:
        image=Image.open(ROOT/".deps/geo"/tile)
        images[tile]=(image.load(),*image.tag_v2[33922][3:5],*image.tag_v2[33550][:2])
    raster,left,top,dx,dy=images[tile]
    col,row=(lon-left)/dx-.5,(top-lat)/dy-.5
    x,z=floor(col),floor(row)
    lo=raster[x,z]+(raster[x,z+1]-raster[x,z])*(row-z)
    hi=raster[x+1,z]+(raster[x+1,z+1]-raster[x+1,z])*(row-z)
    return lo+(hi-lo)*(col-x)-1050

def summary(label,values):
    values.sort()
    print(label,"median, p95, p99, max",*[round(values[floor((len(values)-1)*q)],4) for q in (.5,.95,.99,1.)])

cells={k-d for k in changed for d in (0,1,stride,stride+1)}
for path in sys.argv[2:]:
    result,=[json.loads(line[7:]) for line in Path(path).read_text().splitlines() if line.startswith("RESULT ")]
    for x,z,_,_ in result["samples"]:
        k=floor((z-z0)/step)*stride+floor((x-x0)/step)
        assert k not in cells,(x,z)
    print(len(result["samples"]),"drive samples in unchanged terrain cells")
raw={c+d:None for c in cells for d in (0,1,stride,stride+1)}
for k in raw: raw[k]=source(k)
for name,grid in (("old",old),("new",new)):
    errors=[abs(raw[k]-grid[k]/20) for k in changed]
    summary(name+" changed post error (m)",errors)
    slopes=[]
    for k in cells:
        a,b,c,d=(grid[k+i]/20 for i in (0,1,stride,stride+1))
        slopes.extend((hypot(a-b,d-b)/step,hypot(a-c,d-c)/step))
    summary(name+" affected triangle rise/run",slopes)
    print(name,"affected triangles exceeding 1:1",sum(s>1 for s in slopes))
assert all(abs(raw[k]-new[k]/20)<=abs(raw[k]-old[k]/20)+1e-6 for k in changed)
