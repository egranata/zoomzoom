"""Cold, warm and disconnected catalog exercise with the Missoula sample."""
from contextlib import contextmanager
from hashlib import sha256
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
from pathlib import Path
from tempfile import TemporaryDirectory
from threading import Thread
from time import perf_counter

from .cache import Cache, CacheError
from .demo_tiles import PATCH, sample
from .tiles import build_curated_tiles, canonical


def record(data):
    return {"sha256": sha256(data).hexdigest(), "size": len(data)}


def generate(source):
    return canonical(build_curated_tiles(**json.loads(source)))


def fixture():
    chart, features = sample()
    source = canonical(dict(region=chart, features=features,
                            overrides=json.loads(PATCH.read_bytes()), eligibility=chart["id"]))
    catalog = canonical({"version": 1, "input": record(source), "generated": record(generate(source))})
    return record(catalog), {record(obj)["sha256"]: obj for obj in (catalog, source)}


@contextmanager
def origin(objects):
    """Read-only loopback origin. Only fixture objects are reachable."""
    class Handler(BaseHTTPRequestHandler):
        def do_GET(self):
            obj = objects.get(self.path[1:])
            if obj is None:
                self.send_error(404)
                return
            self.send_response(200)
            self.send_header("Content-Length", str(len(obj)))
            self.end_headers()
            self.wfile.write(obj)

        def log_message(self, *args):
            pass

    with ThreadingHTTPServer(("127.0.0.1", 0), Handler) as server:
        thread = Thread(target=server.serve_forever, kwargs={"poll_interval": .05}, daemon=True)
        thread.start()
        try:
            yield "http://127.0.0.1:%d/" % server.server_port
        finally:
            server.shutdown()
            thread.join()


def prepare(root, entry, url=None):
    """Resolve a trusted catalog reference, then reuse or rebuild its output."""
    with Cache(root / "source", 1 << 20) as inputs, Cache(root / "derived", 1 << 20) as outputs:
        def get(item):
            return inputs.obtain(**item, url=(url or "") + item["sha256"], offline=url is None, pin=True)

        catalog = json.loads(get(entry))
        if catalog.get("version") != 1:
            raise ValueError("Unsupported catalog version")
        source = get(catalog["input"])
        expected = catalog["generated"]
        elapsed = 0.
        try:
            data = outputs.obtain(**expected, url="", offline=True)
        except CacheError:
            started = perf_counter()
            data = generate(source)
            elapsed = perf_counter()-started
            if record(data) != expected:
                raise CacheError("Generated output disagrees with catalog")
            outputs.store(data)
        return dict(result=record(data), tiles=len(json.loads(data)), build_ms=round(elapsed*1000,3),
                    source=inputs.stats, derived=outputs.stats,
                    disk_bytes=sum(path.stat().st_size for path in root.rglob("*") if path.is_file()))


def exercise():
    # Corruption is deliberately confined to a new, private demonstration cache.
    with TemporaryDirectory() as root:
        return _passes(Path(root))


def _passes(root):
    entry, objects = fixture()
    with origin(objects) as url:
        runs = {"cold": prepare(root, entry, url), "warm": prepare(root, entry, url)}
    runs["offline"] = prepare(root, entry)
    cached = root / "derived" / "objects" / runs["offline"]["result"]["sha256"]
    cached.write_bytes(b"damaged test fixture")
    runs["offline_repair"] = prepare(root, entry)
    if len({r["result"]["sha256"] for r in runs.values()}) != 1:
        raise AssertionError("Output changed across passes")
    if [r["source"]["downloads"] for r in runs.values()] != [2,0,0,0]:
        raise AssertionError("Unexpected source transfers")
    if [r["derived"]["hits"] for r in runs.values()] != [0,1,1,0]:
        raise AssertionError("Unexpected derived reuse")
    return runs


if __name__ == "__main__":
    print(json.dumps(exercise(), indent=2))
