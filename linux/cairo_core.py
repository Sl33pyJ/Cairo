"""Portable Cairo library and service clients. Network calls are synchronous; UI runs them in workers."""
from __future__ import annotations

import copy
import http.cookiejar
import json
import os
import re
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request
import uuid
import xml.etree.ElementTree as ET
from pathlib import Path

VERSION = "0.3.12"
VIDEO = {".mp4", ".m4v", ".mov", ".mkv", ".webm", ".avi"}
APPLE_EPOCH = 978307200
FIELDS = """id idMal title { romaji english } coverImage { extraLarge large }
bannerImage genres status episodes averageScore description(asHtml:false)
format season seasonYear duration nextAiringEpisode { episode airingAt }"""


def config_dir():
    return Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config")) / "cairo"


def atomic_json(path, value):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
    fd, tmp = tempfile.mkstemp(dir=path.parent, prefix=".cairo-")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(value, f, ensure_ascii=False, indent=2)
            f.flush()
            os.fsync(f.fileno())
        os.replace(tmp, path)
    finally:
        if os.path.exists(tmp):
            os.unlink(tmp)


def default_library():
    return {"series": [], "preferences": {
        "destination": str(Path.home() / "Videos" / "Anime"),
        "qbitURL": "http://localhost:8080", "username": "admin",
        "clientID": "", "redirectURI": "aniflow://oauth", "interval": 15}}


class Library:
    def __init__(self, path=None):
        self.path = Path(path or config_dir() / "library.json")
        self.data = json.loads(self.path.read_text()) if self.path.exists() else default_library()
        if not isinstance(self.data.get("series"), list):
            raise ValueError("Invalid Cairo library")
        self.data.setdefault("preferences", default_library()["preferences"])

    @property
    def series(self):
        return self.data["series"]

    @property
    def prefs(self):
        return self.data["preferences"]

    def save(self):
        atomic_json(self.path, self.data)

    def follow(self, media):
        mal = media.get("idMal")
        if not mal:
            raise ValueError("This entry has no MyAnimeList ID")
        for item in self.series:
            if str(item.get("malID")) == str(mal):
                return item
        title = media_title(media)
        item = {"id": str(uuid.uuid4()).upper(), "title": title,
                "query": media.get("title", {}).get("romaji") or title,
                "nextEpisode": 1, "watched": 0, "group": "", "quality": "1080p",
                "malID": str(mal), "automatic": False, "downloads": [],
                "watchStatus": "watching", "totalEpisodes": media.get("episodes"),
                "artworkURL": (media.get("coverImage") or {}).get("extraLarge") or
                              (media.get("coverImage") or {}).get("large"),
                "bannerURL": media.get("bannerImage")}
        self.series.append(item)
        self.save()
        return item

    def link(self, series, number, path):
        path = Path(path).expanduser().resolve()
        if not path.is_file() or path.suffix.lower() not in VIDEO or number < 1:
            raise ValueError("Choose an existing video and a positive episode number")
        episodes = series.setdefault("downloads", [])
        ep = next((e for e in episodes if e["number"] == number), None)
        if ep is None:
            ep = {"number": number, "title": "Episode " + str(number), "hash": "local:" + str(uuid.uuid4()),
                  "watched": False, "malSynced": False}
            episodes.append(ep)
        ep["localPath"] = str(path)
        self.save()
        return ep

    def progress(self, series, episode, position, duration):
        if duration > 0 and 0 <= position <= duration:
            episode["playback"] = {"position": position, "duration": duration,
                                   "updated": time.time() - APPLE_EPOCH}
            self.save()

    def import_file(self, path):
        incoming = Library(path).data
        existing = {str(s.get("id")) for s in self.series}
        for item in incoming["series"]:
            if str(item.get("id")) not in existing:
                self.series.append(copy.deepcopy(item))
                existing.add(str(item.get("id")))
        self.save()


def media_title(media):
    title = media.get("title") or {}
    return title.get("english") or title.get("romaji") or "Untitled anime"


def matches_release(title, number, group="", quality="1080p"):
    if number < 1 or (group and ("[" + group + "]").casefold() not in title.casefold()):
        return False
    if quality and quality.casefold() not in title.casefold():
        return False
    if re.search(r"\b(batch|complete)\b|\d\s*[-–~]\s*\d", title, re.I):
        return False
    for pattern in (r"\s-\s*0*(\d{1,4})(?:v\d+)?(?=\s|\[|\(|$)",
                    r"\bS\d{1,2}E0*(\d{1,4})(?:v\d+)?\b",
                    r"\b(?:EP|Episode)\s*0*(\d{1,4})\b"):
        match = re.search(pattern, title, re.I)
        if match:
            return int(match.group(1)) == number
    return False


def safe_qbit_url(base, path):
    url = urllib.parse.urlsplit(base)
    if not url.hostname or url.username or url.password or url.query or url.fragment:
        raise ValueError("Enter a valid qBittorrent Web UI address")
    if url.scheme != "https" and not (url.scheme == "http" and url.hostname in ("localhost", "127.0.0.1", "::1")):
        raise ValueError("Remote qBittorrent connections require HTTPS")
    return base.rstrip("/") + "/api/v2/" + path


class Services:
    def __init__(self):
        self.cookies = http.cookiejar.CookieJar()
        self.http = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(self.cookies))

    def request(self, url, data=None, headers=None, method=None):
        h = {"User-Agent": "Cairo/" + VERSION, **(headers or {})}
        if isinstance(data, dict):
            data = urllib.parse.urlencode(data).encode()
            h["Content-Type"] = "application/x-www-form-urlencoded"
        req = urllib.request.Request(url, data=data, headers=h, method=method)
        try:
            with self.http.open(req, timeout=25) as response:
                return response.read()
        except urllib.error.HTTPError as error:
            raise RuntimeError("HTTP " + str(error.code) + " from " + urllib.parse.urlsplit(url).hostname) from error
        except urllib.error.URLError as error:
            raise RuntimeError(str(error.reason)) from error

    def json(self, url, **kwargs):
        return json.loads(self.request(url, **kwargs))

    def graphql(self, query, variables=None):
        data = json.dumps({"query": query, "variables": variables or {}}).encode()
        response = self.json("https://graphql.anilist.co", data=data, headers={"Content-Type": "application/json"})
        if response.get("errors"):
            raise RuntimeError(response["errors"][0].get("message", "AniList error"))
        return response["data"]

    def discover(self, search="", page=1, genre="", sort="TRENDING_DESC"):
        if sort not in ("TRENDING_DESC", "POPULARITY_DESC", "SCORE_DESC", "START_DATE_DESC"):
            raise ValueError("Invalid sort")
        query = """query($search:String,$page:Int,$genre:String,$sort:[MediaSort]) {
          Page(page:$page,perPage:24) { pageInfo { hasNextPage }
          media(type:ANIME,isAdult:false,search:$search,genre:$genre,sort:$sort) { """ + FIELDS + " } } }"
        return self.graphql(query, {"search": search or None, "page": page,
                                    "genre": genre or None, "sort": [sort]})["Page"]

    def media(self, mal):
        return self.graphql("query($id:Int){Media(idMal:$id,type:ANIME){" + FIELDS +
                            " relations { edges { node { " + FIELDS + " } } }"
                            " recommendations(perPage:12) { nodes { mediaRecommendation { " + FIELDS +
                            " } } } trailer { id site } }}", {"id": int(mal)})["Media"]

    def episode(self, mal, number):
        return self.json("https://api.jikan.moe/v4/anime/" + str(int(mal)) + "/episodes/" + str(int(number)))["data"]

    def skip_times(self, mal, number, duration):
        query = urllib.parse.urlencode([("types", "op"), ("types", "ed"), ("episodeLength", int(duration))])
        result = self.json("https://api.aniskip.com/v2/skip-times/" + str(int(mal)) + "/" +
                           str(int(number)) + "?" + query)
        return [r for r in result.get("results") or []
                if 0 <= r["interval"]["startTime"] < r["interval"]["endTime"] <= duration]

    def comments(self, anilist, episode=None):
        query = """query($id:Int){Page(page:1,perPage:50){
          threads(mediaCategoryId:$id,sort:REPLIED_AT_DESC){id title siteUrl replyCount}}}"""
        threads = self.graphql(query, {"id": int(anilist)})["Page"]["threads"]
        pattern = r"\b(?:episode|ep\.?)\s*0*\d+"
        if episode is not None:
            pattern = r"\b(?:episode|ep\.?)\s*0*" + str(int(episode)) + r"\b"
        return [t for t in threads if bool(re.search(pattern, t["title"], re.I)) == (episode is not None)]

    def releases(self, series):
        q = urllib.parse.urlencode({"page": "rss", "c": "1_2", "f": "0",
            "q": "{} {:02d} {}".format(series["query"], series["nextEpisode"], series.get("quality", "1080p"))})
        root = ET.fromstring(self.request("https://nyaa.si/?" + q))
        ns = "{https://nyaa.si/xmlns/nyaa}"
        result = []
        for item in root.findall(".//item"):
            title = item.findtext("title", "")
            hash_ = item.findtext(ns + "infoHash", "").lower()
            if not re.fullmatch(r"[a-f0-9]{40}", hash_) or not matches_release(
                    title, series["nextEpisode"], series.get("group", ""), series.get("quality", "1080p")):
                continue
            result.append({"title": title, "hash": hash_, "link": "magnet:?xt=urn:btih:" + hash_,
                           "seeders": int(item.findtext(ns + "seeders", "0"))})
        return sorted(result, key=lambda x: -x["seeders"])

    def comments_replies(self, thread, page=1):
        query = """query($id:Int,$page:Int){Page(page:$page,perPage:25){
          pageInfo{hasNextPage} threadComments(threadId:$id){id comment(asHtml:false)
          createdAt likeCount user{name}}}}"""
        return self.graphql(query, {"id": int(thread), "page": int(page)})["Page"]

    def latest_release(self, include_preview=False):
        releases = self.json("https://api.github.com/repos/Sl33pyJ/Cairo/releases?per_page=20")
        return next((r for r in releases if not r.get("draft") and
                     (include_preview or not r.get("prerelease"))), None)

    def mal_token(self, fields):
        return self.json("https://myanimelist.net/v1/oauth2/token", data=fields)

    def mark_mal(self, mal, number, token):
        if not str(mal).isdigit() or not token:
            raise ValueError("Connect MyAnimeList and set a MAL ID first")
        headers = {"Authorization": "Bearer " + token}
        base = "https://api.myanimelist.net/v2/anime/" + str(int(mal))
        current = self.json(base + "?fields=my_list_status", headers=headers)
        watched = (current.get("my_list_status") or {}).get("num_episodes_watched", 0)
        return self.json(base + "/my_list_status", method="PUT",
                         data={"num_watched_episodes": max(int(watched), int(number))}, headers=headers)

    def qbit_login(self, prefs, password):
        base = prefs["qbitURL"]
        result = self.request(safe_qbit_url(base, "auth/login"),
                              data={"username": prefs["username"], "password": password},
                              headers={"Referer": base})
        if result.strip() not in (b"Ok.", b""):
            raise RuntimeError("qBittorrent rejected the login")

    def qbit_add(self, prefs, password, release, folder):
        self.qbit_login(prefs, password)
        result = self.request(safe_qbit_url(prefs["qbitURL"], "torrents/add"),
                              data={"urls": release["link"], "savepath": str(folder), "autoTMM": "false"},
                              headers={"Referer": prefs["qbitURL"]})
        if result.strip() not in (b"Ok.", b""):
            raise RuntimeError("Check qBittorrent for the transfer result")

    def torrents(self, prefs, password):
        self.qbit_login(prefs, password)
        return self.json(safe_qbit_url(prefs["qbitURL"], "torrents/info"))


class MALAuthorization:
    """Loopback OAuth callback with a state check and MAL's plain PKCE method."""
    def __init__(self, client_id, port=8765):
        import secrets
        from http.server import BaseHTTPRequestHandler, HTTPServer
        if not client_id.strip():
            raise ValueError("Enter your MyAnimeList client ID")
        self.state = secrets.token_urlsafe(32)
        self.verifier = secrets.token_urlsafe(64)
        self.code = None
        owner = self
        class Handler(BaseHTTPRequestHandler):
            def do_GET(self):
                parts = urllib.parse.urlsplit(self.path)
                params = urllib.parse.parse_qs(parts.query)
                valid = parts.path == "/oauth" and params.get("state", [""])[0] == owner.state
                if valid:
                    owner.code = params.get("code", [None])[0]
                self.send_response(200 if valid and owner.code else 400)
                self.end_headers()
                self.wfile.write(b"Cairo authorization complete. You can close this tab." if owner.code else b"Invalid authorization.")
            def log_message(self, *args):
                pass
        self.server = HTTPServer(("127.0.0.1", port), Handler)
        self.server.timeout = 120
        self.redirect = "http://127.0.0.1:" + str(self.server.server_port) + "/oauth"
        self.client_id = client_id.strip()
        self.url = "https://myanimelist.net/v1/oauth2/authorize?" + urllib.parse.urlencode({
            "response_type": "code", "client_id": self.client_id, "redirect_uri": self.redirect,
            "code_challenge": self.verifier, "code_challenge_method": "plain", "state": self.state})

    def complete(self):
        try:
            self.server.handle_request()
        finally:
            self.server.server_close()
        if not self.code:
            raise RuntimeError("Authorization timed out or was rejected")
        return Services().mal_token({"client_id": self.client_id, "code": self.code,
            "code_verifier": self.verifier, "grant_type": "authorization_code", "redirect_uri": self.redirect})
