"""Independent trip checks. All writes go to a fresh XDG_DATA_HOME."""
import hashlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import math
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import threading
import time

ROOT = Path(__file__).resolve().parents[2]
GAME = ROOT / 'game'
CATALOGS = {area: json.loads((GAME / 'm3' / area / 'catalog.json').read_bytes())
            for area in ['seattle', 'elko', 'pack']}


def cached(home):
    """Count content-addressed objects, independently of game accounting."""
    out = {}
    for f in home.rglob('*.bin'):
        if len(f.stem) != 64:
            continue
        blob = f.read_bytes()
        assert hashlib.sha256(blob).hexdigest() == f.stem, f
        assert f.stem not in out, f
        out[f.stem] = len(blob)
    return out


class Transport(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_GET(self):
        parts = self.path.lstrip('/').split('/')
        area = parts[0] if len(parts) == 2 else 'pack'
        band = parts[-1].removesuffix('.bin')
        assert band in CATALOGS[area]['bands']
        chunk = (GAME / 'm3' / area / (band+'.bin')).read_bytes()
        with self.server.lock:
            self.server.calls.append((area, band))
            fault = self.server.fault
        if fault == 'lag':
            time.sleep(.20)
        if fault == 'changed':
            chunk = chunk[:-1]+bytes([chunk[-1]^4])
        if fault == 'short':
            chunk = chunk[:len(chunk)//2]
        self.send_response(200)
        self.send_header('Content-Length', str(len(chunk)))
        self.end_headers()
        self.wfile.write(chunk)


def engine(home, server, *args, script='m36_review.gd'):
    server.calls.clear()
    exe = [ROOT/'dist/Drive'] if '--export' in sys.argv else [ROOT/'.deps/godot', '--path', GAME]
    start = time.monotonic()
    run = subprocess.run([*exe, '--headless', '--fixed-fps', '60', '--script',
                          ROOT/'tests/review'/script, '--', '--menu', '--origin-port',
                          str(server.server_port), *args],
                         env=dict(os.environ, XDG_DATA_HOME=str(home)), text=True,
                         stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=150)
    print(args[-1][:64], len(server.calls), 'requests', round(time.monotonic()-start, 3), 's',
          '' if 'STATE ' in run.stdout else run.stdout[-340:].strip(), flush=True)
    assert not run.returncode and 'ERROR:' not in run.stdout and 'REVIEW OK' in run.stdout, run.stdout[:1700]
    if '--offline-cache' in args:
        assert not server.calls, server.calls
    return run.stdout


def main():
    with tempfile.TemporaryDirectory() as path, ThreadingHTTPServer(('127.0.0.1', 0), Transport) as server:
        server.lock = threading.Lock()
        server.calls = []
        server.fault = ''
        threading.Thread(target=server.serve_forever, daemon=True).start()
        try:
            exercise(Path(path), server)
        finally:
            server.shutdown()


def check_coverage(region, plans):
    catalog = CATALOGS[region]
    span = catalog['span']
    radius = {'seattle':1450, 'elko':3100, 'pack':5200}[region]

    def neighborhood(point):
        # Direct nearest distance from a sample to every band. Each Montana
        # band spans the entire x dimension.
        for key in catalog['bands']:
            coords = [int(n) for n in key.split('_')]
            delta = [max(i*span-j, j-(i+1)*span, 0)
                     for i,j in zip(coords,point[-len(coords):])]
            if math.hypot(*delta) <= radius:
                yield key

    if region == 'elko':
        ramps = {}
        for key in catalog['bands']:
            raw = json.loads((GAME/'m3/elko'/(key+'.bin')).read_bytes())
            for road in raw['roads']:
                if road['tags']['highway']=='motorway_link':
                    ramps[road['id']] = road
        count = 0
        for road in ramps.values():
            for p in road['points']:
                if abs(p[0])>18500:
                    continue
                count += 1
                miss = set(neighborhood(p))-set(plans[0]['ids'])
                assert not miss, (road['id'],p,miss)
        print(len(ramps), 'ramp ways,', count, 'in-range vertices')
        assert count>0

    areas = [p for p in plans if p['type']=='Area']
    assert len(areas)==len(catalog['spawns'])+1
    for area, start in zip(areas,catalog['spawns']):
        for i in range(72):
            p = [coord+3000*math.sin(i*math.pi/36+j*math.pi/2)
                 for j,coord in enumerate(start['point'])]
            miss = set(neighborhood(p))-set(area['ids'])
            assert not miss,(region,area['title'],p,miss)


def exercise(home, server):
    def invoke(op, region='seattle', index=0, disk=64*1024**2, transfer=64*1024**2,
               offline=False, **kw):
        spec = dict(op=op, region=region, index=index, disk=disk, transfer=transfer, **kw)
        flags = ['--offline-cache'] if offline else []
        if op=='stream' and offline:
            flags.append('--prepared-only')
        output = engine(home, server, *flags, json.dumps(spec, separators=(',', ':')))
        obj = json.loads(next(row[6:] for row in output.splitlines() if row.startswith('STATE ')))
        if op not in {'inventory', 'stream'}:
            print(op, obj['op'], flush=True)
            assert obj['attempts'] == len(server.calls)
        return obj

    regions = ['seattle', 'elko', 'pack']
    plans = {region: invoke('inventory', region, offline=True)['op']['plans'] for region in regions}

    def required(region, index):
        plan = plans[region][index]
        bands = CATALOGS[region]['bands']
        return {bands[k]['sha']: bands[k]['size'] for k in plan['ids']}

    for region in regions:
        check_coverage(region,plans[region])
        print(region, [(x['title'], len(x['ids'])) for x in plans[region]])
        assert set(plans[region][-1]['ids']) == CATALOGS[region]['bands'].keys()
        for plan in plans[region]:
            assert plan['ids'] and len(plan['ids']) == len(set(plan['ids']))
            for key in plan['ids']:
                assert key in CATALOGS[region]['bands']

    # Refusals must happen before fetching any missing bytes.
    first = required('seattle', 0)
    size = sum(first.values())
    for disk, transfer in [(size-1, size), (size, size-1), (size, 0), (0, size), (-1, size), (size, -1)]:
        out = invoke('prepare', disk=disk, transfer=transfer)
        estimate = out['before']
        assert (estimate['total'], estimate['missing']) == (size, size), estimate
        assert not out['op']['ok'] and not server.calls and not cached(home)

    # Exactly on both boundaries is valid. Every new byte must come from
    # loopback, including the restart against a different source policy.
    out = invoke('prepare', disk=size, transfer=size)
    assert out['op']['ok'] and out['op']['bytes'] == size and cached(home) == first
    assert sorted(server.calls) == sorted(('seattle', k) for k in plans['seattle'][0]['ids'])
    initial = out['state']
    assert initial['disk'] == size
    for offline in (False,True):
        warm = invoke('prepare', disk=size, transfer=0, offline=offline)
        assert warm['op']['ok'] and not warm['before']['missing'] and not server.calls
        assert warm['state']['current'] == initial['current']
        assert warm['state']['previous'] == initial['previous']
    assert not invoke('budget', disk=size-1)['op']['ok']
    assert not invoke('rollback', offline=True)['op']['ok']
    assert cached(home) == first
    # A live streamed miss must stay usable even if the entire disk
    # allowance is already committed to this pinned trip.
    keys = sorted(CATALOGS['elko']['bands'])[:2]
    records = invoke('stream','elko',keys_to_visit=keys)['op']
    assert set(records) == set(keys)
    assert all(not hit and not saved for hit,saved in records.values())
    assert cached(home) == first

    # Interrupted refresh and bad content must never replace a working pin.
    for fault in ['changed', 'short']:
        server.fault = fault
        old = invoke('refresh',disk=size)
        assert not old['op']['ok'] and server.calls
        assert cached(home)==first and old['state']['current']==initial['current']
    server.fault=''
    assert not invoke('refresh',transfer=size-1)['op']['ok'] and not server.calls
    assert not invoke('refresh',offline=True)['op']['ok']
    assert invoke('refresh',disk=size,transfer=size)['op']['ok'] and server.calls

    # Swap regional pins. Protect the old plan until an explicit rollback.
    next_index = next(i for i in range(1,len(plans['seattle']))
                      if set(required('seattle',i))-set(first))
    second = required('seattle', next_index)
    both = first | second
    budget = sum(both.values())
    missing = budget-size
    assert not invoke('prepare',index=next_index,disk=budget-1)['op']['ok'] and not server.calls
    # Obstruct only the last new object. A failed budget increase must not
    # strand earlier writes above the still-active limit.
    new_keys = [CATALOGS['seattle']['bands'][key]['sha'] for key in plans['seattle'][next_index]['ids']
                if CATALOGS['seattle']['bands'][key]['sha'] not in first]
    index, = home.rglob('trips.json')
    blocked = index.parent / (new_keys[-1]+'.bin')
    blocked.mkdir()
    failed = invoke('prepare',index=next_index,disk=budget,transfer=missing)
    blocked.rmdir()
    assert not failed['op']['ok'] and failed['state']==initial
    after = sum(cached(home).values())
    assert after <= size, (after, size)
    out = invoke('prepare',index=next_index,disk=budget,transfer=missing)
    assert out['op']['ok'] and out['op']['bytes']==missing
    assert out['before']['missing']==missing and cached(home)==both
    newer = out['state']
    assert newer['previous']['seattle']==initial['current']['seattle']
    assert not invoke('budget',disk=budget-1)['op']['ok']

    # Damage a byte in one predecessor-only object in the disposable fixture.
    only_old = set(first)-set(second)
    if only_old:
        old_key = sorted(only_old)[0]
        victim, = home.rglob(old_key+'.bin')
        original = victim.read_bytes()
        victim.write_bytes(original[:-1]+bytes([original[-1]^32]))
        out = invoke('rollback',offline=True)
        assert not out['op']['ok'] and out['state']['current']==newer['current']
        victim.write_bytes(original)
    restored = invoke('rollback', offline=True)
    assert restored['op']['ok'] and restored['state']['current']==initial['current']

    # A pin from another region must survive a resize and pressure.
    other = required('pack', 0)
    out = invoke('prepare', 'pack', disk=budget+sum(other.values()))
    assert out['op']['ok'] and 'pack' in out['state']['current']
    assert invoke('unpin',offline=True)['op']['ok']
    reduced = invoke('budget','pack',disk=sum(other.values()))
    assert reduced['op']['ok'] and cached(home)==other
    # Prepare a non-Seattle route, reopen in a fresh offline process and
    # explicitly decode every band, including branches not taken while driving.
    for index in (0,3):
        plan = plans['elko'][index]
        out = invoke('prepare','elko',index=index)
        assert out['op']['ok']
        records = invoke('stream','elko',index=index,offline=True,keys_to_visit=plan['ids'])['op']
        assert set(records)==set(plan['ids']) and all(pair==[True,True] for pair in records.values())
    # Earlier region data is physically present but excluded by pin policy.
    previous_only = set(plans['elko'][0]['ids']) - set(plans['elko'][3]['ids'])
    assert previous_only
    records = invoke('stream','elko',index=3,offline=True,keys_to_visit=sorted(previous_only))['op']
    assert not records
    index, = home.rglob('trips.json')
    old = index.read_bytes()
    previous = cached(home)
    index.write_bytes(old[:80])
    out = invoke('budget',disk=1)
    assert not out['op']['ok'] and cached(home)==previous and index.read_bytes()==old[:80]
    index.write_bytes(old)
    assert not list(home.rglob('*.tmp'))
    # Cancel a real worker during its first loopback download.
    server.fault = 'lag'
    engine(home,server,'--cancel',script='m36_menu.gd')
    assert len(server.calls)==1 and index.read_bytes()==old and cached(home)==previous
    print('M36 independent cache checks passed')


if __name__ == '__main__':
    main()
