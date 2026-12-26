"""Disposable failure exercises at the I-80 western approach."""
import hashlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import threading

ROOT = Path(__file__).resolve().parents[2]
PACK = ROOT / 'game/m3/elko'
CATALOG = json.loads((PACK/'catalog.json').read_bytes())
ENGINE = [ROOT/'dist/Drive'] if '--release' in sys.argv else [ROOT/'.deps/godot','--path',ROOT/'game']
KEY = '-5_3'
SPEC = CATALOG['bands'][KEY]


class Origin(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_GET(self):
        key = Path(self.path).stem
        data = (PACK/(key+'.bin')).read_bytes()
        fault = self.server.fault if key==KEY else None
        if fault=='missing':
            return self.send_error(404)
        if fault=='snapshot':
            # Valid JSON from a different snapshot with unchanged size.
            data = data.replace(b'161828838',b'961828838')
            assert hashlib.sha256(data).hexdigest()!=SPEC['sha']
        self.send_response(200)
        self.send_header('Content-Length', str(len(data)))
        self.end_headers()
        self.wfile.write(data[:1024] if fault=='truncated' else data)


def launch(home, server, mode, limited=False):
    server.fault = mode
    cmd = [*ENGINE,'--headless','--fixed-fps','60','--script',
           ROOT/'tests/elko/interruptions.gd','--','--elko','--approach','1',
           '--origin-port',str(server.server_port),'--'+mode]
    if limited:
        # Apply a file size limit only to the disposable child process.
        cmd = ['prlimit','--fsize=16384:16384','--',*cmd]
    result = subprocess.run(cmd,env=dict(os.environ,XDG_DATA_HOME=home),
                            stdout=subprocess.PIPE,stderr=subprocess.STDOUT,
                            timeout=35,text=True,restore_signals=not limited)
    print(mode,result.stdout.strip(),flush=True)
    assert result.returncode==0 and 'STATUS OK' in result.stdout
    for path in Path(home).rglob('*.bin'):
        assert hashlib.sha256(path.read_bytes()).hexdigest()==path.stem
    assert not list(Path(home).rglob('*.tmp'))


if __name__=='__main__':
    with ThreadingHTTPServer(('127.0.0.1',0),Origin) as server:
        thread = threading.Thread(target=server.serve_forever,daemon=True)
        thread.start()
        try:
            with tempfile.TemporaryDirectory() as tmp:
                for fault in ['missing','truncated','snapshot']:
                    launch(tmp,server,fault)
                    assert not list(Path(tmp).rglob(SPEC['sha']+'.bin'))
                launch(tmp,server,'restored')
                launch(tmp,server,'offline-cache')
            with tempfile.TemporaryDirectory() as tmp:
                assert SPEC['size']>16384
                launch(tmp,server,'limited',True)
                assert not list(Path(tmp).rglob(SPEC['sha']+'.bin'))
                result = subprocess.run(['prlimit','--fsize=16384:16384','--',*ENGINE,
                                         '--headless','--script',ROOT/'tests/m3_stream.gd','--','--elko'],
                                        env=dict(os.environ,XDG_DATA_HOME=tmp),restore_signals=False,
                                        capture_output=True,text=True,timeout=35)
                assert result.returncode==1 and 'Failed to persist' in result.stderr, result
                print(result.stderr.strip())
                launch(tmp,server,'restored')
                launch(tmp,server,'offline-cache')
        finally:
            server.shutdown()
            thread.join()
