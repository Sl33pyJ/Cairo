<p align="center">
  <img src="Art/Cairo-identity.svg" alt="Cairo — an outlined toast and bear on a dark background" width="100%">
</p>

<h1 align="center">Cairo</h1>
<p align="center"><b>A personal anime library for macOS and Linux.</b><br>
Discover titles, organize local episodes and keep track of what you watch.</p>

<p align="center">
  <a href="https://github.com/Sl33pyJ/Cairo/releases">Download releases</a> ·
  <a href="#features">Features</a> · <a href="#install">Install</a> ·
  <a href="#appearance">Appearance</a> · <a href="#support">Support</a>
</p>

---

## Features

| Area | What Cairo offers |
| --- | --- |
| Discover | Search titles, browse genres and inspect available series information. |
| Library | Track watching progress, link local episodes and organize your collection. |
| Playback | Play compatible local video inline, resume playback and use full screen. Codec support depends on the platform. |
| Schedule | View upcoming episodes for followed series. |
| Appearance | Adjust colors, glass, motion and transparency to suit your desktop. |
| Optional tools | Transfer connections and synchronization are available in advanced settings. |

## Install

Open the [Releases page](https://github.com/Sl33pyJ/Cairo/releases) and choose a build for your platform.

### macOS

Use the macOS download for macOS 14 or newer. Open Cairo and use its menu bar icon to show or hide the library.

### Linux

Download the package matching your CPU architecture. For an AppImage, make it executable and open it.

~~~sh
chmod +x Cairo-x86_64.AppImage
./Cairo-x86_64.AppImage
~~~

If your desktop cannot run AppImages, extract the portable archive and run `Cairo/AppRun`. Keep the extracted folder together. See the [Linux guide](linux/README.md) for requirements and desktop notes.

## Appearance

Cairo’s original outlined toast is the default mark. The menu icon can be changed in Appearance settings, with a bear and other options available. Current development builds also offer floating navigation layouts and palette-aware artwork borders.

## Privacy and artwork

Library records and playback positions are stored locally. Catalog searches and artwork requests contact their respective metadata services. Optional integrations require separate configuration. Artwork and titles belong to their respective owners.

## Build from source

On macOS, install the Swift toolchain and run `./build.sh`. On Linux, follow the [build instructions](linux/README.md). Development changes may precede the latest published release.

## Support

Cairo is an independent Sleepy Builds project. If you enjoy it, you can [support development on Ko-fi](https://ko-fi.com/sl33pyt0ast).
