"""Drive both directions of the Mercer Street interchange in an isolated game."""
import gzip
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
PACK = ROOT/'game/m3/seattle'
COMMON = '331765682 393047819 990457910 22768205 '
RETURN = ' 1093820177 393047828 393047829 263595926'
ROUTES = {
    'north': COMMON+'22768213 1483717350 1483717349 465971493 51475826',
    'south': COMMON+'402084476 402084479 169473876 22768206 1442763520 105806396 778179308',
    'from_north': '106927593 393047830'+RETURN,
    'from_south': '22768208 22768212 22768211 22768210 22768209'+RETURN,
}


def run():
    roads = {}
    for name in ('0_-1','0_0','-1_-1'):
        chunk = json.loads(gzip.decompress((PACK/(name+'.bin')).read_bytes()))
        roads.update((r['id'],r) for r in chunk['roads'])
    engine = [ROOT/'dist/Drive'] if '--export' in sys.argv else [ROOT/'.deps/godot','--path',ROOT/'game']
    for name,ids in ROUTES.items():
        pts = []
        previous = None
        for key in ids.split():
            road = roads[key]
            assert road['forward'] and not road['backward']
            assert not previous or previous==road['nodes'][0], (name,key,previous)
            pts.extend(road['points'][:-1])
            previous = road['nodes'][-1]
        pts.append(road['points'][-1])
        args = ['--menu','--mercer','--profile-stream']
        if name.startswith('from'):
            args.extend(['--return-ramp',ids.split()[0]])
        else:
            pts = [[-35.945,-173.268]]+pts[2:]
        with tempfile.TemporaryDirectory() as tmp:
            if '--prepared' in sys.argv:
                pre = subprocess.run([*engine,'--headless','--script',ROOT/'tests/prepare_m36.gd',
                                      '--','seattle','1'],env=dict(os.environ,XDG_DATA_HOME=tmp),
                                     text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=90)
                if pre.returncode or 'ERROR:' in pre.stdout or 'PREPARED ' not in pre.stdout:
                    raise RuntimeError(pre.stdout[:800])
                args.extend(['--prepared-only','--origin-port','1'])
            route = Path(tmp)/'path.json'
            route.write_text(json.dumps(pts))
            result = subprocess.run([*engine,'--headless','--fixed-fps','60','--script',ROOT/'tests/m35_drive.gd',
                                     '--',*args,route],env=dict(os.environ,XDG_DATA_HOME=tmp),
                                    text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=150)
            if result.returncode or 'ERROR:' in result.stdout:
                raise RuntimeError((name,result.stdout[:800]))
            data = json.loads(next(x[7:] for x in result.stdout.splitlines() if x.startswith('RESULT ')))
            if '--prepared' in sys.argv:
                assert data['attempts']==data['stats']['bytes']==0 and data['stats']['hits']>0
            print(name,'metres',round(data['distance']), 'off pavement',data['rough'],'max error',round(data['error'],2),flush=True)


if __name__=='__main__':
    run()
