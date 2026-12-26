# Independent M3.5 Seattle checks

I used Godot 4.5.1 with a fresh user data directory per command. The tests drive the actual game and separately inspect generated meshes and physics collision.

```sh
run_seattle_review() {
    local script=$1
    shift
    XDG_DATA_HOME=$(mktemp -d) .deps/godot --headless --fixed-fps 60 --path game \
        --script "$PWD/tests/review/$script.gd" -- "$@"
}
run_seattle_review m35_seattle --menu
run_seattle_review m35_seattle --menu --offline-cache --empty
run_seattle_review m35_seattle_tiles
run_seattle_review m35_seattle_tiles --no-enhancements
```

The selector test switches Seattle → Elko → US 93 → Seattle before each launch, then tests the four starts in reverse and interleaved order. The expected results are the intended coordinates within a metre, no pause, a live map, travel over 12 m in 220 ticks on asphalt, then pause and escape back to the selector. All four passed this portion. With the empty offline cache all four blocked at spawn, stayed blocked on arrow retry with zero network attempts and returned to the selector on Escape.

The first run found a 40.556 m vertical step in the westbound Hadley bridge at (4057.432, 3637.585) shared by ways 465797046 and 120057489. I queried collision at one-metre intervals across four lanes for 300 m around the join. All 1,204 samples hit pavement, but the step exceeded the 0.2 m limit. On Denny Way the shared ends of ways 169473534, 1393686431 and 339831624 differed by 9.37 and 13.76 m. I returned both defects for repair.

## Same-length cache corruption

```sh
(
export XDG_DATA_HOME=$(mktemp -d)
mkdir -p "$XDG_DATA_HOME/godot/app_userdata/Drive/m3"
hash=$(sha256sum game/m3/seattle/-1_0.bin|cut -d' ' -f1)
file="$XDG_DATA_HOME/godot/app_userdata/Drive/m3/$hash.bin"
cp game/m3/seattle/-1_0.bin "$file"
printf 'broken' | dd of="$file" conv=notrunc status=none
.deps/godot --headless --fixed-fps 60 --path game --script "$PWD/tests/review/m35_seattle.gd" -- --menu --offline-cache --repair
cmp "$file" game/m3/seattle/-1_0.bin
)
```

The corrupted owner must stop the vehicle while offline. Enabling the bundled source in the test and retrying must repair one chunk and restore collision. Observed one repair, 14 successful mounts after 14 initial offline misses, no off-asphalt ticks and byte-identical restored cache data.

## Catalog audit

I expected unique owners, byte and digest agreement, consistent copies of shared roads and zero out-of-area replacement vertices.

```sh
python3 - <<'PY'
from pathlib import Path
from hashlib import sha256
import gzip,json
from tools.m3.regions import lookup
from collections import Counter
root=Path("game/m3/seattle")
c=json.loads((root/"catalog.json").read_bytes())
o=c['origin']
features,owners,ways,models={},set(),{},{}
for key,meta in c['bands'].items():
 buf=(root/(key+".bin")).read_bytes()
 assert sha256(buf).hexdigest()==meta['sha'] and len(buf)==meta['size']
 raw=gzip.decompress(buf)
 assert len(raw)==meta['raw_size']
 p=json.loads(raw)
 for t in p['tiles']:
  xy=t['x'],t['z']
  assert xy not in owners and f'{xy[0]//4}_{xy[1]//4}'==key
  owners.add(xy)
  for item in t['buildings']+t['parking']:
   assert item['id'] not in features
   features[item['id']]=xy
   if item.get('model'):
    models[item['id']]=item['model']
    for x,z in item['points']:
     assert lookup(o['lat']-z/o['north_per_degree'],o['lon']+x/o['east_per_degree'])=='south_lake_union'
 for r in p['roads']:
  assert ways.setdefault(r['id'],r)==r
assert owners==set(map(tuple,c['cells']))
print(len(c['bands']),len(owners),len(features),len(ways),models)
print(Counter(r['tags']['highway'] for r in ways.values() if not r['forward'] and not r['backward']))
PY
```

The audit found 588 bands, 9,072 cells, 305,585 building and parking features and 79,794 distinct ways. Both replacements were confined to the approved footprint. No roads had zero travel lanes in both directions. I also sampled the first point of each extracted road and building against the 2025 Census Seattle place polygon rasterized at 1 m. No Seattle first points fell outside the packaged rectangle. This sample cannot prove feature completeness.

## Water and mixed ownership

```sh
python3 - <<'PY'
from PIL import Image
from tools.m3.seattle import P,lookup
cover=Image.open('game/art/seattle_cover.png')
for x,z in [(0,-1200),(-2800,1000),(4985,3666)]:
 assert cover.getpixel((round((x+9600)/8),round((z+14400)/8)))[2]==255
for x,z in [(-188,326),(424,-689),(-85,1374),(7100,4300)]:
 assert cover.getpixel((round((x+9600)/8),round((z+14400)/8)))[2]==0
for x,z,expected in [(-605,134,'automatic'),(-529,174,'south_lake_union')]:
 assert lookup(*P.geographic(x,z)[::-1])==expected
PY
```

The water mask identified Lake Union, Elliott Bay and Lake Washington under the bridge. Three street starts and Mercer Island were dry. The Civic Hotel and 333 Dexter centroids fell on opposite sides of the frozen boundary in tile (−3, 0). Each building appeared once, and the mixed tile's geometry hash stayed 2482305579 with or without enhancements. The armory had two MOHAI signs, one on each facade. Disabling enhancements restored the original armory and boat building labels and changed their geometry hashes from 2400729562 and 2036616330 to 2952138907 and 3283699381. Downward rays still found collision owned by both original tiles.

## Repair verification

With regenerated profile data, both Denny Way joint deltas were zero. Lower and upper roads at the Denny and Aurora crossings were 5.65 m apart with pavement on both levels. The Hadley joint measured 16.30 m on each side with zero ray misses and maximum height change 0.0864 m per metre. I drove west from the Lake Washington start across the joint until the tunnel stop using simulated steering. The car stayed on asphalt, peaked at 0.439 m lane error and paused 19.906 m before the unsupported portal. Arrow retry could not bypass the stop. Escape returned to the selector. The other three launches and the cache failure tests passed again.

Three accelerated load and eviction cycles including memory pressure ended with exactly 250 live nodes on each visit to Lake Washington. There were 101 mounts, 87 retirements and 66 cache hits. Road reference counts matched the active packs, each unloaded armory owner was freed and the same mesh hashes and signs came back.

I did not exercise every city street, test all tunnel entrances, measure GPU usage, validate visual fidelity against photographs or drive the full interstate. Tile jumps in the ownership test are stress probes. The continuous South Lake Union boundary drive and cold HTTP origin measurements are separate checks.

The optional first-point check above used the local Seattle importer cache and Census PLACE file.

```sh
python3 - <<'PY'
from tools.m3.seattle import *
shape=next(r.shape for r in shapefile.Reader('.deps/geo/wa.zip').iterShapeRecords() if r.record['NAME']=='Seattle')
mask=Image.new('1',(24000,32000))
draw=ImageDraw.Draw(mask)
for a,b in zip(shape.parts,list(shape.parts[1:])+[len(shape.points)]):
 ring=shape.points[a:b]
 draw.polygon([(round(x+9600),round(z+14400)) for x,z in (P.local(*point) for point in ring)],1)
_,_,roads,_,buildings,_=pickle.load(open(CACHE/'city.pickle','rb'))
for items in (roads,buildings):
 omitted=[]
 for r in items:
  x,z=r['points'][0]
  if (-8000<=x<13000 and -12500<=z<14500) or not -9500<=x<=9000 or not -12600<=z<=15700: continue
  if mask.getpixel((round(x+9600),round(z+14400))):
   omitted.append((r.get('name',r['id']),x,z))
 print(len(omitted),omitted[:10])
PY
```

## Export and boundary test review

I ran the same independent start, bridge and pause probes against the Linux export. All three runs passed, including four empty offline launches returning to the menu. Each disconnected start mounted only cached data and the westbound drive reached the same tunnel stop.

```sh
(
export XDG_DATA_HOME=$(mktemp -d)
for mode in "--offline-cache --empty" "" "--offline-cache"
do
    dist/Drive --headless --fixed-fps 60 --script "$PWD/tests/review/m35_seattle.gd" -- --menu $mode
done
)
```

I checked the Seattle branch of both boundary test files independently of the HTTP test origin. This negative control expects a failure from an empty offline cache. It uses an independent point-in-polygon calculation on the raw city ring and compares every sampled position after restart.

```sh
python3 - <<'PY'
import json,os,subprocess,tempfile,runpy
from pathlib import Path
module=runpy.run_path('tests/m35_drives.py')
frame=json.loads(Path('game/m3/seattle/catalog.json').read_text())['origin']
raw=json.loads(Path('docs/geo/slu-feature.json').read_text())['geometry']['coordinates'][0]
ring=[((lon-frame['lon'])*frame['east_per_degree'],(frame['lat']-lat)*frame['north_per_degree']) for lon,lat in raw]
def inside(x,z):
    return bool(sum((a>z)!=(b>z) and x<(v-u)*(z-a)/(b-a)+u for (u,a),(v,b) in zip(ring,ring[1:]))%2)
with tempfile.TemporaryDirectory() as home:
 route=Path(home)/'route.json'
 route.write_text(json.dumps(module['path']('seattle')))
 cmd=['dist/Drive','--headless','--fixed-fps','60','--script',str(Path('tests/m35_drive.gd').resolve()),'--','--menu','--profile-stream']
 for mode in ('empty','bundled','disconnected'):
  p=subprocess.run(cmd+([] if mode=='bundled' else ['--offline-cache'])+[route],text=True,env=dict(os.environ,XDG_DATA_HOME=home),capture_output=True,timeout=200)
  if mode=='empty':
   print(p.returncode,p.stdout[-240:],flush=True)
   assert p.returncode==1 and 'Interrupted' in p.stdout and not 'RESULT' in p.stdout
   continue
  assert p.returncode==0 and not 'ERROR:' in p.stdout+p.stderr,p.stderr
  item=json.loads(next(i[7:] for i in p.stdout.splitlines() if i.startswith("RESULT ")))
  states=[]
  for x,z in item['samples']:
   state=inside(x,z)
   if not states or states[-1][0]!=state: states.append([state,x,z])
  print(mode,len(item['samples']),states,item['distance'],item['attempts'],item['stats'],flush=True)
  assert [s[0] for s in states]==[True,False,True] and states[2][1]-states[1][1]>90
  assert item['attempts']==0 and item['rough']==0 and item['step']<.5
  if mode=='bundled': samples=item['samples']
  else: assert item['stats']['bytes']==0 and samples==item['samples']
PY
```

The empty run stopped at tick zero with exit code 1. The bundled pass drove 813.733 m using 1,215,100 compressed bytes. The offline restart matched all 483 samples exactly with 16 hits and no transfers. Both passes stayed on asphalt. The first outside sample was at (−188.79, 498.24) and the return at (−89.39, 497.13). The route traverses tile (−1, 1) with points on both sides of the boundary. The separate mixed-building probe above checks ownership.

The loop tests physical passage. The Terry Avenue and Terry Avenue North ways 22927955 and 6344763 terminate at separate Denny Way nodes 1801012013 and 7398873806 roughly 6.3 m apart. Their rendered pavement meets across the divided road. The exercise does not establish a legal turn or a through connection in a routing graph.

## Documentation checks

```sh
(cd .deps/geo && sha256sum -c ../../reports/m35-inputs.sha256)
git diff -- README.md THIRD_PARTY.md
python3 - <<'PY'
from collections import Counter
from pathlib import Path
from PIL import Image
import json,gzip,struct
root=Path("game/m3/seattle")
meta=json.loads((root/"catalog.json").read_text())
print(meta['origin'],meta['span'],[ (min(axis)*250,(max(axis)+1)*250) for axis in zip(*meta['cells'])])
print(Image.open("game/art/seattle_cover.png").size,struct.unpack("<4s5i",(root/"terrain.bin").read_bytes()[:24]))
counts,clips,version=Counter(),Counter(),{}
roads=set()
for key in meta['bands']:
 data=json.loads(gzip.decompress((root/(key+".bin")).read_bytes()))
 clips[len(data['tiles'])]+=1
 roads.update(r['id'] for r in data['roads'])
 for t in data['tiles']:
  for k in ('trees','buildings','parking'):
   counts[k]+=len(t[k])
  for b in t['buildings']:
   if 'model' in b: version[b['id']]=b['version']
print(clips,len(roads),counts,version)
PY
```

The input hashes matched. I verified the documented Seattle origin, bounds, asset counts, raster spacing and both model versions. The catalog has 546 chunks with 16 tiles and 42 clipped chunks with eight tiles. The original wording implied every chunk had 16 tiles. I also flagged the distinction between footprint and decorative vertices and a relative link that would break in the standalone credits. The revised guide says up to 16 and identifies the mapped footprint vertices. The source credits now link to the repository guide. The README's four Seattle drive descriptions matched the tested starts. I did not assess legal compliance or availability of external websites.

## Truncated HTTP body

I returned the correct length header and withheld the final byte of only the spawn band. Expected the run to fail before movement and to cache only verified chunks. The exported game made 14 Seattle requests, cached 13 bands and reported an interrupted drive at tick zero. The test exited 1 as expected.

```sh
python3 - <<'PY'
from pathlib import Path
import json,os,subprocess,tempfile,runpy,threading
from http.server import BaseHTTPRequestHandler,ThreadingHTTPServer
calls=[]
class TestOrigin(BaseHTTPRequestHandler):
    def log_message(self,*args):
        pass
    def do_GET(self):
        calls.append(self.path)
        payload=(Path('game/m3/seattle')/Path(self.path).name).read_bytes()
        self.send_response(200)
        self.send_header('Content-Length',str(len(payload)))
        self.end_headers()
        self.wfile.write(payload[:-1] if self.path=='/seattle/-1_0.bin' else payload)
with ThreadingHTTPServer(('127.0.0.1',0),TestOrigin) as server, tempfile.TemporaryDirectory() as home:
    threading.Thread(target=server.serve_forever,daemon=True).start()
    route=Path(home)/'route.json'
    route.write_text(json.dumps(runpy.run_path('tests/m35_drives.py')['path']('seattle')))
    cmd=['dist/Drive','--headless','--fixed-fps','60','--script',str(Path('tests/m35_drive.gd').resolve()),'--','--menu','--origin-port',str(server.server_port),route]
    p=subprocess.run(cmd,text=True,env=dict(os.environ,XDG_DATA_HOME=home),capture_output=True,timeout=75)
    server.shutdown()
    print(p.returncode,p.stdout[-190:],len(calls),len(list(Path(home).rglob('*.bin'))))
    assert p.returncode==1 and 'Interrupted 0' in p.stdout and 'RESULT' not in p.stdout
    assert '/seattle/-1_0.bin' in calls and all(path.startswith('/seattle/') for path in calls)
    assert len(calls)==1+len(list(Path(home).rglob('*.bin')))
PY
```

I reran the offline start test after the Montana terrain update with the previously populated export cache. The ownership and bridge probes also passed in a fresh exported session. I checked that every relative Markdown file reference below resolves locally, including both screenshots. The exported credits match the revised source.

```sh
XDG_DATA_HOME=$(mktemp -d) dist/Drive --headless --fixed-fps 60 --script "$PWD/tests/review/m35_seattle_tiles.gd"
cmp THIRD_PARTY.md dist/THIRD_PARTY.md
python3 - <<'PY'
import re,pathlib
for f in ('README.md','docs/geo/m35.md','reports/M35.md','THIRD_PARTY.md'):
    p=pathlib.Path(f)
    for target in re.findall(r'\]\(([^)]+)\)',p.read_text()):
        if '://' in target or target.startswith('#'):
            continue
        assert (p.parent/target.split('#')[0]).exists(),(f,target)
PY
```
