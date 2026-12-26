"""M3 reference cache for verified, immutable catalog objects.

Use one instance per dedicated root. Worker calls serialize, including I/O.
The budget covers committed object bytes, excluding SQLite and staging space.
"""
from hashlib import sha256 as checksum
from http.client import HTTPException
import os
from pathlib import Path
import re
import sqlite3
from tempfile import NamedTemporaryFile
from threading import RLock
from urllib.error import HTTPError
from urllib.request import urlopen

DIGEST = re.compile("[0-9a-f]{64}")
MAX_OBJECT = 64 * 1024 * 1024


class CacheError(Exception):
    """The requested object could not be served or safely committed."""


class Cache:
    def __init__(self, root: Path, budget: int):
        if type(budget) is not int or budget <= 0:
            raise ValueError("Positive byte budget required")
        self.budget = budget
        self.objects = Path(root) / "objects"
        self.objects.mkdir(parents=True, exist_ok=True)
        self.lock = RLock()
        self.stats = dict(hits=0, downloads=0, bytes=0, evictions=0)
        self.db = sqlite3.connect(Path(root) / "index.sqlite", check_same_thread=False)
        try:
            with self.db:
                self.db.execute("""CREATE TABLE IF NOT EXISTS entries(
                    digest TEXT PRIMARY KEY, size INTEGER NOT NULL,
                    pinned INTEGER NOT NULL, touched INTEGER NOT NULL)""")
                known = {r[0] for r in self.db.execute("SELECT digest FROM entries")}
                for path in self.objects.iterdir():
                    if (path.name.startswith("stage-") and path.suffix == ".part" or
                            DIGEST.fullmatch(path.name) and path.name not in known):
                        path.unlink()
                for digest in known:
                    if not DIGEST.fullmatch(digest):
                        raise CacheError("Invalid cache index")
                    if not (self.objects / digest).is_file():
                        self.db.execute("DELETE FROM entries WHERE digest=?", (digest,))
                self.clock = self.db.execute("SELECT COALESCE(MAX(touched),0) FROM entries").fetchone()[0]
            self._install(None, 0, False)
        except Exception:
            self.db.close()
            raise

    def __enter__(self):
        return self

    def __exit__(self, *exc):
        with self.lock:
            self.db.close()

    def unpin(self, digest):
        with self.lock, self.db:
            self.db.execute("UPDATE entries SET pinned=0 WHERE digest=?", (digest,))

    def _victims(self, digest, size):
        need = size - self.budget + self.db.execute(
            "SELECT COALESCE(SUM(size),0) FROM entries WHERE digest IS NOT ?", (digest,)
        ).fetchone()[0]
        victims = []
        if need > 0:
            for key, length in self.db.execute(
                    "SELECT digest,size FROM entries WHERE pinned=0 AND digest IS NOT ? ORDER BY touched,digest",
                    (digest,)):
                victims.append(key)
                need -= length
                if need <= 0:
                    break
        if need > 0:
            raise CacheError("Pinned objects exceed available budget")
        return victims

    def _install(self, digest, size, pin):
        # Commit index changes before retiring the old files. Interrupted
        # removals leave harmless orphans for the next startup scan.
        victims = self._victims(digest, size)
        with self.db:
            if digest is not None:
                self.clock += 1
                self.db.execute("""INSERT INTO entries VALUES (?,?,?,?)
                    ON CONFLICT(digest) DO UPDATE SET size=excluded.size,
                    pinned=MAX(entries.pinned,excluded.pinned), touched=excluded.touched""",
                    (digest, size, int(pin), self.clock))
            self.db.executemany("DELETE FROM entries WHERE digest=?", [(k,) for k in victims])
        for key in victims:
            (self.objects / key).unlink(missing_ok=True)
        self.stats["evictions"] += len(victims)

    def obtain(self, sha256, size, url, *, offline=False, pin=False):
        if not isinstance(sha256, str) or not DIGEST.fullmatch(sha256):
            raise CacheError("Invalid digest")
        if type(size) is not int or not 0 <= size <= min(self.budget, MAX_OBJECT):
            raise CacheError("Object outside supported size")
        with self.lock:
            try:
                return self._obtain(sha256, size, url, offline, pin)
            except HTTPError as exc:
                exc.close()
                raise CacheError(str(exc)) from exc
            except (OSError, ValueError, OverflowError, sqlite3.Error, HTTPException) as exc:
                raise CacheError(str(exc)) from exc

    def _obtain(self, digest, size, url, offline, pin):
        path = self.objects / digest
        if path.is_file() and path.stat().st_size == size:
            with path.open("rb") as src:
                data = src.read(size+1)
            if len(data) == size and checksum(data).hexdigest() == digest:
                self._install(digest, size, pin)
                self.stats["hits"] += 1
                return data
        if offline:
            raise CacheError("Missing or corrupt offline object")
        self._victims(digest, size)
        with urlopen(url, timeout=15) as response:
            if getattr(response, "status", None) not in (None, 200):
                raise CacheError("Incomplete response")
            length = response.headers.get("Content-Length")
            if length is not None and int(length) != size:
                raise CacheError("Unexpected length")
            data = response.read(size+1)
            self.stats["bytes"] += len(data)
        if len(data) != size or checksum(data).hexdigest() != digest:
            raise CacheError("Invalid object")
        self.stats["downloads"] += 1
        return self._write(digest, data, pin)

    def store(self, data, *, pin=False):
        """Commit a locally generated object under its own content digest."""
        if type(data) is not bytes or len(data) > min(MAX_OBJECT, self.budget):
            raise CacheError("Invalid generated object")
        digest = checksum(data).hexdigest()
        with self.lock:
            try:
                self._victims(digest, len(data))
                self._write(digest, data, pin)
            except (OSError, sqlite3.Error) as exc:
                raise CacheError(str(exc)) from exc
        return digest

    def _write(self, digest, data, pin):
        size = len(data)
        temp = NamedTemporaryFile(dir=self.objects, prefix="stage-", suffix=".part", delete=False)
        try:
            with temp:
                temp.write(data)
                temp.flush()
                os.fsync(temp.fileno())
            os.replace(temp.name, self.objects / digest)
            self._install(digest, size, pin)
        finally:
            Path(temp.name).unlink(missing_ok=True)
        return data
