<p align="center">
  <img src="Art/Cairo.png" width="100%" alt="Cairo — a personal anime library for macOS">
</p>

<p align="center">
  <b>Discover a series. Keep your place. Return to your library.</b><br>
  A free, independent macOS anime companion.
</p>

<p align="center">
  <a href="#install">Install</a> · <a href="#features">Features</a> ·
  <a href="#appearance-and-motion">Appearance</a> · <a href="#privacy">Privacy</a> ·
  <a href="https://ko-fi.com/sl33pyt0ast">Buy me a coffee</a>
</p>

## A look inside

<table>
<tr>
<td width="50%"><img src="Art/Series.png" alt="Cairo series detail with fictional artwork"></td>
<td width="50%"><img src="Art/Settings.png" alt="Cairo appearance settings"></td>
</tr>
<tr><td>Series details and artwork</td><td>Appearance and material controls</td></tr>
</table>

[Animated preview](Art/Cairo-preview.gif) · [60 FPS video preview](Art/Cairo-preview.mp4)

The preview animates captured Cairo windows with fictional sample artwork. It illustrates the interface and is not a live performance benchmark.

## Features

- **Discover** — Search AniList metadata, browse genres, trending and airing series, and add shows to your library.
- **Library** — Browse poster collections, filter by watch and airing status, sort by title, recent playback or available releases, and organize local episodes.
- **Schedule** — See known airing times in your local time zone alongside the available source timing.
- **Playback** — Play supported local files in Cairo or open them in IINA. Position is saved locally while Cairo is running. Marking watched is explicit.
- **Transfers** — Optionally connect a local qBittorrent Web UI to manage authorized transfers. Automatic downloads are off by default and configured per show.
- **Connections** — Optional MyAnimeList watched-status sync, with credentials stored in macOS Keychain.
- **Menu bar** — Optionally hide the Dock icon and use the menu-bar interface. Right-click for navigation and settings.
- **Community** — Read linked AniList forum discussions or try The Anime Community widget. If the widget cannot load, Cairo returns to AniList discussions.
- **Updates** — Check GitHub releases manually or on a schedule while Cairo is open. Open the release page to install an update.

## Install

Requires macOS 14 or newer. The provided release build is for Apple silicon and is ad hoc signed. It has not been notarized by Apple.

1. Download the release ZIP from the repository’s **Releases** page, if available.
2. Unzip and move **Cairo.app** into Applications.
3. For an unrecognized developer warning, use Finder’s **Open** action and follow macOS’s security prompt if you trust this build.
4. Open **Setup guide** in Cairo and choose your own library folder.

To build locally, install Xcode command-line tools and use Swift 6:

```sh
./build.sh
open dist/Cairo.app
```

Run the test suite with `swift test -c release`. The build script creates an ad hoc signed app in `dist/`.

## Setup

- **Library:** Select a folder in Settings → Library. Each show can have its own season folder. Review organization changes before moving files. Active qBittorrent files are skipped.
- **IINA:** Install IINA if you need its supported local formats. Launch from Cairo for position tracking. For an independently opened session, link the episode and configure IINA’s mpv `input-ipc-server` using the socket path copied from Settings → Library.
- **qBittorrent:** Enable its Web UI, bind it to localhost, then enter its address and credentials in Settings → Connections. Remote connections require HTTPS. Enable auto-download only for shows you choose.
- **MyAnimeList:** Create an API application at [MAL API configuration](https://myanimelist.net/apiconfig) with redirect URI `aniflow://oauth`. Enter the client ID in Connections and authorize. Watched status sync occurs after you explicitly mark an episode watched.
- **Updates:** In Settings → About, choose a check interval and whether to include previews. Private GitHub repositories require a fine-grained token with read-only Contents access to Cairo. Save it in the token field to store it in Keychain.
- **Login:** Enable Launch Cairo at login in Settings → Window. macOS may ask you to approve it in System Settings → General → Login Items.

## Appearance and motion

Settings → Appearance includes palettes, glass surfaces, tint strength, artwork backdrops and backdrop resolution. Settings → Motion controls page, sidebar, hover and scroll effects, ambient light, refresh targets and battery saving.

Under Appearance → Materials, choose Glass cards or Single surface and adjust Transparency. The slider has 100 levels and maps to 0–28% transparency. Level 100 is the 28% maximum. System glass blur can be toggled separately. Each theme remembers its material settings. Hover over the slider for a subtle glow.

Cairo uses continuous curved outlines and native Liquid Glass for interactive controls on macOS 26 when available. See Apple’s [Materials guidance](https://developer.apple.com/design/human-interface-guidelines/materials) and [SwiftUI Liquid Glass documentation](https://developer.apple.com/documentation/swiftui/applying-liquid-glass-to-custom-views).

Settings → Connections offers optional local encrypted credential storage to avoid repeated Keychain prompts. Enable Remember credentials on this Mac and approve access to existing Keychain items when requested. The encryption key is stored in the same private, user-only folder on this Mac, so this option offers weaker protection against other processes running as your user than Keychain. Background Keychain reads never show authentication dialogs. Use Unlock saved Keychain credentials for the current session when needed.

Native controls and scrolling follow macOS scheduling and the display’s capabilities. The refresh target controls Cairo’s ambient animation. Reduce Motion and Reduce Transparency are respected. High-resolution artwork depends on the source image.

## Privacy

Your library and playback positions are stored locally under `~/Library/Application Support/AniFlow`. Credentials use Keychain by default, with optional local encrypted storage described above. Discovery and schedule queries use AniList. Metadata may use Jikan or AniList. Artwork is fetched from the metadata provider. Configured release checks contact Nyaa. Optional MAL sync and qBittorrent connections use your supplied credentials.

No personal library, credentials, downloaded media or local backups are included in this repository. Review third-party service privacy policies before connecting them.

## Project and rights

Cairo is an independent educational project, unaffiliated with anime studios, MyAnimeList, AniList, IINA or qBittorrent. Please support creators and purchase or stream through licensed services. The app does not grant rights to any media.

Imported palette data includes third-party material. See [the notice](ThirdParty/Monkeytype-NOTICE.txt) and [GPL-3.0](ThirdParty/GPL-3.0.txt). Other source distribution rights are reserved unless separately licensed by the owner.

[Design review and references](docs/DesignReview.md) · [Release checklist](docs/ReleaseChecklist.md)

<p align="center"><a href="https://ko-fi.com/sl33pyt0ast">☕ Support Cairo on Ko-fi</a></p>
