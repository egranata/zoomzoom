"""Continuous drives from the Seattle landmark starts, using the real menu."""
import gzip
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
PACK = ROOT/'game/m3/seattle'
# Minus signs follow the backward lanes of bidirectional ways.
ROUTES = {
    'Needle': """1168929305 -1168929310 -428222834 -428342323 -531925175 -6444537
        -88999331 -1090681877 1025109920 1025109945 1025109919 1025112037
        1025112036 1025109943 1025109941 1025109937 1025109936 1025109934
        1025109933 1025109925 1025109932 1025109930 1025109928 1025109927
        465797042 620595195 524888104 617433067 617433069 1121501785
        1121501786 6508961 1121501787 679636490 428230597 428230599
        428230601 1068838077 450919737 484863624 1269307234 1268987448
        104662529 104662531""",
    'Wheel': """-1166041039 -519441949 -1528271578 -1528271579 -1528271575
        -447510742 1257197628 -1257197626 1257197622 1257197629 -1190528469 1321962090""",
}


def run():
    roads = {}
    for x in [-1,0]:
        for z in range(3):
            pack = json.loads(gzip.decompress((PACK/f'{x}_{z}.bin').read_bytes()))
            roads.update((road['id'],road) for road in pack['roads'])
    engine = [ROOT/'dist/Drive'] if '--export' in sys.argv else [ROOT/'.deps/godot','--path',ROOT/'game']
    for name,ways in ROUTES.items():
        if len(set(sys.argv)&ROUTES.keys()) and name not in sys.argv:
            continue
        spawn = json.loads((PACK/'catalog.json').read_bytes())['spawns'][5 if name=='Needle' else 6]
        points = [spawn['point']]
        previous = None
        for key in ways.split():
            reverse = key.startswith('-')
            road = roads[key.lstrip('-')]
            assert road['backward' if reverse else 'forward']
            assert not previous or previous == road['nodes'][-1 if reverse else 0], key
            path = road['points'][::-1] if reverse else road['points']
            points.extend(path[1:] if previous else path[2:])
            previous = road['nodes'][0 if reverse else -1]
        with tempfile.TemporaryDirectory() as home:
            route = Path(home)/'route.json'
            route.write_text(json.dumps(points))
            result = subprocess.run([*engine,'--headless','--fixed-fps','60','--script',ROOT/'tests/m35_drive.gd',
                                     '--','--menu','--profile-stream','--landmark',name,route],
                                    env=dict(os.environ,XDG_DATA_HOME=home),timeout=480,
                                    stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True)
            if result.returncode or 'ERROR:' in result.stdout:
                raise RuntimeError((name,result.stdout[:1200]))
            data = json.loads(next(line[7:] for line in result.stdout.splitlines() if line.startswith('RESULT ')))
            print(name,round(data['distance']), 'm, off pavement',data['rough'],'max error',round(data['error'],2))


if __name__=='__main__':
    run()
