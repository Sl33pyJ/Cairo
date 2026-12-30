# Cairo on Bazzite

> [!WARNING]
> Cairo for Linux is still under development. The Linux client has a smaller feature set than the macOS app.

## Install

Use Desktop Mode on Bazzite. Open the Cairo releases page or GitHub Actions.

1. Open [Actions](https://github.com/Sl33pyJ/Cairo/actions), select a successful Linux checks run and download `Cairo-Linux-x86_64`.
2. Extract the downloaded ZIP. It contains an AppImage, a portable tar archive and checksums.
3. For the portable installation, extract the tar archive and run the included installer from a terminal in that directory.

~~~sh
tar -xzf Cairo-x86_64.tar.gz
bash Cairo/install-bazzite.sh
~~~

The installer copies Cairo into `~/.local/opt/cairo` and creates a per-user application menu entry. Existing installations are backed up beside it. Your library stays in `~/.config/cairo` (or `$XDG_CONFIG_HOME/cairo`).

Alternatively, make the AppImage executable and launch it directly, or manage it with Gear Lever from Bazaar.

~~~sh
chmod +x Cairo-x86_64.AppImage
./Cairo-x86_64.AppImage
~~~

AppImages may require FUSE. Use the portable archive if mounting fails. ARM64 builds use `aarch64` in the filenames.

## Requirements

- A supported 64-bit Linux desktop with a working graphics and audio stack.
- Internet access for catalog metadata and source lookup.
- qBittorrent with its Web UI enabled for transfers.
- Optional system Secret Service and `secret-tool` for saved credentials.
- Compatible Qt Multimedia codecs for local playback. Codec availability varies by host.

The packaged client bundles Python and Qt. A physical Bazzite desktop still needs to be tested for compositor, audio, tray and codec behavior.

## qBittorrent

Install qBittorrent using your preferred Bazzite-compatible method, such as Bazaar if available. In qBittorrent, enable **Tools → Options → Web UI**, configure authentication and set the port. In Cairo Settings enter the Web UI URL, username and password. Prefer localhost for a local client. Remote connections require HTTPS.

Choose a writable anime folder in Cairo. The save path is passed to the qBittorrent host, so that host must see the same path. For a Flatpak qBittorrent install, grant it access to the chosen folder using its permissions settings. Automatic downloads are opt-in per title. Use only authorized sources.

## Library and playback

Use Library → Import Cairo library to import an existing Cairo JSON library. Link local videos on the new machine when paths differ. Select a title to view details, mark watched or play local files.

## Build from source

For development use Python 3.12, a C/C++ toolchain, Qt runtime libraries and binutils. Bazzite includes Distrobox for a development environment without modifying the host system.

~~~sh
python3 -m venv linux/.venv
. linux/.venv/bin/activate
pip install -r linux/requirements-build.txt
QT_QPA_PLATFORM=offscreen python -m unittest discover -s linux/tests -v
bash linux/package.sh
~~~

Packaging requires Linux. Set `APPIMAGETOOL` to a matching architecture appimagetool executable to also produce an AppImage. CI builds the downloadable packages.

## References

[Bazzite AppImage guide](https://docs.bazzite.gg/Installing_and_Managing_Software/AppImage/) · [Bazzite software guide](https://docs.bazzite.gg/Installing_and_Managing_Software/software-intro/)
