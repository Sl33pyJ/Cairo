import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from cairo_core import Library, Services, matches_release, safe_qbit_url, media_title


class CoreTests(unittest.TestCase):
    def test_release_matching_rejects_batches_and_wrong_episode(self):
        self.assertTrue(matches_release("[Group] Show - 03 [1080p]", 3, "Group"))
        for title in ("[Group] Show - 02 [1080p]", "[Group] Show 01-03 [1080p]",
                      "[Group] Show Complete [1080p]", "[Other] Show - 03 [1080p]"):
            self.assertFalse(matches_release(title, 3, "Group"))

    def test_safe_qbit(self):
        self.assertEqual(safe_qbit_url("http://localhost:8080/", "auth/login"),
                         "http://localhost:8080/api/v2/auth/login")
        self.assertEqual(safe_qbit_url("https://example.org", "torrents/info"),
                         "https://example.org/api/v2/torrents/info")
        for url in ("http://example.org", "https://u:p@example.org", "file:///tmp/x",
                    "https://example.org/?token=x"):
            with self.assertRaises(ValueError):
                safe_qbit_url(url, "auth/login")

    def test_library_roundtrip_and_progress(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            lib = Library(root / "library.json")
            media = {"idMal": 123, "title": {"english": "Test"}, "coverImage": {}, "episodes": 12}
            series = lib.follow(media)
            self.assertIs(lib.follow(media), series)
            video = root / "episode.mkv"
            video.write_bytes(b"test")
            ep = lib.link(series, 1, video)
            lib.progress(series, ep, 30, 120)
            restored = Library(root / "library.json")
            self.assertEqual(restored.series[0]["downloads"][0]["playback"]["position"], 30)
            self.assertEqual(restored.series[0]["downloads"][0]["localPath"], str(video.resolve()))
            self.assertEqual((root / "library.json").stat().st_mode & 0o077, 0)
            with self.assertRaises(ValueError):
                lib.link(series, 0, video)

    def test_import_deduplicates_without_overwriting(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            a, b = Library(root / "a.json"), Library(root / "b.json")
            a.follow({"idMal": 1, "title": {"romaji": "A"}})
            b.import_file(a.path)
            b.import_file(a.path)
            self.assertEqual(len(b.series), 1)
            self.assertEqual(media_title({"title": {"romaji": "A"}}), "A")

    def test_discovery_validates_sort_and_variables(self):
        service = Services()
        with patch.object(service, "graphql", return_value={"Page": {"media": [], "pageInfo": {"hasNextPage": False}}}) as call:
            self.assertEqual(service.discover("Test", 2)["media"], [])
            self.assertEqual(call.call_args.args[1]["page"], 2)
        with self.assertRaises(ValueError):
            service.discover(sort="INVALID")

    def test_feed_filters_invalid_hash(self):
        service = Services()
        xml = b'<rss xmlns:n="https://nyaa.si/xmlns/nyaa"><channel><item><title>Show - 03 [1080p]</title><n:infoHash>aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa</n:infoHash><n:seeders>5</n:seeders></item><item><title>Show - 03 [1080p]</title><n:infoHash>bad</n:infoHash></item></channel></rss>'
        with patch.object(service, "request", return_value=xml):
            result = service.releases({"query": "Show", "nextEpisode": 3, "quality": "1080p"})
        self.assertEqual(len(result), 1)
        self.assertEqual(result[0]["seeders"], 5)


if __name__ == "__main__":
    unittest.main()
