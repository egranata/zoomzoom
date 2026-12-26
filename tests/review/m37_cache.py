"""Run fresh source and disconnected processes on a disposable cache."""
from pathlib import Path
import os
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[2]
engine = [ROOT/'dist/Drive'] if '--export' in sys.argv else [ROOT/'.deps/godot','--path',ROOT/'game']
with tempfile.TemporaryDirectory() as home:
    (Path(home)/'review-m37-fixture').touch()
    for mode in ['cold','offline']:
        env = dict(os.environ,XDG_DATA_HOME=home)
        if mode=='offline':
            env['PATH'] = home
        result = subprocess.run([*engine,'--headless','--script',Path(__file__).with_suffix('.gd').resolve(),'--',mode],
                                env=env,timeout=100,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
        print(result.stdout,flush=True)
        assert result.returncode==0 and 'ERROR:' not in result.stdout and 'Cache failures 0' in result.stdout
