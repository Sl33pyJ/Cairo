#!/usr/bin/env python3
"""Cairo for Linux — native Qt desktop client."""
from __future__ import annotations

import os
import copy
import json
import shutil
import subprocess
import sys
import time
from pathlib import Path
from urllib.parse import urlsplit

from PySide6.QtCore import Qt, QObject, Signal, Slot, QRunnable, QThreadPool, QTimer, QSize, QUrl, QSettings, QPropertyAnimation, Property
from PySide6.QtGui import QAction, QColor, QIcon, QPainter, QPixmap, QDesktopServices, QKeySequence, QShortcut
from PySide6.QtWidgets import (QApplication, QMainWindow, QWidget, QVBoxLayout, QHBoxLayout, QLabel,
    QPushButton, QToolButton, QLineEdit, QComboBox, QScrollArea, QStackedWidget, QFrame, QGridLayout,
    QSystemTrayIcon, QMenu, QFileDialog, QInputDialog, QMessageBox, QCheckBox, QSlider, QSpinBox,
    QFormLayout, QDialog, QTabWidget, QListWidget, QListWidgetItem, QProgressBar, QAbstractButton,
    QStyle, QSizePolicy, QGraphicsOpacityEffect)
from PySide6.QtMultimedia import QMediaPlayer, QAudioOutput
from PySide6.QtMultimediaWidgets import QVideoWidget
from cairo_core import Library, Services, MALAuthorization, VERSION, VIDEO, media_title, atomic_json


class Signals(QObject):
    done = Signal(object)
    failed = Signal(str)


class Job(QRunnable):
    def __init__(self, fn):
        super().__init__()
        self.fn, self.signals = fn, Signals()

    def run(self):
        try:
            self.signals.done.emit(self.fn())
        except Exception as exc:
            self.signals.failed.emit(str(exc))


class Switch(QAbstractButton):
    """Draggable switch with a spring-like overshoot."""
    def __init__(self, text, checked=False, parent=None):
        super().__init__(parent)
        self.setText(text)
        self.setCheckable(True)
        self.setChecked(checked)
        self.setCursor(Qt.CursorShape.PointingHandCursor)
        self._position = 1.0 if checked else 0.0
        self._start = None
        self.anim = QPropertyAnimation(self, b"position", self)
        self.anim.setDuration(270)
        from PySide6.QtCore import QEasingCurve
        self.anim.setEasingCurve(QEasingCurve.Type.OutBack)
        self.toggled.connect(self.snap)

    def get_position(self):
        return self._position

    def set_position(self, value):
        self._position = value
        self.update()

    position = Property(float, get_position, set_position)

    def sizeHint(self):
        return QSize(self.fontMetrics().horizontalAdvance(self.text()) + 64, 34)

    def snap(self, checked):
        self.anim.stop()
        self.anim.setStartValue(self._position)
        self.anim.setEndValue(1.0 if checked else 0.0)
        self.anim.start()

    def mousePressEvent(self, e):
        self._start = e.position().x()
        super().mousePressEvent(e)

    def mouseReleaseEvent(self, e):
        if self._start is not None and abs(e.position().x() - self._start) > 8:
            self.setDown(False)
            self.setChecked(e.position().x() > self.width() - 23)
            self._start = None
            return
        self._start = None
        super().mouseReleaseEvent(e)

    def paintEvent(self, event):
        p = QPainter(self)
        p.setRenderHint(QPainter.RenderHint.Antialiasing)
        p.setPen(self.palette().color(self.foregroundRole()))
        p.drawText(0, 0, self.width() - 50, self.height(), Qt.AlignmentFlag.AlignVCenter, self.text())
        from PySide6.QtCore import QRectF
        x, y = self.width() - 42, (self.height() - 22) / 2
        p.setPen(Qt.PenStyle.NoPen)
        p.setBrush(QColor("#aab5c5") if self.isChecked() else QColor("#52565e"))
        p.drawRoundedRect(QRectF(x, y, 40, 22), 11, 11)
        p.setBrush(QColor("white"))
        p.drawEllipse(QRectF(x + 3 + 18 * max(0, min(1, self._position)), y + 3, 16, 16))


def button(text, fn):
    b = QPushButton(text)
    b.clicked.connect(fn)
    return b


def label(text, style=""):
    w = QLabel(text)
    w.setWordWrap(True)
    if style:
        w.setObjectName(style)
    return w


def panel():
    w = QFrame()
    w.setObjectName("panel")
    return w


class Player(QWidget):
    closed = Signal()
    nextEpisode = Signal()

    def __init__(self, library, series, episode, parent=None):
        super().__init__(parent)
        self.library, self.series, self.ep = library, series, episode
        self.skips = []
        self.last_save = 0
        self.settings = QSettings("Sleepy Builds", "Cairo")
        self.auto_skip = self.settings.value("player/autoSkip", False, type=bool)
        self.auto_next = self.settings.value("player/autoNext", False, type=bool)
        self.player = QMediaPlayer(self)
        self.audio = QAudioOutput(self)
        self.video = QVideoWidget()
        self.video.setMinimumHeight(280)
        self.player.setAudioOutput(self.audio)
        self.player.setVideoOutput(self.video)
        layout = QVBoxLayout(self)
        layout.addWidget(self.video, 1)
        self.slider = QSlider(Qt.Orientation.Horizontal)
        self.slider.sliderMoved.connect(self.player.setPosition)
        layout.addWidget(self.slider)
        row = QHBoxLayout()
        row.addWidget(button("Play / pause", self.toggle))
        row.addWidget(button("−10s", lambda: self.seek(-10000)))
        row.addWidget(button("+10s", lambda: self.seek(10000)))
        row.addWidget(button("Mute", lambda: self.audio.setMuted(not self.audio.isMuted())))
        self.skip = button("Skip", self.skip_current)
        self.skip.hide()
        row.addWidget(self.skip)
        row.addWidget(button("Fullscreen", self.fullscreen))
        row.addWidget(button("Pop out", self.popout))
        row.addWidget(button("Close", self.close_player))
        layout.addLayout(row)
        opts = QHBoxLayout()
        for text, attr in (("Auto skip", "auto_skip"), ("Auto next", "auto_next")):
            sw = Switch(text, getattr(self, attr))
            def changed(v, a=attr):
                setattr(self, a, v)
                self.settings.setValue("player/" + ("autoSkip" if a == "auto_skip" else "autoNext"), v)
            sw.toggled.connect(changed)
            opts.addWidget(sw)
        layout.addLayout(opts)
        self.player.durationChanged.connect(self.duration)
        self.player.positionChanged.connect(self.position)
        self.player.mediaStatusChanged.connect(self.status)
        self.player.errorOccurred.connect(lambda _, msg: QMessageBox.warning(self, "Playback", msg))
        self.player.setSource(QUrl.fromLocalFile(episode["localPath"]))
        self.player.play()
        self._popup = None

    def duration(self, value):
        self.slider.setRange(0, max(0, value))
        progress = self.ep.get("playback") or {}
        if value and not self.last_save and 0 < progress.get("position", 0) < value / 1000 * .95:
            self.player.setPosition(int(progress["position"] * 1000))
        if value and self.series.get("malID"):
            job = Job(lambda: Services().skip_times(self.series["malID"], self.ep["number"], value / 1000))
            job.signals.done.connect(self.set_skips)
            QThreadPool.globalInstance().start(job)

    def set_skips(self, skips):
        self.skips = skips

    def position(self, value):
        if not self.slider.isSliderDown():
            self.slider.setValue(value)
        duration = self.player.duration()
        if duration and time.monotonic() - self.last_save > 5:
            self.library.progress(self.series, self.ep, value / 1000, duration / 1000)
            self.last_save = time.monotonic()
        current = next((s for s in self.skips if s["interval"]["startTime"] <= value / 1000 < s["interval"]["endTime"]), None)
        self.current_skip = current
        self.skip.setVisible(bool(current))
        if current:
            self.skip.setText("Skip opening" if current["skipType"] == "op" else "Skip ending")
            if self.auto_skip:
                self.skip_current()

    def skip_current(self):
        if getattr(self, "current_skip", None):
            self.player.setPosition(int(self.current_skip["interval"]["endTime"] * 1000))

    def status(self, status):
        if status == QMediaPlayer.MediaStatus.EndOfMedia and self.auto_next:
            self.nextEpisode.emit()

    def toggle(self):
        if self.player.playbackState() == QMediaPlayer.PlaybackState.PlayingState:
            self.player.pause()
        else:
            self.player.play()

    def seek(self, delta):
        self.player.setPosition(max(0, min(self.player.duration(), self.player.position() + delta)))

    def fullscreen(self):
        self.video.setFullScreen(not self.video.isFullScreen())

    def popout(self):
        if self._popup:
            self._popup.raise_()
            return
        self._popup = QDialog(self.window())
        self._popup.setWindowTitle("Cairo Player")
        self._popup.resize(960, 600)
        layout = QVBoxLayout(self._popup)
        # Reparent the existing player so playback continues.
        self.setParent(self._popup)
        layout.addWidget(self)
        self._popup.finished.connect(lambda _: self.close_player())
        self._popup.show()

    def close_player(self):
        duration = self.player.duration()
        if duration:
            self.library.progress(self.series, self.ep, self.player.position() / 1000, duration / 1000)
        self.player.stop()
        if self._popup:
            popup, self._popup = self._popup, None
            popup.hide()
            popup.deleteLater()
        self.closed.emit()


class CairoWindow(QMainWindow):
    def __init__(self):
        super().__init__()
        self.setWindowTitle("Cairo")
        self.resize(1120, 760)
        self.settings = QSettings("Sleepy Builds", "Cairo")
        self.library = Library()
        self.services = Services()
        self.pool = QThreadPool.globalInstance()
        self.jobs = set()
        self.callbacks = {}
        self.pages = []
        self.index = -1
        self.player = None
        self.password = ""
        self.mal_token = ""
        if self.settings.value("credentials/keyring", False, type=bool) and shutil.which("secret-tool"):
            try:
                result = subprocess.run(["secret-tool", "lookup", "service", "cairo", "account", "qbit"],
                                        capture_output=True, text=True, timeout=5)
                if result.returncode == 0:
                    self.password = result.stdout.removesuffix(chr(10))
            except (OSError, subprocess.TimeoutExpired):
                pass
        self.auto_busy = False
        self.last_auto = 0
        self.images = {}
        self.root = QWidget()
        self.setCentralWidget(self.root)
        outer = QVBoxLayout(self.root)
        outer.setContentsMargins(12, 12, 12, 12)
        top = QHBoxLayout()
        top.addWidget(button("←", lambda: self.history(-1)))
        top.addWidget(button("→", lambda: self.history(1)))
        top.addWidget(label("Cairo", "brand"))
        top.addStretch()
        top.addWidget(button("Settings", self.settings_page))
        outer.addLayout(top)
        body = QHBoxLayout()
        self.rail = QVBoxLayout()
        side = QFrame()
        side.setFixedWidth(185)
        side.setLayout(self.rail)
        for name, fn in (("Discover", self.discover), ("Library", self.library_page),
                         ("Schedule", self.schedule), ("Downloads", self.downloads)):
            self.rail.addWidget(button(name, fn))
        self.rail.addWidget(label("CONTINUE WATCHING", "muted"))
        self.continue_list = QVBoxLayout()
        self.rail.addLayout(self.continue_list)
        self.rail.addStretch()
        body.addWidget(side)
        self.stack = QStackedWidget()
        body.addWidget(self.stack, 1)
        outer.addLayout(body, 1)
        self.apply_theme()
        self.refresh_continue()
        self.discover()
        self.timer = QTimer(self)
        self.timer.setInterval(60000)
        self.timer.timeout.connect(self.background_tick)
        self.timer.start()
        self.update_timer = QTimer(self)
        self.update_timer.setInterval(3600000)
        self.update_timer.timeout.connect(self.update_tick)
        self.update_timer.start()
        QTimer.singleShot(5000, self.update_tick)
        for key, delta in (("Alt+Left", -1), ("Alt+Right", 1)):
            shortcut = QShortcut(QKeySequence(key), self)
            shortcut.activated.connect(lambda d=delta: self.history(d))

    def background_tick(self):
        if not self.settings.value("automation/enabled", False, type=bool) or self.auto_busy:
            return
        interval = max(1, int(self.library.prefs.get("interval", 15))) * 60
        if time.monotonic() - self.last_auto < interval:
            return
        self.last_auto = time.monotonic()
        candidates = [copy.deepcopy(s) for s in self.library.series if s.get("automatic")]
        if not candidates:
            return
        self.auto_busy = True
        prefs, password = copy.deepcopy(self.library.prefs), self.password
        def check():
            service = Services()
            transfers = service.torrents(prefs, password)
            hashes = {t.get("hash", "").lower() for t in transfers}
            linked, added = [], []
            for series in candidates:
                for ep in series.get("downloads", []):
                    transfer = next((t for t in transfers if t.get("hash", "").lower() == ep.get("hash", "").lower()), None)
                    if transfer and transfer.get("progress", 0) >= 1:
                        path = self.resolve_video(transfer.get("content_path", ""))
                        if path:
                            linked.append((series["id"], ep["number"], str(path)))
                if any(e["number"] == series["nextEpisode"] for e in series.get("downloads", [])):
                    continue
                releases = service.releases(series)
                release = next((r for r in releases if r["hash"] not in hashes), None)
                if release:
                    folder = Path(prefs["destination"]) / series["title"].replace("/", "_")
                    folder.mkdir(parents=True, exist_ok=True)
                    service.qbit_add(prefs, password, release, folder)
                    hashes.add(release["hash"])
                    added.append((series["id"], series["nextEpisode"], release))
            return linked, added
        def done(result):
            linked, added = result
            for sid, number, release in added:
                series = next((s for s in self.library.series if s["id"] == sid), None)
                if series:
                    self.record_transfer(series, number, release)

            self.auto_busy = False
            for sid, number, path in linked:
                series = next((s for s in self.library.series if s["id"] == sid), None)
                if series:
                    ep = next((e for e in series.get("downloads", []) if e["number"] == number), None)
                    if ep and not ep.get("localPath"):
                        ep["localPath"] = path
            self.library.save()
            self.refresh_continue()
        def failed(message):
            self.auto_busy = False
            self.statusBar().showMessage("Automatic checks: " + message, 15000)
        self.work(check, done, failed)

    def record_transfer(self, series, number, release):
        episodes = series.setdefault("downloads", [])
        if not any(e["number"] == number for e in episodes):
            episodes.append({"number": number, "title": "Episode " + str(number),
                             "hash": release["hash"], "watched": False, "malSynced": False})
        self.library.save()

    @staticmethod
    def resolve_video(path):
        if not path:
            return None
        root = Path(path)
        if root.is_file() and root.suffix.lower() in VIDEO:
            return root
        if root.is_dir():
            videos = [p for p in root.rglob("*") if p.is_file() and not p.is_symlink()
                      and p.suffix.lower() in VIDEO and "sample" not in p.name.lower()]
            return videos[0] if len(videos) == 1 else None
        return None

    def update_tick(self):
        if not self.settings.value("updates/automatic", True, type=bool):
            return
        interval = int(self.settings.value("updates/days", 7)) * 86400
        last = float(self.settings.value("updates/last", 0))
        if time.time() - last >= interval:
            self.check_updates(False)

    def check_updates(self, manual=True):
        preview = self.settings.value("updates/preview", True, type=bool)
        def done(release):
            self.settings.setValue("updates/last", time.time())
            tag = (release or {}).get("tag_name", "").lstrip("v")
            try:
                newer = tuple(map(int, tag.split("."))) > tuple(map(int, VERSION.split(".")))
            except ValueError:
                newer = False
            if newer:
                self.tray_message("Cairo update available", "Open Settings → Updates to view " + tag)
                if manual and QMessageBox.question(self, "Update available", "Open release " + tag + "?") == QMessageBox.StandardButton.Yes:
                    QDesktopServices.openUrl(QUrl(release["html_url"]))
            elif manual:
                QMessageBox.information(self, "Updates", "Cairo is up to date.")
        self.work(lambda: Services().latest_release(preview), done, self.error if manual else lambda _: None)

    def tray_message(self, title, message):
        if getattr(self, "tray", None) and self.tray.isVisible():
            self.tray.showMessage(title, message)
        else:
            self.statusBar().showMessage(title + " · " + message, 12000)

    def apply_theme(self):
        bg = self.settings.value("background", "#17191e")
        accent = self.settings.value("accent", "#aab5c5")
        transparency = int(self.settings.value("transparency", 10))
        self.setWindowOpacity(1 - min(50, max(0, transparency)) / 100)
        self.setStyleSheet("""
          QWidget {background: %s; color:#f1f3f6; font-size:14px;}
          QFrame#panel {background:rgba(125,135,150,26); border:1px solid rgba(200,210,225,65); border-radius:14px;}
          QLabel#brand {font-size:26px; font-weight:700;}
          QLabel#heading {font-size:25px; font-weight:700;}
          QLabel#muted {color:#adb5c2; font-size:11px; font-weight:600;}
          QPushButton,QToolButton {background:rgba(130,140,155,40); border:1px solid rgba(200,210,225,50); border-radius:9px; padding:8px 12px;}
          QPushButton:hover,QToolButton:hover {border-color:%s; background:rgba(150,160,175,65);}
          QLineEdit,QComboBox,QSpinBox,QListWidget {background:rgba(110,120,135,40); border:1px solid #525762; border-radius:7px; padding:6px;}
          QScrollArea {border:0;} QSlider::handle:horizontal {background:%s; width:15px; border-radius:7px;}
        """ % (bg, accent, accent))

    def work(self, fn, done, failed=None):
        job = Job(fn)
        self.jobs.add(job)
        self.callbacks[job.signals] = (job, done, failed or self.error)
        job.signals.done.connect(self.job_finished, Qt.ConnectionType.QueuedConnection)
        job.signals.failed.connect(self.job_failed, Qt.ConnectionType.QueuedConnection)
        self.pool.start(job)

    @Slot(object)
    def job_finished(self, value):
        job, done, _ = self.callbacks.pop(self.sender())
        self.jobs.discard(job)
        done(value)

    @Slot(str)
    def job_failed(self, message):
        job, _, failed = self.callbacks.pop(self.sender())
        self.jobs.discard(job)
        failed(message)

    def error(self, msg):
        QMessageBox.warning(self, "Cairo", msg)

    def new_page(self, title):
        scroll = QScrollArea()
        scroll.setWidgetResizable(True)
        content = QWidget()
        layout = QVBoxLayout(content)
        layout.setContentsMargins(18, 12, 18, 18)
        layout.addWidget(label(title, "heading"))
        scroll.setWidget(content)
        while len(self.pages) > self.index + 1:
            old = self.pages.pop()
            self.stack.removeWidget(old)
            old.deleteLater()
        self.pages.append(scroll)
        self.index = len(self.pages) - 1
        self.stack.addWidget(scroll)
        self.stack.setCurrentWidget(scroll)
        return layout

    def history(self, delta):
        idx = self.index + delta
        if 0 <= idx < len(self.pages):
            self.index = idx
            self.stack.setCurrentWidget(self.pages[idx])

    def image(self, url, target, width, height):
        if not url or urlsplit(url).scheme != "https":
            return
        def display(data):
            if not target.isVisible() and target.parent() is None:
                return
            pix = QPixmap()
            if pix.loadFromData(data):
                target.setPixmap(pix.scaled(width, height, Qt.AspectRatioMode.KeepAspectRatioByExpanding,
                                            Qt.TransformationMode.SmoothTransformation))
                target.setFixedSize(width, height)
                target.setScaledContents(False)
        if url in self.images:
            display(self.images[url])
        else:
            def loaded(data):
                self.images[url] = data
                try:
                    display(data)
                except RuntimeError:
                    pass
            self.work(lambda: Services().request(url), loaded, lambda _: None)

    def refresh_continue(self):
        while self.continue_list.count():
            item = self.continue_list.takeAt(0)
            if item.widget():
                item.widget().deleteLater()
        entries = []
        for series in self.library.series:
            for ep in series.get("downloads", []):
                p = ep.get("playback") or {}
                if not ep.get("watched") and p.get("duration", 0) > 0 and 0 < p.get("position", 0) < p["duration"] * .95 and Path(ep.get("localPath") or "/nonexistent").is_file():
                    entries.append((p.get("updated", 0), series, ep))
        for _, series, ep in sorted(entries, key=lambda x: -x[0])[:8]:
            self.continue_list.addWidget(button(series["title"] + " · " + str(ep["number"]),
                                                lambda s=series, e=ep: self.play(s, e)))

    def discover(self):
        layout = self.new_page("Discover")
        row = QHBoxLayout()
        search = QLineEdit()
        search.setPlaceholderText("Search anime")
        genre = QComboBox()
        genre.addItems(["All genres", "Action", "Adventure", "Comedy", "Drama", "Fantasy", "Romance", "Sci-Fi", "Slice of Life", "Sports"])
        row.addWidget(search)
        row.addWidget(genre)
        layout.addLayout(row)
        results = QGridLayout()
        layout.addLayout(results)
        state = {"page": 1, "token": 0}
        more = button("Load more", lambda: load(True))
        layout.addWidget(more)
        def load(append=False):
            if not append:
                state["page"] = 1
                state["token"] += 1
                while results.count():
                    item = results.takeAt(0)
                    if item.widget():
                        item.widget().deleteLater()
            token = state["token"]
            page = state["page"]
            term, g = search.text().strip(), genre.currentText()
            more.setEnabled(False)
            def loaded(data):
                if token != state["token"]:
                    return
                offset = (page - 1) * 24
                for i, media in enumerate(data["media"]):
                    card = QFrame()
                    card.setObjectName("panel")
                    box = QVBoxLayout(card)
                    art = QLabel()
                    art.setFixedSize(130, 180)
                    box.addWidget(art)
                    box.addWidget(button(media_title(media), lambda m=media: self.detail(m)))
                    results.addWidget(card, (offset + i) // 4, (offset + i) % 4)
                    self.image((media.get("coverImage") or {}).get("extraLarge"), art, 130, 180)
                state["page"] = page + 1
                more.setEnabled(data["pageInfo"]["hasNextPage"])
            self.work(lambda: Services().discover(term, page, "" if g == "All genres" else g), loaded)
        search.returnPressed.connect(lambda: load())
        genre.currentIndexChanged.connect(lambda _: load())
        row.addWidget(button("Search", lambda: load()))
        load()

    def library_page(self):
        layout = self.new_page("Library")
        layout.addWidget(button("Import Cairo library", self.import_library))
        for series in sorted(self.library.series, key=lambda x: x["title"].casefold()):
            layout.addWidget(button(series["title"], lambda s=series: self.series_detail(s)))
        layout.addStretch()

    def import_library(self):
        path, _ = QFileDialog.getOpenFileName(self, "Import Cairo library JSON", "", "JSON (*.json)")
        if path:
            try:
                self.library.import_file(path)
                self.library_page()
            except Exception as exc:
                self.error(str(exc))

    def detail(self, media):
        layout = self.new_page(media_title(media))
        layout.addWidget(label("Loading series information…"))
        def loaded(data):
            self.fill_detail(layout, data, None)
        self.work(lambda: Services().media(media["idMal"]) if media.get("idMal") else media, loaded)

    def series_detail(self, series):
        layout = self.new_page(series["title"])
        self.fill_detail(layout, {"idMal": series.get("malID"), "title": {"english": series["title"]},
                                  "episodes": series.get("totalEpisodes"), "coverImage": {"extraLarge": series.get("artworkURL")}}, series)
        if str(series.get("malID", "")).isdigit():
            self.work(lambda: Services().media(series["malID"]), lambda m: self.fill_metadata(layout, m), lambda _: None)

    def fill_metadata(self, layout, media):
        layout.insertWidget(1, label((media.get("description") or "").replace("<br>", "\n")))
        for edge in (media.get("relations") or {}).get("edges", [])[:8]:
            node = edge["node"]
            if node.get("idMal"):
                layout.addWidget(button("Related · " + media_title(node), lambda n=node: self.detail(n)))
        for node in (media.get("recommendations") or {}).get("nodes", [])[:8]:
            rec = node.get("mediaRecommendation")
            if rec and rec.get("idMal"):
                layout.addWidget(button("Recommended · " + media_title(rec), lambda n=rec: self.detail(n)))
        trailer = media.get("trailer") or {}
        if trailer.get("site") == "youtube" and trailer.get("id"):
            layout.addWidget(button("Watch trailer", lambda: QDesktopServices.openUrl(QUrl("https://www.youtube.com/watch?v=" + trailer["id"]))))
        if media.get("id"):
            layout.addWidget(button("AniList comments", lambda: self.comments(media["id"])))

    def fill_detail(self, layout, media, series):
        if series is None and media.get("idMal"):
            layout.addWidget(button("Add to library", lambda: self.follow(media)))
        layout.addWidget(label(" · ".join(media.get("genres") or []), "muted"))
        if media.get("description"):
            layout.addWidget(label(media["description"].replace("<br>", "\n")))
        if series is not None:
            layout.addWidget(button("Edit series", lambda: self.edit_series(series)))
            layout.addWidget(button("Link local video", lambda: self.link(series)))
            layout.addWidget(button("Find next release", lambda: self.releases(series)))
            self.episode_controls(layout, series)
        elif media.get("idMal"):
            layout.addWidget(button("Follow to link episodes", lambda: self.follow(media)))
        self.fill_metadata(layout, media)

    def follow(self, media):
        try:
            self.series_detail(self.library.follow(media))
        except Exception as exc:
            self.error(str(exc))

    def episode_controls(self, layout, series):
        layout.addWidget(label("Episodes", "heading"))
        ranges = QComboBox()
        count = min(5000, max(series.get("totalEpisodes") or 0, max((e["number"] for e in series.get("downloads", [])), default=0), series.get("nextEpisode", 1)))
        for start in range(1, count + 1, 20):
            ranges.addItem("{}–{}".format(start, min(start + 19, count)), start)
        layout.addWidget(ranges)
        area = QVBoxLayout()
        layout.addLayout(area)
        def render():
            while area.count():
                item = area.takeAt(0)
                if item.widget():
                    item.widget().deleteLater()
            start = ranges.currentData() or 1
            for n in range(start, min(start + 20, count + 1)):
                ep = next((e for e in series.get("downloads", []) if e["number"] == n), None)
                row = QHBoxLayout()
                row.addWidget(label((ep or {}).get("title") or "Episode " + str(n)))
                if ep and ep.get("localPath") and Path(ep["localPath"]).is_file():
                    row.addWidget(button("Play", lambda e=ep: self.play(series, e)))
                    row.addWidget(button("Watched", lambda e=ep: self.watched(series, e)))
                row.addWidget(button("Description", lambda k=n: self.episode_info(series, k)))
                w = QWidget()
                w.setLayout(row)
                area.addWidget(w)
        ranges.currentIndexChanged.connect(lambda _: render())
        render()

    def episode_info(self, series, n):
        if not str(series.get("malID", "")).isdigit():
            self.error("Set a MyAnimeList ID first.")
            return
        self.work(lambda: Services().episode(series["malID"], n),
                  lambda d: QMessageBox.information(self, "Episode " + str(n),
                    (d.get("title") or "") + "\n\n" + (d.get("synopsis") or "No description available.")))

    def edit_series(self, series):
        dialog = QDialog(self)
        dialog.setWindowTitle("Series settings")
        layout = QVBoxLayout(dialog)
        form = QFormLayout()
        fields = {}
        for key, title in (("title", "Title"), ("query", "Release search title"),
                           ("malID", "MyAnimeList ID"), ("group", "Release group"),
                           ("quality", "Quality")):
            fields[key] = QLineEdit(str(series.get(key) or ""))
            form.addRow(title, fields[key])
        number = QSpinBox()
        number.setRange(1, 5000)
        number.setValue(series.get("nextEpisode", 1))
        form.addRow("Next episode", number)
        layout.addLayout(form)
        auto = Switch("Automatic downloads", series.get("automatic", False))
        layout.addWidget(auto)
        def save():
            values = {k: v.text().strip() for k, v in fields.items()}
            if not values["title"] or not values["query"] or (values["malID"] and not values["malID"].isdigit()):
                self.error("Enter a title, search title and a numeric MAL ID.")
                return
            series.update(values, nextEpisode=number.value(), automatic=auto.isChecked())
            self.library.save()
            dialog.accept()
            self.series_detail(series)
        layout.addWidget(button("Save", save))
        dialog.exec()

    def link(self, series):
        number, ok = QInputDialog.getInt(self, "Link video", "Episode number", series.get("nextEpisode", 1), 1, 5000)
        if not ok:
            return
        path, _ = QFileDialog.getOpenFileName(self, "Choose video", "", "Video (*.mp4 *.m4v *.mov *.mkv *.webm *.avi)")
        if path:
            try:
                self.library.link(series, number, path)
                self.series_detail(series)
            except Exception as exc:
                self.error(str(exc))

    def watched(self, series, ep):
        ep["watched"] = True
        series["watched"] = max(series.get("watched", 0), ep["number"])
        series["nextEpisode"] = max(series.get("nextEpisode", 1), ep["number"] + 1)
        self.library.save()
        if self.mal_token and self.settings.value("mal/sync", False, type=bool) and str(series.get("malID", "")).isdigit():
            self.work(lambda: Services().mark_mal(series["malID"], ep["number"], self.mal_token),
                      lambda _: self.statusBar().showMessage("MyAnimeList updated", 5000))
        self.series_detail(series)

    def connect_mal(self, client):
        try:
            auth = MALAuthorization(client.text())
        except (ValueError, OSError) as exc:
            self.error(str(exc))
            return
        QDesktopServices.openUrl(QUrl(auth.url))
        def connected(token):
            self.mal_token = token["access_token"]
            QMessageBox.information(self, "MyAnimeList", "Connected for this session.")
        self.work(auth.complete, connected)

    def play(self, series, ep):
        if self.player:
            self.player.close_player()
        player = Player(self.library, series, ep)
        self.player = player
        self.takeCentralWidget()
        self.setCentralWidget(player)
        def closed():
            if self.player is player:
                self.player = None
                self.takeCentralWidget()
                self.setCentralWidget(self.root)
                self.refresh_continue()
            player.deleteLater()
        player.closed.connect(closed)
        def next_ep():
            next_item = next((e for e in series.get("downloads", []) if e["number"] == ep["number"] + 1 and e.get("localPath") and Path(e["localPath"]).is_file()), None)
            if next_item:
                self.play(series, next_item)
        player.nextEpisode.connect(next_ep)

    def releases(self, series):
        self.work(lambda: Services().releases(series), lambda items: self.release_list(series, items))

    def release_list(self, series, items):
        dlg = QDialog(self)
        dlg.setWindowTitle("Releases")
        layout = QVBoxLayout(dlg)
        if not items:
            layout.addWidget(label("No matching single-episode releases found."))
        for item in items[:20]:
            def add(r=item):
                folder = Path(self.library.prefs["destination"]) / series["title"].replace("/", "_")
                folder.mkdir(parents=True, exist_ok=True)
                def accepted(_):
                    self.record_transfer(series, series.get("nextEpisode", 1), r)
                    dlg.accept()
                    self.downloads()
                self.work(lambda: Services().qbit_add(self.library.prefs, self.password, r, folder), accepted)
            layout.addWidget(button(item["title"] + " · " + str(item["seeders"]) + " seeds", add))
        dlg.resize(600, 400)
        dlg.exec()

    def downloads(self):
        layout = self.new_page("Downloads")
        def loaded(items):
            changed = False
            for item in items:
                layout.addWidget(label("{} · {:.0f}% · {}".format(item.get("name", ""), item.get("progress", 0) * 100, item.get("state", ""))))
                if item.get("progress", 0) >= 1:
                    path = self.resolve_video(item.get("content_path", ""))
                    if path:
                        for series in self.library.series:
                            for ep in series.get("downloads", []):
                                if ep.get("hash", "").lower() == item.get("hash", "").lower() and not ep.get("localPath"):
                                    ep["localPath"] = str(path)
                                    changed = True
            if changed:
                self.library.save()
                self.refresh_continue()
        layout.addWidget(label("Loading qBittorrent transfers…"))
        self.work(lambda: Services().torrents(self.library.prefs, self.password), loaded)

    def schedule(self):
        layout = self.new_page("Schedule")
        layout.addWidget(label("Upcoming episodes in your library", "muted"))
        def loaded(items):
            from datetime import datetime
            for media in items:
                airing = media.get("nextAiringEpisode")
                if airing:
                    layout.addWidget(button("{} · Ep {} · {}".format(media_title(media), airing["episode"],
                        datetime.fromtimestamp(airing["airingAt"]).strftime("%a %d %b %H:%M")), lambda m=media: self.detail(m)))
        ids = [int(s["malID"]) for s in self.library.series if str(s.get("malID", "")).isdigit()]
        if ids:
            from cairo_core import FIELDS
            self.work(lambda: Services().graphql("query($ids:[Int]){Page(perPage:50){media(idMal_in:$ids,type:ANIME){" + FIELDS + "}}}", {"ids": ids})["Page"]["media"], loaded)
        else:
            layout.addWidget(label("Follow a series to see its schedule."))

    def comments(self, anilist):
        layout = self.new_page("AniList discussions")
        self.work(lambda: Services().comments(anilist), lambda threads: [
            layout.addWidget(button(t["title"], lambda u=t.get("siteUrl"): QDesktopServices.openUrl(QUrl(u)))) for t in threads if t.get("siteUrl")])

    def autostart_path(self):
        return Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config")) / "autostart" / "cairo.desktop"

    def set_autostart(self, enabled):
        path = self.autostart_path()
        try:
            if enabled:
                executable = os.environ.get("APPIMAGE") or (sys.executable if getattr(sys, "frozen", False) else
                              str(Path(__file__).resolve()))
                if not getattr(sys, "frozen", False) and not os.environ.get("APPIMAGE"):
                    raise ValueError("Launch at login is available for packaged builds.")
                escaped = executable.replace("\\", "\\\\").replace('"', '\\"').replace("`", "\\`").replace("$", "\\$").replace("%", "%%")
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text('[Desktop Entry]\nType=Application\nName=Cairo\nExec="' + escaped +
                                '"\nTerminal=false\nX-GNOME-Autostart-enabled=true\n')
            elif path.exists():
                path.unlink()
        except (OSError, ValueError) as exc:
            self.error(str(exc))

    def settings_page(self):
        layout = self.new_page("Settings")
        form = QFormLayout()
        dest = QLineEdit(self.library.prefs.get("destination", ""))
        url = QLineEdit(self.library.prefs.get("qbitURL", ""))
        user = QLineEdit(self.library.prefs.get("username", ""))
        password = QLineEdit(self.password)
        password.setEchoMode(QLineEdit.EchoMode.Password)
        form.addRow("Library folder", dest)
        form.addRow("qBittorrent URL", url)
        form.addRow("Username", user)
        client = QLineEdit(self.library.prefs.get("clientID", ""))
        form.addRow("MyAnimeList client ID", client)
        form.addRow("qBittorrent password", password)
        remember = Switch("Save password to system keyring", self.settings.value("credentials/keyring", False, type=bool))
        remember.setEnabled(bool(shutil.which("secret-tool")))
        layout.addWidget(remember)
        layout.addLayout(form)
        automatic = Switch("Enable automatic release checks", self.settings.value("automation/enabled", False, type=bool))
        automatic.toggled.connect(lambda v: self.settings.setValue("automation/enabled", v))
        layout.addWidget(automatic)
        interval = QSpinBox()
        interval.setRange(1, 120)
        interval.setValue(int(self.library.prefs.get("interval", 15)))
        form.addRow("Check releases every (minutes)", interval)
        transparency = QSlider(Qt.Orientation.Horizontal)
        transparency.setRange(0, 50)
        transparency.setValue(int(self.settings.value("transparency", 10)))
        layout.addWidget(label("Window transparency"))
        layout.addWidget(transparency)
        transparency.valueChanged.connect(lambda v: (self.settings.setValue("transparency", v), self.apply_theme()))
        themes = {"Cinema": ("#17191e", "#aab5c5"), "Ember": ("#17110e", "#ff8b38"),
                  "Nord": ("#2e3440", "#88c0d0"), "Dracula": ("#282a36", "#bd93f9"),
                  "Catppuccin": ("#1e1e2e", "#cba6f7"), "Tokyo Night": ("#1a1b26", "#7aa2f7")}
        theme = QComboBox()
        theme.addItems(["Custom", *themes])
        theme.setCurrentText(self.settings.value("theme", "Cinema"))
        def select_theme(name):
            if name in themes:
                self.settings.setValue("theme", name)
                self.settings.setValue("background", themes[name][0])
                self.settings.setValue("accent", themes[name][1])
                self.apply_theme()
        theme.currentTextChanged.connect(select_theme)
        form.addRow("Theme", theme)
        layout.addWidget(button("Choose background", lambda: self.color("background")))
        layout.addWidget(button("Choose accent", lambda: self.color("accent")))
        def save():
            if remember.isChecked() and password.text():
                try:
                    result = subprocess.run(["secret-tool", "store", "--label=Cairo qBittorrent",
                                             "service", "cairo", "account", "qbit"],
                                            input=password.text(), text=True, timeout=30)
                    if result.returncode:
                        raise RuntimeError("The system keyring refused the password.")
                except (OSError, RuntimeError, subprocess.TimeoutExpired) as exc:
                    self.error(str(exc))
                    return
            elif (not remember.isChecked() and self.settings.value("credentials/keyring", False, type=bool)
                  and shutil.which("secret-tool")):
                try:
                    subprocess.run(["secret-tool", "clear", "service", "cairo", "account", "qbit"],
                                   timeout=5, capture_output=True)
                except (OSError, subprocess.TimeoutExpired):
                    pass
            self.settings.setValue("credentials/keyring", remember.isChecked())
            self.library.prefs.update(destination=dest.text(), qbitURL=url.text(), username=user.text())
            self.password = password.text()
            self.library.prefs["interval"] = interval.value()
            self.library.prefs["clientID"] = client.text().strip()
            self.library.save()
            self.library_page()
        layout.addWidget(button("Save settings", save))
        layout.addWidget(label("MyAnimeList", "heading"))
        layout.addWidget(label("Register http://127.0.0.1:8765/oauth as the redirect URI in your MAL application.", "muted"))
        layout.addWidget(button("Connect MyAnimeList", lambda: self.connect_mal(client)))
        sync = Switch("Sync explicitly watched episodes to MyAnimeList", self.settings.value("mal/sync", False, type=bool))
        sync.toggled.connect(lambda v: self.settings.setValue("mal/sync", v))
        layout.addWidget(sync)
        login = Switch("Launch at login", self.autostart_path().exists())
        login.toggled.connect(self.set_autostart)
        layout.addWidget(login)
        updates = Switch("Check for updates automatically", self.settings.value("updates/automatic", True, type=bool))
        updates.toggled.connect(lambda v: self.settings.setValue("updates/automatic", v))
        layout.addWidget(updates)
        days = QComboBox()
        for d in (1, 7, 14, 30):
            days.addItem(str(d) + " day" + ("s" if d != 1 else ""), d)
        days.setCurrentIndex(max(0, days.findData(int(self.settings.value("updates/days", 7)))))
        days.currentIndexChanged.connect(lambda _: self.settings.setValue("updates/days", days.currentData()))
        layout.addWidget(days)
        preview = Switch("Include preview releases", self.settings.value("updates/preview", True, type=bool))
        preview.toggled.connect(lambda v: self.settings.setValue("updates/preview", v))
        layout.addWidget(preview)
        layout.addWidget(button("Check for updates", lambda: self.check_updates(True)))
        layout.addWidget(button("Export library", self.export_library))
        layout.addWidget(label("Passwords stay in memory unless saved to the system keyring. Install secret-tool for keyring support.", "muted"))
        layout.addWidget(label("Cairo " + VERSION + " · Sleepy Builds", "muted"))
        layout.addWidget(button("GitHub releases", lambda: QDesktopServices.openUrl(QUrl("https://github.com/Sl33pyJ/Cairo/releases"))))
        layout.addWidget(button("Support Sleepy Builds", lambda: QDesktopServices.openUrl(QUrl("https://ko-fi.com/sl33pyt0ast"))))

    def color(self, key):
        from PySide6.QtWidgets import QColorDialog
        c = QColorDialog.getColor(QColor(self.settings.value(key, "#aab5c5")), self)
        if c.isValid():
            self.settings.setValue(key, c.name())
            self.settings.setValue("theme", "Custom")
            self.apply_theme()

    def export_library(self):
        path, _ = QFileDialog.getSaveFileName(self, "Export Cairo library", "library.json", "JSON (*.json)")
        if path:
            atomic_json(path, self.library.data)

    def closeEvent(self, event):
        if self.tray_available:
            event.ignore()
            self.hide()
        else:
            event.accept()

    @property
    def tray_available(self):
        return QSystemTrayIcon.isSystemTrayAvailable()


def main():
    app = QApplication(sys.argv)
    app.setApplicationName("Cairo")
    app.setOrganizationName("Sleepy Builds")
    icon = QIcon(str(Path(__file__).with_name("cairo.png")))
    if not icon.isNull():
        app.setWindowIcon(icon)
    window = CairoWindow()
    # Finish worker emissions while their Qt signal objects are still alive.
    app.aboutToQuit.connect(lambda: window.pool.waitForDone())
    window.tray = QSystemTrayIcon(icon if not icon.isNull() else app.style().standardIcon(QStyle.StandardPixmap.SP_MediaPlay), window)
    menu = QMenu()
    menu.addAction("Show Cairo", lambda: (window.show(), window.raise_(), window.activateWindow()))
    menu.addAction("Settings", lambda: (window.show(), window.settings_page()))
    menu.addAction("Quit", app.quit)
    window.tray.setContextMenu(menu)
    window.tray.activated.connect(lambda reason: (window.hide() if window.isVisible() else window.show())
                                 if reason == QSystemTrayIcon.ActivationReason.Trigger else None)
    if window.tray_available:
        window.tray.show()
    app.setQuitOnLastWindowClosed(not window.tray_available)
    window.show()
    if "--smoke-test" in sys.argv:
        QTimer.singleShot(1000, app.quit)
    return app.exec()


if __name__ == "__main__":
    sys.exit(main())
