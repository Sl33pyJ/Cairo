# Cairo visual system

Cairo follows the supplied Sleepy Builds Complete Visual Design System, adapted for an anime library on macOS.

## Shared foundations

- Theme seeds and imported palettes remain user-selectable. Background, text, accent and highlight overrides feed the shared `ThemeStyle`.
- `CairoDesign` defines continuous corner radii, desktop typography, spacing and interaction timing references.
- `LibrarySurface`, `LiquidRim` and `LibraryBackdrop` provide the shared material, edge lighting and background stack. Native glass is used when supported, with a material fallback.
- Settings and sidebar selections use a visible tinted surface and edge. Hover lighting remains restrained. Sliders use a thin gradient fill, quiet unused track and a luminous thumb.
- Transparency retains its continuous 0–28% range. Reduce Transparency and Reduce Motion remain respected. Motion and battery controls remain available in Settings.

## Product choices

Cairo keeps its own identity, artwork, library navigation and playback workflows. Arcveil's audio meters, DNA strands and audio-specific roles are intentionally omitted. Cairo's monochrome Cinema palette remains the default.

## Verification

Run `swift test -c release` and `./build.sh`. On macOS, review light and dark palettes, keyboard focus, glass cards and single-surface layouts, transparency at both endpoints, and motion with accessibility settings enabled.
