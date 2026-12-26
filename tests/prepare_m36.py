"""Pin a named route in a separate process before closing the test origin."""
import json
import os
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[1]


def pin(engine,home,region,server):
    port = str(server.server_port)
    catalog = 'pack' if region in ('mission','bitterroot') else region
    args = ['--origin-port',port,catalog,'1' if region=='mission' else '0']
    count = lambda: len(server.requests) if hasattr(server,'requests') else server.gets
    for warm in (False, True):
        before = count()
        result = subprocess.run([*engine,'--headless','--script',ROOT/'tests/prepare_m36.gd','--',*args],
                                env=dict(os.environ,XDG_DATA_HOME=str(home)),timeout=90,
                                text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
        if result.returncode or 'ERROR:' in result.stdout:
            raise RuntimeError(result.stdout[:800])
        data = json.loads(next(line[9:] for line in result.stdout.splitlines() if line.startswith('PREPARED ')))
        assert data['attempts']==count()-before and data['ok']
        assert not warm or data['bytes']==data['attempts']==0
        print('prepared',region,data,flush=True)
