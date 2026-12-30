# Cairo for Linux

> [!WARNING]
> Cairo for Linux is still under development. The Linux client has a smaller feature set than the macOS app.

Cairo's Linux client uses native Qt 6 widgets and Qt Multimedia. It keeps the
Cairo library JSON format and supports desktop trays on desktops that provide
a system tray. On GNOME installations without a tray extension, use the
ordinary window.

## Install

Choose an AppImage or portable archive from the
[Cairo releases](https://github.com/Sl33pyJ/Cairo/releases). Packages are built
for x86-64 on Ubuntu 22.04 and ARM64 on Ubuntu 24.04. A glibc desktop at least
as new as the build system is recommended.

~~~sh
chmod +x Cairo-x86_64.AppImage
./Cairo-x86_64.AppImage
~~~

For ARM64, substitute `aarch64` for `x86_64`. If FUSE is unavailable, use
the matching archive.

~~~sh
tar -xzf Cairo-x86_64.tar.gz
./Cairo/AppRun
~~~

Keep the extracted directory together. Verify the downloads with the matching
`SHA256SUMS-ARCH` file. Keep the AppImage or extracted folder in a permanent
location before enabling Launch at login.

## Features

- Discover, search, browse genres, inspect series, trailers, recommendations,
  and AniList discussions.
- Library, airing schedule, Continue Watching, local video linking, episode
  descriptions and episode ranges of 20.
- Inline Qt Multimedia playback with seek, resume, fullscreen, pop-out,
  optional AniSkip opening/ending skips and auto-next.
- qBittorrent Web UI integration, single-episode release matching and
  opt-in automatic checks. Remote qBittorrent connections require HTTPS.
- MyAnimeList OAuth and optional watched sync. Register
  `http://127.0.0.1:8765/oauth` as the callback in your MAL application.
  Authorization lasts for the current session.
- Theme presets, custom colors, transparency, magnetic switches, tray controls,
  launch at login and scheduled GitHub release checks.

The Linux client uses the system's Qt-compatible graphics and audio stack.
Codecs and compositing depend on the desktop and Qt Multimedia backend.
Linux update checks open the GitHub release page for installation. The macOS
Keychain does not transfer to Linux. A qBittorrent password stays in memory
unless you opt into the desktop Secret Service keyring and install
`secret-tool` (`libsecret-tools` on Debian/Ubuntu).

## Library migration

Use Settings → Export library on Linux, or copy the macOS
`~/Library/Application Support/AniFlow/library.json` file and choose
Library → Import Cairo library. Import merges series by UUID without
overwriting existing entries. Update local video paths by linking files on
the new machine. Linux stores its library in `$XDG_CONFIG_HOME/cairo` or
`~/.config/cairo`.

## Build and test

Install Python 3.12, a C/C++ toolchain, Qt runtime system dependencies and
`binutils`. Then run

~~~sh
python3 -m venv linux/.venv
. linux/.venv/bin/activate
pip install -r linux/requirements-build.txt
QT_QPA_PLATFORM=offscreen python -m unittest discover -s linux/tests -v
bash linux/package.sh
~~~

The portable archive is written to `linux/dist`. To also build an AppImage,
set `APPIMAGETOOL` to the path of the matching architecture's
[appimagetool](https://github.com/AppImage/appimagetool/releases) executable.
See [runtime licenses](THIRD_PARTY.md).
