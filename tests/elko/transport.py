"""Test the I-80 drive on a clean native cache, then repeat with the server off."""
import functools
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
import os
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory
from threading import Thread

ROOT=Path(__file__).resolve().parents[2]


def drive(home, *args):
    command=[ROOT/'.deps/godot','--headless','--fixed-fps','60','--path',ROOT/'game',
             '--script',ROOT/'tests/m3_highway.gd','--','--elko','--approach','1',*args]
    process=subprocess.Popen(command,env=dict(os.environ,XDG_DATA_HOME=home),
                             stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True)
    lines=[]
    for line in process.stdout:
        print(line.rstrip(),flush=True)
        lines.append(line)
    assert process.wait()==0 and not any('ERROR:' in line for line in lines)
    return lines[-1]


with TemporaryDirectory() as home:
    handler=functools.partial(SimpleHTTPRequestHandler,directory=ROOT/'game/m3')
    with ThreadingHTTPServer(('127.0.0.1',0),handler) as server:
        thread=Thread(target=server.serve_forever,daemon=True)
        thread.start()
        try:
            cold=drive(home,'--origin-port',str(server.server_port))
        finally:
            server.shutdown()
            thread.join()
    snapshot={p.name:p.stat().st_size for p in Path(home).rglob('*.bin')}
    print(len(snapshot),'cached chunks',sum(snapshot.values()),'bytes',flush=True)
    assert snapshot
    warm=drive(home,'--offline-cache')
    assert cold==warm and snapshot=={p.name:p.stat().st_size for p in Path(home).rglob('*.bin')}
