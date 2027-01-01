# Cairo release checks

Run `swift test -c release`, `./build.sh`, and `QA/run-ui-tests.sh` before shipping. The UI suite opens a separate QA bundle in demo mode and repeats the toast menu interaction three times.

## Manual review on the release build

- Launch from a clean quit. Check each toast icon with one click, hover labels, every submenu, back navigation, and repeat after opening a detail page.
- Resize the window from its 920 × 650 minimum through 1440 × 900. Check search, genres, filters, settings, player, text wrapping, and scroll access. No panel or button may extend beyond the window.
- Search by a partial title in Anime. Clear and reopen search. Apply and clear genres and filters.
- Open a series. Check banner artwork, title logo, metadata, episode list, trailer, library actions, and downloads.
- Play a local episode. Check the first subtitle cue, audio track selection, seeking, fullscreen controls hiding, toast settings, picture in picture, and playback persistence across videos.
- Check a download in progress and its stop, resume, and remove controls. Confirm qBittorrent state matches Cairo.
- Check light and dark themes, accent color, reduced motion, keyboard navigation, and VoiceOver labels.
- Upgrade from the previous installed version without losing library data, then quit and relaunch.

Record failures with the screen, window size, theme, title, action, expected result, and observed result. Automated checks cover only the routes named in `CairoUITests.swift`; this list covers live media, network, appearance, and integration behavior.
