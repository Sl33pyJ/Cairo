"""Bounded cache for downloaded artwork. It never traverses media folders."""
from collections import OrderedDict
from hashlib import sha256
from pathlib import Path
import os
import re
import tempfile
import threading
import time

HASH_NAME = re.compile(r"[0-9a-f]{64}\.img")


class ArtworkCache:
    def __init__(self, root=None):
        base = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache"))
        self.root = Path(root) if root else base / "cairo" / "artwork-v1"
        self.lock = threading.RLock()
        self.memory = OrderedDict()
        self.memory_limit = 64 * 1024 * 1024
        self.disk_limit = 256 * 1024 * 1024
        self.generation = 0
        self.pending = {}
        self.writes = 0
        self.processing = threading.BoundedSemaphore(4)

    def files(self):
        if self.root.is_symlink() or self.root.parent.is_symlink():
            return []
        try:
            return [p for p in self.root.iterdir()
                    if HASH_NAME.fullmatch(p.name) and not p.is_symlink() and p.is_file()]
        except OSError:
            return []

    def size(self):
        total = 0
        for path in self.files():
            try:
                total += path.stat().st_size
            except OSError:
                pass
        return total

    def clean_expired(self, now=None):
        """Remove only old generated artwork and abandoned temporary writes."""
        now = time.time() if now is None else now
        removed = 0
        with self.lock:
            if self.root.is_symlink() or self.root.parent.is_symlink():
                return removed
            try:
                entries = list(self.root.iterdir())
            except OSError:
                return removed
            for path in entries:
                partial = bool(re.fullmatch(r"artwork-[a-z0-9_]{8}\.part", path.name))
                if not partial and not HASH_NAME.fullmatch(path.name):
                    continue
                try:
                    if path.is_symlink() or not path.is_file():
                        continue
                    if now - path.stat().st_mtime <= (86400 if partial else 30 * 86400):
                        continue
                    path.unlink()
                    removed += 1
                except OSError:
                    pass
        return removed

    def optimize(self):
        with self.lock:
            self.memory.clear()
            self.trim_disk()

    def trim_disk(self):
        with self.lock:
            files = []
            for path in self.files():
                try:
                    stat = path.stat()
                    files.append((stat.st_mtime, stat.st_size, path))
                except OSError:
                    pass
            total = sum(size for _, size, _ in files)
            for _, size, path in sorted(files):
                if total <= self.disk_limit:
                    break
                try:
                    path.unlink()
                    total -= size
                except OSError:
                    pass

    def clear(self):
        with self.lock:
            self.generation += 1
            self.memory.clear()
            failures = 0
            files = self.files()
            if not self.root.is_symlink() and not self.root.parent.is_symlink():
                try:
                    files += [p for p in self.root.iterdir()
                              if re.fullmatch(r"artwork-[a-z0-9_]{8}\.part", p.name)
                              and not p.is_symlink() and p.is_file()]
                except OSError:
                    pass
            for path in files:
                try:
                    path.unlink()
                except OSError:
                    failures += 1
            return failures

    def get(self, url, fetch):
        key = sha256(url.encode()).hexdigest()
        with self.lock:
            if key in self.memory:
                self.memory.move_to_end(key)
                return self.memory[key]
            if key in self.pending:
                event = self.pending[key]
                owner = False
            else:
                event = self.pending[key] = threading.Event()
                owner = True
            generation = self.generation
        if not owner:
            event.wait(30)
            with self.lock:
                return self.memory.get(key)
        try:
            path = self.root / (key + ".img")
            data = None
            if not self.root.is_symlink() and not self.root.parent.is_symlink() and not path.is_symlink():
                try:
                    data = path.read_bytes()
                    os.utime(path, None, follow_symlinks=False)
                except OSError:
                    pass
            if not data:
                data = fetch(url)
            if not data or len(data) > 20 * 1024 * 1024 or not self.is_image(data):
                return None
            with self.lock:
                if generation != self.generation:
                    return data
                self.memory[key] = data
                while self.memory and sum(map(len, self.memory.values())) > self.memory_limit:
                    self.memory.popitem(last=False)
                if not self.root.is_symlink() and not self.root.parent.is_symlink() and not path.exists():
                    try:
                        self.root.mkdir(parents=True, exist_ok=True)
                        fd, temporary = tempfile.mkstemp(prefix="artwork-", suffix=".part", dir=self.root)
                        try:
                            with os.fdopen(fd, "wb") as stream:
                                stream.write(data)
                            os.replace(temporary, path)
                        finally:
                            if os.path.exists(temporary):
                                os.unlink(temporary)
                        self.writes += 1
                        if self.writes % 12 == 0:
                            self.trim_disk()
                    except OSError:
                        pass
            return data
        finally:
            with self.lock:
                if self.pending.get(key) is event:
                    self.pending.pop(key, None)
                event.set()

    @staticmethod
    def is_image(data):
        return (data.startswith((b"\xff\xd8\xff", b"\x89PNG\r\n\x1a\n", b"GIF87a", b"GIF89a"))
                or (data.startswith(b"RIFF") and data[8:12] == b"WEBP")
                or (data[4:8] == b"ftyp" and data[8:12] in (b"avif", b"avis")))
