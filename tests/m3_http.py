"""Run the native preloader against a disposable, loopback-only test origin."""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import json
import os
import subprocess
import tempfile
import threading

ROOT = Path(__file__).resolve().parents[1]
PACK = ROOT / "game/m3/pack"
bands = json.loads((PACK / "catalog.json").read_bytes())["bands"]


class Origin(BaseHTTPRequestHandler):
    fault = ""
    requests = []

    def do_GET(self):
        band = self.path[1:-4]
        if band not in bands or self.path != f"/{band}.bin":
            return self.send_error(404)
        self.requests.append(band)
        payload = (PACK / (band + ".bin")).read_bytes()
        if self.fault == "oversize":
            payload += b"!"
        elif self.fault == "corrupt":
            payload = b"!" + payload[1:]
        self.send_response(200)
        self.send_header("Content-Length", str(len(payload)))
        self.end_headers()
        self.wfile.write(payload)

    def log_message(self, *args):
        pass


def run(directory, *args, success=True):
    result = subprocess.run([ROOT / "tools/m3/prepare.sh", *args],
                            env=dict(os.environ, XDG_DATA_HOME=directory),
                            capture_output=True, text=True, timeout=40)
    print(result.stdout.strip(), result.stderr.strip())
    assert result.returncode == (0 if success else 1)
    assert "ERROR:" not in result.stderr
    assert not list(Path(directory).rglob("*.tmp"))
    return result.stdout


with tempfile.TemporaryDirectory() as data:
    with ThreadingHTTPServer(("127.0.0.1", 0), Origin) as server:
        worker = threading.Thread(target=server.serve_forever, daemon=True)
        worker.start()
        try:
            args = ("--origin-port", str(server.server_port))
            for fault in ("oversize", "corrupt"):
                Origin.fault = fault
                run(data, *args, success=False)
                assert not list(Path(data).rglob("*.bin"))
            Origin.fault = ""
            Origin.requests.clear()
            run(data, *args)
            assert sorted(Origin.requests) == sorted(bands)
        finally:
            server.shutdown()
            worker.join()
    assert '"bytes": 0' in run(data, "--offline-cache")
    next(Path(data).rglob("*.bin")).write_bytes(b"incomplete")
    run(data, "--offline-cache", success=False)
    assert '"repairs": 1' in run(data)
