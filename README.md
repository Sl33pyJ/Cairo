<p align="center"><img src="Art/Cairo-identity.svg" width="100%" alt="Cairo — a personal library by Sleepy Builds"></p>
<p align="center"><b>Your anime. Your colours. Your place to unwind.</b><br>A desktop library that puts your local collection and the next episode within reach.</p>
<p align="center"><a href="https://github.com/Sl33pyJ/Cairo/releases/tag/v0.3.13"><b>Download for macOS</b></a> · <a href="#inside-cairo">Take a look</a> · <a href="#whats-new">What’s new</a> · <a href="linux/BAZZITE.md">Bazzite guide</a></p>

> [!WARNING]
> **Linux is still under development and is not yet fully built.** It does not have feature or visual parity with macOS. Bazzite builds are experimental test previews; expect missing features and rough edges. **macOS is the primary, fully built version.** Screenshots and feature previews below show the macOS app.

This is the **public, anime edition** of Cairo.

## Inside Cairo

<p align="center"><img src="Art/Cairo-preview.gif" width="100%" alt="MacOS demo: title page, embedded player and appearance settings"></p>

An animated gallery of macOS demo captures. A quiet glass interface, floating navigation, artwork that gets room to breathe, and a player that stays with you while you browse. The previews use original demo artwork and a fictional library, with no personal watch history or downloaded media.

| Your collection | Keep watching |
| --- | --- |
| ![Title page](Art/Series.png) | ![Embedded player](Art/Player.png) |

[Watch the silent preview](Art/Cairo-preview.mp4) · [See the visual system](docs/Sl33py_Builds_Visual_System.md)

## What’s new

- **Watch and browse together.** Keep video pinned above the page, drag its divider to resize, switch to a compact player and return to the playing title. Comments and the rest of the library stay accessible below.
- **Immersive fullscreen.** Transport, toast settings and timed skip controls fade together after three seconds of inactivity. Move the pointer to bring them back; an open settings menu stays visible.
- **A toast menu for playback.** Choose Stack, Row or Fan layouts. Select available audio and subtitle tracks, adjust text subtitle size and background, playback speed and volume. On macOS 26+, choose automatic, HDR or SDR output. HDR requires compatible content and display hardware; earlier macOS versions manage it automatically.
- **Skip when timestamps exist.** Intro and outro actions appear only within a supplied skip interval. Optional automatic skipping remains available.
- **Personal palettes.** Search the theme library, favourite themes and save favourite custom accent swatches. Keep colour, blur, surface and motion preferences together.
- **Artwork with character.** High-resolution backdrops, subtle borders, hover glow and title logos where metadata supplies them, with readable text as the fallback.
- **Individual transfer controls.** Optional advanced integrations include stop, resume and remove icons on each transfer, multiple selection, seeding controls and removal on completion. Keeping media and deleting media are separate choices.

## Make it yours

<p align="center"><img src="Art/Themes.gif" width="100%" alt="Cairo macOS theme preview: Ember, Violet, Midnight and Pearl"></p>

Light or dark, understated or colourful. Theme and accent favourites keep your preferred combinations close. Adjust transparency, system blur, hover lighting, artwork visibility and motion to suit your screen. Reduced motion is respected by the playback menu and transitions.

<details><summary><b>Appearance settings</b></summary>

![Theme library and favourites](Art/Settings.png)

The toast mascot is Cairo’s default. Bear, books, film and flame menu-bar icons are also available, with configurable activity animations. Navigation dock preferences stay in Settings.

</details>

<details><summary><b>Three playback-menu layouts</b></summary>

| 1 · Stack | 2 · Row | 3 · Fan |
| --- | --- | --- |
| ![Stack menu](Art/Menu-Stack.png) | ![Row menu](Art/Menu-Row.png) | ![Fan menu](Art/Menu-Fan.png) |

Open the toast inside the player, then **Menu → Layout**. These are rendered UI previews with demo imagery and a synthetic intro interval. Actual track choices and skip actions depend on the video.

</details>

## At home in your library

| Feature | What it does |
| --- | --- |
| Explore | Search titles, browse genres, inspect artwork and metadata, and keep a watchlist. |
| Local episodes | Scan and link your files, organize episodes, keep progress and resume watching. |
| Comments | Read available community discussions with a spoiler guard for unwatched episodes. |
| Playback | Embedded video, compact mode, fullscreen, seek controls, autoplay and optional next episode. |
| Storage | Review artwork-cache use and clear regenerable cache without removing library media. |
| Menu bar | Open Cairo from its menu icon; choose window behaviour and activity animation in Settings. |
| Optional integrations | Configure transfer clients under Advanced. qBittorrent controls require its Web UI to be enabled and reachable. |

## Download & install

### macOS — primary build

1. Download the macOS ZIP from [the release page](https://github.com/Sl33pyJ/Cairo/releases/tag/v0.3.13).
2. Extract **Cairo.app**, move it to **Applications**, and open it.
3. Choose your library location and appearance in Settings. Advanced transfer integrations are optional.

Requires **macOS 14 or newer and Apple Silicon** for the downloadable build. These builds are ad hoc signed, not Apple-notarized; macOS may ask you to review the app in **System Settings → Privacy & Security**. Local MKV playback streams on demand inside Cairo instead of preparing a full copy first. A separate FFmpeg helper is needed only if the streaming engine cannot open a particular file.

### Linux / Bazzite — development preview

> [!WARNING]
> **Not a finished Linux release.** The Linux app uses a separate Qt implementation. macOS features shown here are not a promise of Linux support or parity.

Use the [existing Linux preview downloads](https://github.com/Sl33pyJ/Cairo/releases/tag/v0.3.12) for testing. Start with the [Bazzite installation and requirements guide](linux/BAZZITE.md), or the [Linux development guide](linux/README.md) to build from source. Use the x86_64 package for a typical Intel/AMD Bazzite computer; use aarch64 only for ARM hardware. Report the desktop session, app version and steps when filing a Linux issue.

## Build & contribute

With Xcode command line tools and Swift 6 installed:

```sh
swift test
./build.sh
```

The app is written in SwiftUI and AppKit on macOS, with a separate Python/Qt Linux client. Open a branch from `main`, keep changes focused and include reproduction steps or screenshots for UI changes. GitHub Actions checks macOS and Linux independently. [Build runs](https://github.com/Sl33pyJ/Cairo/actions) include test artifacts; a successful CI run is not a full Bazzite hardware certification.

## Privacy & credits

Your library and preferences are stored locally. Metadata, artwork, discussion and optional account integrations contact their respective providers. Only use media you are authorized to access. Nothing in Cairo grants rights to third-party media or artwork. Cached images can be regenerated; your video files are not treated as disposable cache.

Cairo’s original toast and bear artwork, demo landscape and visual system are included in this repository. Third-party notices are retained in [ThirdParty](ThirdParty). Download builds only from this repository’s releases or Actions.

## Buy me a coffee

Cairo is made by **sl33py_builds**. If it makes your evenings a little nicer, a coffee helps support the next update.

<p align="center"><a href="https://ko-fi.com/sl33pyt0ast"><img src="Art/Coffee.svg" width="480" alt="Buy me a coffee — support sl33py_builds on Ko-fi"></a></p>
<p align="center"><a href="https://github.com/Sl33pyJ/Cairo/releases">Release notes</a> · <a href="https://github.com/Sl33pyJ/Cairo/issues">Feedback</a> · <a href="https://ko-fi.com/sl33pyt0ast">Buy me a coffee</a></p>
