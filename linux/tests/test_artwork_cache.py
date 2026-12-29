import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from artwork_cache import ArtworkCache


class ArtworkCacheTests(unittest.TestCase):
    def test_clear_only_generated_files(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder) / "artwork-v1"
            root.mkdir()
            media = root / "episode.mkv"
            media.write_bytes(b"video")
            target = Path(folder) / "outside.jpg"
            target.write_bytes(b"original")
            link = root / ("b" * 64 + ".img")
            link.symlink_to(target)
            cache = ArtworkCache(root)
            image = root / ("a" * 64 + ".img")
            image.write_bytes(b"cached")
            partial = root / "artwork-abcdefgh.part"
            partial.write_bytes(b"partial")
            self.assertEqual(cache.clear(), 0)
            self.assertFalse(image.exists())
            self.assertFalse(partial.exists())
            self.assertTrue(media.exists())
            self.assertTrue(link.is_symlink())
            self.assertEqual(target.read_bytes(), b"original")

    def test_fetch_reuses_disk_and_rejects_non_images(self):
        with tempfile.TemporaryDirectory() as folder:
            cache = ArtworkCache(Path(folder) / "artwork-v1")
            data = b"\x89PNG\r\n\x1a\n" + b"example"
            self.assertEqual(cache.get("https://example.test/a", lambda _: data), data)
            cache.memory.clear()
            self.assertEqual(cache.get("https://example.test/a", lambda _: self.fail("unexpected fetch")), data)
            self.assertIsNone(cache.get("https://example.test/b", lambda _: b"<html>error</html>"))
            self.assertEqual(len(cache.files()), 1)


def test_expired_cleanup_preserves_unknown_and_recent_files(tmp_path):
    import os
    from artwork_cache import ArtworkCache
    root = tmp_path / "artwork-v1"
    root.mkdir()
    old = root / ("a" * 64 + ".img")
    recent = root / ("b" * 64 + ".img")
    unknown = root / "personal.img"
    for path in (old, recent, unknown):
        path.write_bytes(b"x")
    for path in (old, unknown):
        os.utime(path, (1, 1))
    assert ArtworkCache(root).clean_expired(now=40 * 86400) == 1
    assert not old.exists()
    assert recent.exists() and unknown.exists()
