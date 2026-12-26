"""Retrieve unmodified USGS image service JPEGs in the local coordinate grid."""
from pathlib import Path
from urllib.request import urlopen
from urllib.parse import urlencode
from PIL import Image
import hashlib, json, sys, io, time

ROOT = Path(__file__).resolve().parents[2]
SERVICE='https://imagery.nationalmap.gov/arcgis/rest/services/USGSNAIPImagery/ImageServer/exportImage'
areas={'brooks':(-1000,-1000,1000,1000,2048,2048)}
areas.update(south=(-7000,-1000,1000,6000,3840,3360),lolo=(-7000,6000,1000,13000,2560,2240),region=(-17500,-17500,17500,17500,1536,1536))
areas.update(downtown=(1000,-7000,7000,-1000,3072,3072))
def fetch(name):
    west,north,east,south,width,height=areas[name]
    origin=json.loads((ROOT/'game/missoula.json').read_text())['origin']
    def geo(x,z):
        return [origin['lon']+x/origin['east_per_degree'],origin['lat']-z/origin['north_per_degree']]
    bbox=','.join(f'{n:.9f}' for n in geo(west,south)+geo(east,north))
    url=SERVICE+'?'+urlencode(dict(bbox=bbox,bboxSR=4326,imageSR=4326,size=f'{width},{height}',format='jpg',f='image',adjustAspectRatio='false',compressionQuality=92))
    path=ROOT/'game/art'/(name+'.jpg')
    if not path.exists():
        for attempt in range(3):
            try:
                with urlopen(url,timeout=90) as response: raw=response.read()
                im=Image.open(io.BytesIO(raw))
                im.load()
                if im.size != (width,height): raise ValueError(im.size)
                path.write_bytes(raw)
                break
            except OSError:
                if attempt==2: raise
                time.sleep(3)
    print(name,hashlib.sha256(path.read_bytes()).hexdigest(),url,flush=True)
if __name__=='__main__':
    for name in sys.argv[1:] or areas: fetch(name)
