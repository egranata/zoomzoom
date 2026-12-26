"""Exercise the compact across both Montana edges and the Denny Way boundary."""
from functools import partial
from http.server import SimpleHTTPRequestHandler,ThreadingHTTPServer
import json
import math
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import threading

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT))
from tools.m3.regions import lookup
from prepare_m36 import pin


def path(region):
    if region=='seattle':
        # Westlake, 9th, Lenora and Terry, with two distinct Denny crossings.
        return [[-188,326],[-189,443],[-189,496],[-184,541],[-179,573],[-174,581],[-162,583],[-155,586],
                [-80,647],[-14,574],[-82,513],[-86,509],[-89,502],[-89,477],[-87,260]]
    if region=='mission':
        roads = {r['id']:r for r in json.loads((ROOT/'game/m3/mission.json').read_bytes())['roads']}
        route = [[-4415,-11230],[-4456,-11247],[-4539,-11273],[-4587,-11286]]
        end = None
        for key in ('41820856-mission-0','41855917','41855918','41855908','5768735','342737378',
                    '342737381','96209520','96209523','5768538','52825163','41855915','41855916-mission-0'):
            assert end is None or roads[key]['nodes'][0]==end
            end = roads[key]['nodes'][-1]
            route.extend(roads[key]['points'][:-1])
        # Aim inside the left turn from the connector onto the southbound deck.
        apex = route.index([-7012.75,-12865.933])
        route[apex] = [-7010.1,-12864.1]
        route.extend([[-4714,-11277],[-4657,-11269],[-4604,-11257],[-4552,-11245],[-4510,-11231]])
        for i in range(len(route)-1):
            x,z = route[i]
            if x < -6460:
                continue
            u,v = route[i+1]
            scale = 1.75/math.hypot(u-x,v-z)
            route[i] = [x-(v-z)*scale,z+(u-x)*scale]
        return route
    # Start in the outer lane. Use both sides of the 14 m pavement to turn.
    lane = [(-3048,11800),(-3007.95,12115.618),(-2939.444,12678.904),(-2938.231,12688.854),(-2912,12900)]
    x,z = lane[-1]
    turn = [(x-.55-5.0*math.cos(i*.157),z+5.0*math.sin(i*.157)) for i in range(21)]
    return [(a-5.1,b) for a,b in lane[:-1]]+turn+[(a+4.7,b) for a,b in lane[-2::-1]]


class Origin(SimpleHTTPRequestHandler):
    def log_message(self,*args):
        pass

    def do_GET(self):
        with self.server.lock:
            self.server.gets += 1
        super().do_GET()


def run(region,engine):
    with tempfile.TemporaryDirectory() as home:
        source = ROOT/'game/m3'
        if region!='seattle':
            source /= 'pack'
        origin = ThreadingHTTPServer(('127.0.0.1',0),partial(Origin,directory=str(source)))
        origin.lock = threading.Lock()
        port = str(origin.server_port)
        threading.Thread(target=origin.serve_forever,daemon=True).start()
        route = Path(home)/'route.json'
        route.write_text(json.dumps(path(region)))
        reference = None
        for mode in ('cold','warm','offline'):
            args = ['--menu' if region=='seattle' else '--missoula','--origin-port',port,'--profile-stream']
            if mode=='offline':
                pin(engine,home,region,origin)
                origin.shutdown()
                origin.server_close()
                args.extend(['--offline-cache','--prepared-only'])
            origin.gets = 0
            command = [*engine,'--headless','--fixed-fps','60','--script',ROOT/'tests/m35_drive.gd','--',*args,route]
            result = subprocess.run(["/usr/bin/time","-f","RSS %M",*command],env=dict(os.environ,XDG_DATA_HOME=home),stdout=subprocess.PIPE,
                                    stderr=subprocess.STDOUT,text=True,timeout=420)
            if result.returncode or 'ERROR:' in result.stdout:
                raise RuntimeError(result.stdout[:500])
            data = json.loads(next(line[7:] for line in result.stdout.splitlines() if line.startswith('RESULT ')))
            samples = data.pop('samples')
            if reference is None:
                reference = samples
            else:
                assert samples == reference, (region,mode,'trajectory changed')
                assert data['stats']['bytes']==0 and data['attempts']==0
            data['tiles_per_s'] = round(data['generated']/data['seconds'],2)
            data["peak_rss_kib"] = int(next(line[4:] for line in result.stdout.splitlines() if line.startswith("RSS ")))
            transitions = []
            if region=='seattle':
                frame = json.loads((source/'seattle/catalog.json').read_bytes())['origin']
                for x,z in samples:
                    label = lookup(frame['lat']-z/frame['north_per_degree'],frame['lon']+x/frame['east_per_degree'])
                    if not transitions or transitions[-1][0]!=label:
                        transitions.append((label,round(x),round(z)))
                assert [t[0] for t in transitions]==['south_lake_union','automatic','south_lake_union'], transitions
                assert abs(transitions[1][1]-transitions[2][1])>50
            else:
                axis,sign,edge = (0,-1,4750) if region=='mission' else (1,1,12250)
                assert max(sign*p[axis] for p in samples)>(6956 if axis==0 else 12689)
                beyond = [sign*p[axis]>edge for p in samples]
                assert not beyond[0] and not beyond[-1] and any(beyond)
            assert (origin.gets>0)==(mode=='cold') and origin.gets==data['attempts']
            data['disk'] = sum(p.stat().st_size for p in Path(home).rglob('*.bin'))
            print(region,mode,transitions,data,flush=True)


if __name__=='__main__':
    for region in sys.argv[1:] or ('seattle','mission','bitterroot'):
        run(region,[ROOT/'dist/Drive'])
