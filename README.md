<p align="center">
  <img src="Art/Cairo.png" width="100%" alt="Cairo — a personal anime library for macOS">
</p>

<h1 align="center">Cairo</h1>
<p align="center">
  <b>Your anime library, at home on macOS and Linux.</b><br>
  Discover series, organize episodes, follow airing schedules and pick up where you left off.
</p>

<p align="center">
  <a href="https://github.com/Sl33pyJ/Cairo/releases"><img alt="Latest release" src="https://img.shields.io/badge/Release-0.3.11%20Preview-555555?style=flat-square"></a>
  <img alt="macOS 14+" src="https://img.shields.io/badge/macOS-14%2B-555555?style=flat-square">
  <img alt="SwiftUI" src="https://img.shields.io/badge/SwiftUI-Native-555555?style=flat-square">
  <a href="https://ko-fi.com/sl33pyt0ast"><img alt="Support Sleepy Builds on Ko-fi" src="https://img.shields.io/badge/Ko--fi-Support%20Sleepy%20Builds-555555?style=flat-square"></a>
</p>

<p align="center">
  <a href="#preview">Preview</a> · <a href="#features">Features</a> ·
  <a href="#appearance--motion">Appearance</a> · <a href="#install">Install</a> ·
  <a href="#setup">Setup</a> · <a href="#privacy">Privacy</a> · <a href="#support">Support</a>
</p>

---

## Preview

<p align="center">
  <img src="Art/Cairo-preview.gif" width="900" alt="Animated showcase of the Cairo series page and appearance settings">
</p>
<p align="center">
  <a href="Art/Cairo-preview.mp4">60 FPS showcase video</a> · <a href="Art/Series.png">Series page</a> · <a href="Art/Settings.png">Settings</a>
</p>

The showcase uses current Cairo window captures with fictional sample data and original artwork. The 60 FPS video uses editorial camera movement and fades. It does not benchmark live app performance.

## The interface

<table>
<tr>
<td width="50%"><img src="Art/Series.png" alt="Cairo anime details and episode playback controls"></td>
<td width="50%"><img src="Art/Settings.png" alt="Cairo glass appearance settings"></td>
</tr>
<tr>
<td><b>Series pages</b><br>Artwork, metadata, episode descriptions and local playback controls.</td>
<td><b>Appearance settings</b><br>Choose a palette, adjust transparency and control glass materials.</td>
</tr>
</table>

## Features

| Area | What you can do |
| --- | --- |
| Discover | Search AniList, browse genres, trending and airing titles, and open full anime pages. |
| Anime pages | View synopsis, format, status, studio, dates, ratings, genres, trailers, characters, related entries and recommendations when available. |
| Episodes | Browse episodes in groups of 20 using cards, lists or compact grids. Filter episodes, read available descriptions, link local files and play downloads. |
| Navigation | Open anime in the current window. Use the small back and forward buttons or Command–Left and Command–Right to return to your previous scroll position. |
| Continue watching | Resume the most recently played local episode from the sidebar or Discover. |
| Playback | Play compatible MP4, M4V and MOV files inline with native full-screen controls. Resume saved positions, use autoplay, optional auto-next and AniSkip opening/ending timestamps when available. Open other formats in external IINA. |
| Library | Sort and filter your collection, review local episodes and organize files with a preview of proposed moves. |
| Schedule | View known airing times in your local time zone alongside source timing. |
| Community | Read linked AniList forum discussions, including matching episode threads when available. |
| Transfers | Optionally connect qBittorrent’s Web UI. Configure automatic downloads per show for authorized media. |
| Integrations | Optionally sync explicitly marked watched episodes to MyAnimeList. |
| Window | Cairo lives in the menu bar without a Dock icon. Click to open or close the retained panel. Right-click or double-click for navigation, settings and Quit. Compatible video can pop out into a separate player window. |
| Updates | Check GitHub releases manually or on a schedule while Cairo is open. |

Episode descriptions and other metadata depend on the upstream catalog. Cairo gradually fetches downloaded episode descriptions and caches successful results for 30 days. Completed folders are playable when they contain one unambiguous video.

The sidebar shows locally saved Continue Watching entries. Back and forward retain pages and their scroll positions during the session. The inline player offers playback controls, full screen, optional auto-skip and auto-next, and a lights-off setting. Skip markers require a matching AniSkip entry. IINA opens externally for formats the native player does not support.

## Appearance & motion

Cairo uses a monochrome Cinema theme by default. Choose from built-in and imported palettes, or customize background, text, accent and highlight colors.

- **Glass materials** — Choose Glass cards or Single surface independently of transparency. The 1–100 slider maps continuously to 0–50% transparency, with 100 as the maximum setting. System glass blur, fine grain and artwork backdrops have separate controls.
- **Interaction feedback** — Curved edge lighting, restrained hover glow, visible selection highlights and thin illuminated sliders carry the theme through navigation and settings.
- **Motion** — Configure page transitions, sidebar movement, hover feedback, scroll effects and ambient lighting. Set motion speed and an ambient refresh target up to 120 Hz, or enable battery saving. Page transitions use a gentle spring and retain the current panel. Magnetic switches snap into place with optional haptic feedback where supported.
- **Accessibility** — Cairo respects macOS Reduce Motion and Reduce Transparency. Native scrolling and frame delivery follow macOS and the display. Native Liquid Glass is used where supported, with a material fallback.

See the [Cairo design system](docs/DESIGN_SYSTEM.md) and [design review](docs/DesignReview.md) for implementation details.

---

<p align="center"><b>Enjoying Cairo?</b><br>
Support independent development by <b>Sleepy Builds</b>.<br><br>
<a href="https://ko-fi.com/sl33pyt0ast"><img alt="Support on Ko-fi" src="https://img.shields.io/badge/☕_Support_on_Ko--fi-242424?style=for-the-badge"></a></p>

---

## Linux

Cairo also runs on Linux with a native Qt interface. Download the matching
x86-64 or ARM64 AppImage or portable archive from
[Releases](https://github.com/Sl33pyJ/Cairo/releases). See the
[Linux installation and build guide](linux/README.md) for requirements,
migration and platform differences.

## Install

Requires **macOS 14 or newer**. Published ZIP builds target Apple silicon. The app is ad hoc signed and has not been notarized by Apple.

1. Open [Releases](https://github.com/Sl33pyJ/Cairo/releases) and download the latest suitable macOS ZIP.
2. Unzip it and move **Cairo.app** to Applications.
3. If macOS warns about an unrecognized developer, use Finder’s **Open** action and follow the system prompt if you trust the build.
4. Launch Cairo and choose your library folder in the setup guide.

### Build from source

Install Xcode command-line tools and Swift 6, then run

```sh
./build.sh
open dist/Cairo.app
```

Run the tests with `swift test -c release`. The build script creates an ad hoc signed app in `dist/`.

## Setup

| Setting | Instructions |
| --- | --- |
| Library | Choose a destination under Settings → Library. Review proposed organization changes before moving files. Active qBittorrent files are skipped. |
| IINA | Install IINA for formats outside the native player’s supported list. Launch from Cairo for position tracking. For independent sessions, copy the socket path from Settings → Library and configure IINA’s mpv `input-ipc-server`. |
| qBittorrent | Enable its Web UI and bind it to localhost. Enter the address and credentials in Settings → Connections. Remote connections require HTTPS. |
| MyAnimeList | Create an application in [MAL API configuration](https://myanimelist.net/apiconfig) with redirect URI `aniflow://oauth`. Enter the client ID and authorize in Connections. |
| Updates | Settings → About controls the check interval and preview releases. Private repositories require a fine-grained token with read-only Contents access to Cairo. |
| Login | Enable Launch Cairo at login under Settings → Window. macOS may request approval in System Settings → General → Login Items. |

### Credentials

Credentials use macOS Keychain by default. Settings → Connections offers optional encrypted local storage to reduce repeated prompts. Its encryption key resides in the same user-only folder on the Mac, providing weaker protection against other processes running as your user than Keychain. Use Unlock saved Keychain credentials for the current session when needed.

## Privacy

Your library and playback positions are stored locally under `~/Library/Application Support/AniFlow`. Discovery and schedules use AniList. Metadata may use Jikan or AniList, and artwork is fetched from the metadata provider. Configured release checks contact Nyaa. Optional MAL sync and qBittorrent connections use your supplied credentials. Inline playback may request opening and ending timestamps from AniSkip using the series MAL ID and episode number.

No personal library, credentials, downloaded media or local backups are included here. Review third-party service privacy policies before connecting them.

## Project & rights

Cairo is an independent project by **Sleepy Builds**. It is unaffiliated with anime studios, MyAnimeList, AniList, IINA and qBittorrent. Support creators through licensed services. Cairo does not grant rights to any media.

Imported palette data includes third-party material. See the [notice](ThirdParty/Monkeytype-NOTICE.txt) and [GPL-3.0](ThirdParty/GPL-3.0.txt). Other source distribution rights are reserved unless separately licensed by the owner.

[Release checklist](docs/ReleaseChecklist.md) · [Design system](docs/DESIGN_SYSTEM.md) · [Release history](https://github.com/Sl33pyJ/Cairo/releases)

<p align="center">
  <a href="https://ko-fi.com/sl33pyt0ast"><b>☕ Support Cairo on Ko-fi</b></a><br>
  Made by Sleepy Builds
</p>
