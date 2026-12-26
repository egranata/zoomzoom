"""Trace the packaged directed I-80 links and exercise the actual compact."""
import argparse
import functools
import hashlib
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
import json
import os
import resource
import subprocess
import sys
import tempfile
import threading
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT))
from tools.m3.regions import lookup
sys.path.insert(0,str(ROOT/'tests'))
from prepare_m36 import pin

PACK = ROOT / 'game/m3/elko'


def itinerary():
    meta = json.loads((PACK / 'catalog.json').read_bytes())
    roads = {}
    for key in meta['bands']:
        for road in json.loads((PACK / (key+'.bin')).read_bytes())['roads']:
            roads[road['id']] = road
    outgoing = {}
    for road in roads.values():
        if road['tags']['highway'] == 'motorway':
            assert road['tags']['oneway'] == 'yes'
            for a, b in zip(road['points'], road['points'][1:]):
                assert tuple(a) not in outgoing
                outgoing[tuple(a)] = b, road
    route = []
    marks = {}

    def segment(a, b, speed, offset, phase):
        if route:
            assert route[-1][:2] == a, (route[-1], a)
        else:
            route.append([*a, speed, offset, phase, 0.])
        distance = math.dist(a,b)
        count = math.ceil(distance / (5 if speed > 15 else 2))
        for i in range(1,count+1):
            p = [x+(y-x)*i/count for x,y in zip(a,b)] if i<count else b
            route.append([*p, speed, offset, phase, route[-1][-1]+distance/count])

    def highway(start, end, phase):
        p = start
        seen = set()
        while p != end:
            assert tuple(p) not in seen
            seen.add(tuple(p))
            q, road = outgoing[tuple(p)]
            limit = float(road['tags']['maxspeed'].split()[0])*.44704
            segment(p,q,min(33.,limit-.6),1.65,phase)
            p = q

    def way(key, speed, offset, phase, reverse=False):
        road = roads[key]
        points = road['points'][:3] if key=='14360960' else road['points']
        if reverse:
            assert road['tags'].get('oneway') != 'yes'
            points = points[::-1]
        for a,b in zip(points,points[1:]):
            segment(a,b,speed,offset,phase)

    exit_road = roads['14322790']['points']
    highway(roads[meta['spawns'][0]['road']]['points'][0],exit_road[0],'east')
    way('14322790',12.6,0.,'exit')
    ramp = roads['14322790']
    stop, = ramp['stops']
    marks['stop'] = next(row[-1] for row in route if row[:2]==exit_road[ramp['nodes'].index(stop)])
    way('228328337',3.,.65,'underpass')
    way('316011662',6.,1.25,'north')
    way('14360960',5.,1.,'unpaved')
    # A low-speed bulb on open ground beside the gravel way.
    x,y = route[-1][:2]
    for dx,dy in [(2,-10),(9,-20),(15,-30),(15,-38),(10,-45),(2,-48),
                  (-3,-48),(-10,-42),(-11,-34),(-8,-26),(-2,-15),(0,0)]:
        segment(route[-1][:2],[x+dx,y+dy],3.5,0.,'terrain')
    way('14360960',5.,1.,'gravel_return',True)
    way('316011662',3.,.45,'south',True)
    way('14351514',3.,0.,'entrance')
    highway(route[-1][:2],roads['122643583']['points'][-1],'west')
    # Leave space to brake for changes in speed limit and the two turns.
    for row in route:
        if row[4]=='entrance' and row[0]<17835: row[2]=29.
        if row[4]=='exit' and row[-1]>marks['stop']: row[2]=3.
    # Slow before bends where a binary keyboard cannot hold full cruise.
    for i in range(6,len(route)-6):
        row = route[i]
        a,b = route[i-6],route[i+6]
        turn = math.dist(a[:2],row[:2])+math.dist(row[:2],b[:2])-math.dist(a[:2],b[:2])
        if turn>.003:
            row[2] = min(row[2],27.)
    for a,b in zip(reversed(route[:-1]),reversed(route[1:])):
        a[2] = min(a[2], math.sqrt(b[2]**2+6*(b[-1]-a[-1])))
    return dict(route=route,marks=marks)


def crossings(samples):
    origin = json.loads((PACK/'catalog.json').read_bytes())['origin']
    changes = []
    previous = 'automatic'
    distance = 0
    for old, sample in zip(samples,samples[1:]):
        x,z = sample[:2]
        distance += math.dist(old[:2],sample[:2])
        area = lookup(origin['lat']-z/origin['north_per_degree'],
                      origin['lon']+x/origin['east_per_degree'])
        if area != previous:
            changes.append((area,round(distance),x>0))
            previous = area
    assert [(area,east) for area,_,east in changes] == [
        ('elko',False), ('automatic',True), ('elko',True), ('automatic',False)]
    assert changes[1][1]>30000
    return changes


class Origin(SimpleHTTPRequestHandler):
    def do_GET(self):
        self.server.requests.append(self.path)
        super().do_GET()

    def log_message(self,*args):
        pass


def drive(engine, home, mode, port, logs):
    args = ['--origin-port',str(port)]
    if mode=='offline':
        args.extend(['--offline-cache','--prepared-only'])
    command = [*engine,'--headless','--fixed-fps','60','--script',
               ROOT/'tests/elko/roundtrip.gd','--','--elko','--approach','1',
               '--profile-stream',*args,home/'route.json']
    result = subprocess.run(command,env=dict(os.environ,XDG_DATA_HOME=str(home)),
                            stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True,timeout=600)
    if logs:
        (logs/(mode+'.log')).write_text(result.stdout)
    lines = result.stdout.splitlines()
    data = [json.loads(line[7:]) for line in lines if line.startswith('RESULT ')]
    if result.returncode or 'ERROR:' in result.stdout or len(data)!=1:
        raise RuntimeError(result.stdout[-3000:])
    summary = data[0]
    summary['rss_high_water_kib'] = resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss
    samples = summary.pop('samples')
    print(mode,summary,crossings(samples),flush=True)
    return (samples,summary['landmarks']),summary


def compare_trace(reference, actual, mode):
    expected, landmarks = reference
    samples, signs = actual
    assert landmarks == signs, (mode, 'landmarks changed')
    assert len(expected) == len(samples), (mode, 'sample count', len(expected), len(samples))
    for i, (first, other) in enumerate(zip(expected, samples)):
        assert first == other, (mode, 'first mismatch at tick', i*60, first, other)


def snapshot(home):
    files = {}
    for path in home.rglob('*.bin'):
        digest = hashlib.sha256(path.read_bytes()).hexdigest()
        assert path.stem==digest
        files[digest] = path.stat().st_size
    return files


def run(home, engine, logs):
    (home/'route.json').write_text(json.dumps(itinerary()))
    handler = functools.partial(Origin,directory=ROOT/'game/m3')
    with ThreadingHTTPServer(('127.0.0.1',0),handler) as server:
        server.requests = []
        port = server.server_port
        thread = threading.Thread(target=server.serve_forever,daemon=True)
        thread.start()
        try:
            cold,first = drive(engine,home,'cold',port,logs)
            pinned = snapshot(home)
            assert len(pinned)==len(server.requests)==first['attempts']>0
            assert sum(pinned.values())==first['stream']['bytes']
            assert first['stream']['retired']>0
            print('cache objects',len(pinned),'bytes',sum(pinned.values()),flush=True)
            server.requests.clear()
            warm,second = drive(engine,home,'warm',port,logs)
            assert not server.requests and second['attempts']==second['stream']['bytes']==0
            assert pinned==snapshot(home), 'warm cache changed'
            pin(engine,home,'elko',server)
            pinned = snapshot(home)
        finally:
            server.shutdown()
            thread.join()
    offline,third = drive(engine,home,'offline',port,logs)
    assert third['attempts']==third['stream']['bytes']==0
    assert pinned==snapshot(home), 'offline cache changed'
    # Always collect the disconnected pass before comparing physics traces.
    compare_trace(cold,warm,'warm')
    compare_trace(cold,offline,'offline')
    print('PASS: three matching traces and cache digests')


if __name__=='__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--release',action='store_true')
    parser.add_argument('--logs',type=Path,help='New directory for full telemetry')
    opts = parser.parse_args()
    if opts.logs:
        opts.logs.mkdir()
    engine = [ROOT/'dist/Drive'] if opts.release else [ROOT/'.deps/godot','--path',ROOT/'game']
    with tempfile.TemporaryDirectory() as tmp:
        run(Path(tmp),engine,opts.logs)
