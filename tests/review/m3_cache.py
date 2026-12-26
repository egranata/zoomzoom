"""Independent local origin, pinning, fault and restart operations."""
from concurrent.futures import ThreadPoolExecutor
from email.message import Message
from io import BytesIO
from types import SimpleNamespace
from unittest.mock import patch
from urllib.error import HTTPError
from urllib.parse import urlsplit
from hashlib import sha256
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from tempfile import TemporaryDirectory
from threading import Thread
import sys
import unittest

sys.path.insert(0,str(Path(__file__).resolve().parents[2]))
from tools.m3.cache import Cache, CacheError

A,B,C,D=(bytes([x])*2048 for x in range(65,69))
def key(data):
    return sha256(data).hexdigest()

class Source(BaseHTTPRequestHandler):
    def do_GET(self):
        self.server.calls.append(self.path)
        if self.path=="/missing":
            self.send_error(404)
            return
        payload=self.server.objects[self.path]
        self.send_response(200)
        if self.path!="/unknown-length":
            self.send_header("Content-Length",str(len(payload)))
        self.end_headers()
        self.wfile.write(payload)
    def log_message(self,*args):
        pass

class Stream(BytesIO):
    status=200
    def __init__(self,payload,path):
        super().__init__(payload)
        self.headers=Message()
        if path!="/unknown-length":
            self.headers["Content-Length"]=str(len(payload))

class Checks(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        if IN_MEMORY:
            cls.origin=SimpleNamespace(server_port=8123)
            def request(url,*args,**kwargs):
                path=urlsplit(url if isinstance(url,str) else url.full_url).path
                cls.origin.calls.append(path)
                if path=="/missing":
                    raise HTTPError(path,404,"Missing",{},None)
                return Stream(cls.origin.objects[path],path)
            cls.stub=patch("tools.m3.cache.urlopen",request)
            cls.stub.start()
            return
        cls.origin=ThreadingHTTPServer(("127.0.0.1",0),Source)
        cls.worker=Thread(target=cls.origin.serve_forever,daemon=True)
        cls.worker.start()

    @classmethod
    def tearDownClass(cls):
        if IN_MEMORY:
            cls.stub.stop()
            return
        cls.origin.shutdown()
        cls.origin.server_close()
        cls.worker.join()

    def setUp(self):
        tmp=TemporaryDirectory(prefix="drive m3 review ")
        self.addCleanup(tmp.cleanup)
        self.root=Path(tmp.name)/"cache"
        self.origin.calls=[]
        self.origin.objects={"/"+key(obj):obj for obj in (A,B,C,D)}
        self.origin.objects.update({"/short":A[:-1],"/unknown-length":A+b"?"})
        self.url=f"http://127.0.0.1:{self.origin.server_port}"

    def fetch(self,c,obj,*,route=None,size=None,**kwargs):
        result=c.obtain(key(obj),len(obj) if size is None else size,self.url+(route or "/"+key(obj)),**kwargs)
        self.assertEqual(result,obj)

    def test_offline_and_warm_corruption(self):
        with Cache(self.root,8192) as c:
            with self.assertRaises(CacheError):
                self.fetch(c,A,offline=True)
            self.assertFalse(self.origin.calls)
            self.fetch(c,A,pin=True)
        files=[f for f in self.root.rglob("*") if f.is_file() and f.read_bytes()==A]
        self.assertEqual(len(files),1)
        files[0].write_bytes(B)
        with Cache(self.root,8192) as c:
            with self.assertRaises(CacheError):
                self.fetch(c,A,offline=True)
            self.assertEqual(len(self.origin.calls),1)
            self.fetch(c,A)
            self.assertEqual(len(self.origin.calls),2)
            self.fetch(c,A,offline=True)
        with Cache(self.root,8192) as c:
            self.fetch(c,A,offline=True)
            self.assertEqual(len(self.origin.calls),2)

    def test_wrong_manifest_keeps_known_good(self):
        with Cache(self.root,4096) as c:
            self.fetch(c,A,pin=True)
            with self.assertRaises(CacheError):
                self.fetch(c,A,size=len(A)-1,offline=True)
            self.fetch(c,A,offline=True)
            self.assertEqual(len(self.origin.calls),1)

    def test_restart_lru_pins(self):
        with Cache(self.root,6144) as c:
            for obj in A,B,C: self.fetch(c,obj,pin=obj==A)
            self.fetch(c,B,offline=True)
        with Cache(self.root,6144) as c:
            self.fetch(c,D)
            for obj in A,B,D: self.fetch(c,obj,offline=True)
            with self.assertRaises(CacheError):
                self.fetch(c,C,offline=True)
            self.assertEqual(c.stats["evictions"],1)
            self.assertEqual(len(self.origin.calls),4)

    def test_failed_download_preserves_working_set(self):
        with Cache(self.root,4096) as c:
            self.fetch(c,A)
            self.fetch(c,B)
            for path in ["/short","/unknown-length","/missing","/"+key(D)]:
                with self.subTest(path=path):
                    with self.assertRaises(CacheError):
                        self.fetch(c,C,route=path)
                    for obj in A,B: self.fetch(c,obj,offline=True)
                    with self.assertRaises(CacheError):
                        self.fetch(c,C,offline=True)
        self.assertFalse([p for p in self.root.rglob("*") if p.suffix in (".tmp",".part")])

    def test_budget_and_unpin(self):
        with Cache(self.root,4096) as c:
            self.fetch(c,A,pin=True)
            self.fetch(c,B)
            self.fetch(c,B,offline=True,pin=True)
        with Cache(self.root,4096) as c:
            with self.assertRaises(CacheError):
                self.fetch(c,C)
            with self.assertRaises(CacheError):
                self.fetch(c,D,size=4097)
            for obj in A,B: self.fetch(c,obj,offline=True)
            c.unpin(key(A))
            self.fetch(c,C)
            self.fetch(c,B,offline=True)
            with self.assertRaises(CacheError):
                self.fetch(c,A,offline=True)

    def test_no_space_during_staging(self):
        with Cache(self.root,2048) as c:
            self.fetch(c,A)
            with patch("tools.m3.cache.os.fsync",side_effect=OSError(28,"Simulated full device")):
                with self.assertRaises(CacheError): self.fetch(c,B)
            self.fetch(c,A,offline=True)
            with self.assertRaises(CacheError): self.fetch(c,B,offline=True)
        self.assertFalse(list(self.root.rglob("*.part")))

    def test_orphan_cleanup_and_budget_cut(self):
        with Cache(self.root,4096) as c:
            self.fetch(c,A,pin=True)
            self.fetch(c,B)
        store=self.root/"objects"
        (store/"stage-interrupted.part").write_bytes(b"partial")
        (store/key(C)).write_bytes(C)
        (store/"notes.txt").write_bytes(b"keep")
        with Cache(self.root,2048) as c:
            self.fetch(c,A,offline=True)
            for obj in B,C:
                with self.assertRaises(CacheError): self.fetch(c,obj,offline=True)
            self.assertEqual((store/"notes.txt").read_bytes(),b"keep")
            self.assertFalse((store/"stage-interrupted.part").exists())

    def test_duplicate_callers(self):
        with Cache(self.root,4096) as c, ThreadPoolExecutor(max_workers=6) as workers:
            list(workers.map(lambda _:self.fetch(c,A),range(24)))
            self.assertEqual(len(self.origin.calls),1)
            self.assertEqual(c.stats["hits"],23)
            self.assertEqual(c.stats["downloads"],1)
            self.assertEqual(c.stats["bytes"],2048)

IN_MEMORY="--memory-origin" in sys.argv
if __name__=="__main__":
    if IN_MEMORY: sys.argv.remove("--memory-origin")
    unittest.main(verbosity=2)
