"""Check cross-release rollback by running real engine processes on private copies."""
import gzip
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile


ROOT = Path(__file__).resolve().parents[2]
TARGETS = ['-1_0','0_0']
REVISION = 'fixture-v2'


def exercise(folder):
    home = folder/'home'
    source = shutil.copytree(ROOT/'game', folder/'project')
    pack = source/'m3/seattle'
    catalog = json.loads((pack/'catalog.json').read_bytes())

    def step(op, offline=True):
        flags = ['--offline-cache'] if offline else []
        spec = dict(op=op,region='seattle',index=0,transfer=10000000,disk=10000000,
                    keys_to_visit=TARGETS)
        cmd = [ROOT/'.deps/godot','--path',source,'--headless','--script',
               ROOT/'tests/review/m36_review.gd','--',*flags,json.dumps(spec)]
        proc = subprocess.run(cmd, text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,
                              env=dict(os.environ,XDG_DATA_HOME=home),timeout=40)
        assert 'REVIEW OK' in proc.stdout and 'ERROR:' not in proc.stdout and not proc.returncode,proc.stdout[:500]
        result = json.loads(next(s[6:] for s in proc.stdout.splitlines() if s.startswith('STATE ')))
        print(op, result['op'],flush=True)
        assert result['attempts']==0
        return result['op']

    def publish():
        raw = json.dumps(catalog,sort_keys=True).encode()
        (pack/'catalog.json').write_bytes(raw)
        (pack/'catalog.sha256').write_text(hashlib.sha256(raw).hexdigest())

    old = {key:'shipped' for key in TARGETS}
    new = {key:REVISION for key in TARGETS}
    assert step('prepare',False)['ok'] and step('probe')==old
    for key in TARGETS:
        path = pack/(key+'.bin')
        content = json.loads(gzip.decompress(path.read_bytes()))
        raw = json.dumps(dict(content,revision=REVISION)).encode()
        blob = gzip.compress(raw,mtime=0)
        path.write_bytes(blob)
        catalog['bands'][key] = dict(size=len(blob),raw_size=len(raw),sha=hashlib.sha256(blob).hexdigest())
    publish()
    # New release installed but pin has not been refreshed.
    assert step('probe')==old
    assert step('refresh',False)['ok']
    assert step('probe')==new
    for key in TARGETS:
        (pack/(key+'.bin')).unlink()
    assert step('rollback')['ok'] and step('probe')==old
    assert step('rollback')['ok'] and step('probe')==new
    # Change the coordinate basis while keeping both old and new bytes in
    # the same user data folder. Neither snapshot should now be accepted.
    catalog['origin']['lat'] += .01
    publish()
    assert not step('rollback')['ok'] and not step('probe')
    print('M36 independent revision checks passed')


if __name__ == '__main__':
    with tempfile.TemporaryDirectory() as path:
        exercise(Path(path))
