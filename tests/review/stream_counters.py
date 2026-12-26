"""Cross-check stream telemetry against an independent loopback request log."""
from http.server import BaseHTTPRequestHandler,ThreadingHTTPServer
from pathlib import Path
from tempfile import TemporaryDirectory
from threading import Thread
import json
import os
import subprocess
import sys

ROOT=Path(__file__).resolve().parents[2]
BAD="4_-4.bin"


class Handler(BaseHTTPRequestHandler):
    corrupt=True
    requests=[]

    def do_GET(self):
        name=Path(self.path).name
        block=(ROOT/"game/m3/elko"/name).read_bytes()
        self.requests.append(name)
        if self.corrupt and name==BAD:
            block=block[:-1]+bytes([block[-1]^1])
        self.send_response(200)
        self.send_header("Content-Length",str(len(block)))
        self.end_headers()
        self.wfile.write(block)


def check(home,port,available,*args,write_failures=0):
    Handler.requests.clear()
    cmd=[ROOT/"dist/Drive"] if "--release" in sys.argv else [ROOT/".deps/godot","--path",ROOT/"game"]
    result=subprocess.run([*cmd,"--headless","--fixed-fps","60","--script",Path(__file__).with_suffix(".gd").resolve(),
                           "--","--origin-port",str(port),*args],env=dict(os.environ,XDG_DATA_HOME=home),
                          text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=30,check=True)
    print(args,result.stdout,flush=True)
    assert "ERROR:" not in result.stdout
    line,=[s for s in result.stdout.splitlines() if s.startswith("COUNTERS ")]
    usable,attempts,stats,activated,completed,whole=json.loads(line[9:])
    assert usable==available and attempts==len(Handler.requests)
    assert stats["failed"]==int(not available)
    assert stats["write_failures"]==write_failures
    if "--profile-stream" in args:
        assert activated==stats["mounts"] and completed==whole
    else:
        assert activated==completed==0
    return attempts


def blocked_rename(home,port):
    # Fail only the final rename by occupying its name with a non-empty directory.
    pack=ROOT/"game/m3/elko"
    meta=json.loads((pack/"catalog.json").read_bytes())
    name=meta["bands"]["4_-4"]["sha"]+".bin"
    target,=Path(home).rglob(name)
    target.unlink()
    target.mkdir()
    marker=target/"preserve"
    marker.write_text("fixture")
    assert check(home,port,True,"--profile-stream",write_failures=1)==1
    assert check(home,port,False,"--offline-cache")==0
    cmd=[ROOT/"dist/Drive"] if "--release" in sys.argv else [ROOT/".deps/godot","--path",ROOT/"game"]
    def prepare(*args):
        return subprocess.run([*cmd,"--headless","--script",ROOT/"tests/m3_stream.gd","--","--elko",*args],
                              env=dict(os.environ,XDG_DATA_HOME=home),capture_output=True,text=True,timeout=30)
    blocked=prepare()
    assert blocked.returncode==1 and "Failed to persist" in blocked.stderr,blocked
    assert marker.read_text()=="fixture" and not list(Path(home).rglob("*.tmp"))
    marker.unlink()
    target.rmdir()
    assert prepare().returncode==0 and target.read_bytes()==(pack/BAD).read_bytes()
    assert prepare("--offline-cache").returncode==0
    print("Preload refused blocked rename, recovered, verified offline")


if __name__=="__main__":
    with TemporaryDirectory() as home, ThreadingHTTPServer(("127.0.0.1",0),Handler) as origin:
        worker=Thread(target=origin.serve_forever,daemon=True)
        worker.start()
        try:
            port=origin.server_port
            cold=check(home,port,False,"--profile-stream")
            assert cold>=2
            assert check(home,port,False,"--profile-stream","--offline-cache")==0
            Handler.corrupt=False
            assert check(home,port,True,"--profile-stream")==1 and Handler.requests==[BAD]
            assert check(home,port,True,"--offline-cache")==0
            blocked_rename(home,port)
        finally:
            origin.shutdown()
            worker.join()
