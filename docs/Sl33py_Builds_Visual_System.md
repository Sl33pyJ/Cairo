# Sl33py Builds — Visual System

A reusable reference for keeping desktop apps visually consistent. Based on Cairo’s implemented macOS interface and Linux adaptation. Use the shared language across products while giving each app its own identity and workflows.

## 1. Design direction

- Quiet, modern desktop interfaces with continuous rounded corners, layered glass, restrained light and crisp typography.
- Content leads. Artwork, playback and actions carry the visual emphasis in Cairo.
- Keep resting surfaces calm. Reserve stronger accent lighting for selection, focus and interaction.
- Use alignment, spacing and type hierarchy before adding borders or cards.
- Preserve familiar platform behavior, readable labels, keyboard navigation and user control.
- Avoid generic AI styling such as decorative sparkles everywhere, arbitrary gradients, giant glowing frames, repetitive boxed layouts, filler copy and gratuitous animation.
- Use concrete labels such as “Play episode”, “Library” and “Settings”. Write concise, specific interface copy.

## 2. Shared design tokens

Values below are Cairo’s macOS starting values. Adapt to the product and platform where necessary.

| Token | Value | Use |
| --- | --- | --- |
| Window radius | 22 pt, continuous | Main glass surface |
| Settings radius | 16 pt, continuous | Preference sections |
| Card radius | 15 pt, continuous | Content and detail cards |
| Control radius | 10 pt, continuous | Buttons and selection rows |
| Small spacing | 7 pt | Related elements |
| Row spacing | 9 pt | Control groups |
| Section spacing | 16 pt | Major settings groups |
| Page padding | 24–32 pt in common pages | Content margins |
| Slider track | 2.25 pt | Thin track |
| Slider thumb | 10 pt | Visible knob inside a larger hit area |
| Slider interaction height | 24 pt | Pointer and keyboard interaction |

### Typography

| Role | macOS style |
| --- | --- |
| Page title | System 36 pt semibold, tracking −1.5 |
| Settings title | System rounded 28 pt semibold |
| Section title | System 21 pt semibold, tracking −0.5 |
| Small section label | System monospaced 10 pt bold, tracking 1.3 |
| Body / supporting text | System 13 pt |
| Item label | System 13 pt medium or semibold |
| Caption | System 11 pt |
| Changing values | Monospaced digits |

Use larger native text where readability or accessibility requires it. Give long titles a bounded line count and an accessible full name. Keep numeric values aligned. Use system symbols on macOS and platform-appropriate icons on Linux.

## 3. Theme architecture

Separate palette seeds from the roles consumed by controls. Cairo stores background, accent, highlight and text overrides. Its theme style derives foreground, light/dark mode and on-accent text.

| Role | Purpose |
| --- | --- |
| Background / base | Main window and material tint |
| Foreground / text | Primary readable content |
| Accent | Selected controls, primary actions and slider fills |
| Highlight | Edge lighting and restrained hover glow |
| Muted text | Supporting information |
| On-accent | Text on prominent accent buttons |
| Quiet surface | Subtle control or card fill |
| Selected surface | Persistent selection |
| Separator | Low-contrast grouping line |

Cairo’s shared style uses foreground opacity 0.66 on light themes and 0.58 on dark themes for muted text. Quiet surfaces use foreground opacity 0.045 light / 0.035 dark. Selected surfaces use accent opacity 0.16 light / 0.20 dark. Selection edges use accent opacity 0.52 and separators use foreground opacity 0.09.

For another product, add semantic success, warning, error, disabled and focus roles as needed. Pair status colors with text or icons. Check actual composited contrast for custom palettes.

### Default palettes

| Name | Base | Accent | Highlight |
| --- | --- | --- | --- |
| Cinema | #101010 | #D8D8D8 | #FFFFFF |
| Ember | #14110F | #FF842F | #FFCD86 |
| Violet | #14111D | #B69AFF | #E9BAFF |
| Midnight | #0D1720 | #73C7EB | #B5E7EE |
| Pearl | #F0EBE4 | #B85322 | #E0A273 |
| Arcveil | #121827 | #63E8E3 | #B8A3FF |
| Daylight | #F5F6FA | #435DB5 | #7595DD |
| Morning Mist | #E8F1EF | #28746E | #68A69D |
| Sakura | #F8EAF0 | #A34272 | #DB86AC |

Cinema is Cairo’s default. The palette library also contains imported presets. The picker supports search, light/dark filtering and custom color overrides with individual resets. Material preferences are saved per theme on macOS.

## 4. Glass and depth

Build the material in layers.

1. Transparent window host where supported.
2. Behind-window blur using the native compositor.
3. Base palette tint for readability.
4. Soft accent and highlight lighting near opposing edges.
5. Optional stationary fine grain.
6. Content at full opacity.
7. Continuous edge highlight and restrained neutral shadow.

On macOS, Cairo uses NSVisualEffectView with behind-window blending and underWindowBackground material. Supported builds use native SwiftUI glass on macOS 26 and later, with ultra-thin material fallback. Native availability is checked at compile time and runtime.

### Surface styles

- **Glass cards** — individual surfaces receive material, tinted fills, a light rim and gentle elevation.
- **Single surface** — the containing sheet carries the material. Ordinary cards lose their separate material, while elevated surfaces retain one.

### Transparency

Cairo’s macOS slider displays 1–100. The material transparency range is 0–50%, mapped linearly as `(position − 1) / 99 × 0.50`. The default stored opacity is 0.86. At position 100 the base tint opacity is 0.50. Theme profiles preserve the setting.

Keep text and controls opaque. Adjust the material and tint layers separately from blur. The Linux client currently uses a window transparency setting of 0–50%, which can fade content too. Treat this as a platform limitation when porting.

### Edges and lighting

- Use continuous rounded rectangles.
- Cairo’s rim uses a 0.85 pt angular gradient stroke with highlight, white and accent stops.
- Add an inset 0.5 pt highlight at 1.6 pt for a curved edge.
- Elevated surfaces use a soft black shadow, approximately radius 22 and vertical offset 10.
- Ordinary cards use much weaker shadows. Avoid permanent neon outlines.
- Fine grain is a cached, deterministic 128 × 128 grayscale tile with no animation timer.
- When Reduce Transparency is enabled, use solid base fills and remove decorative grain and blur.

## 5. Settings inventory

### Appearance → Theme

| Setting | Behavior |
| --- | --- |
| Theme library | Built-in and imported palettes, searchable and filterable by brightness |
| Custom colors | Background, Accent, Highlight and Text with individual reset |
| Reset appearance | Restore Cairo’s default appearance and motion preferences |

### Appearance → Materials

| Setting | Default / range |
| --- | --- |
| Surface style | Glass cards by default, or Single surface |
| System glass blur | On by default; disabled under Reduce Transparency |
| Transparency | UI 1–100, mapped to 0–50% on macOS |
| Backdrop resolution | High or Balanced, High by default |
| Series artwork backdrop | On by default |
| Artwork visibility | 0–100%, default 70% |
| Fine grain | On by default |

Cairo’s artwork atmosphere downscales to a maximum dimension of 2400 px on High or 1200 px on Balanced, applies a Gaussian blur of 38, and caches up to eight images. Original poster artwork remains separate and should stay sharp. Avoid enlarging low-resolution thumbnails as hero backgrounds.

### Appearance → Lighting

| Setting | Default / range |
| --- | --- |
| Text glow on hover | On |
| Glow intensity | 0–100%, default 65% |

Use a subtle highlight on hover, focus or active controls. Keep the glow separate from elevation and avoid text blur.

### Motion

| Setting | Default / behavior |
| --- | --- |
| Enable animations | On |
| Animation refresh target | Display, 120 Hz, 60 Hz or 30 Hz; Display by default |
| Motion style | Balanced or Cinematic; Balanced by default |
| Transition speed | 0.65–1.5×, default 1× |
| Scroll feedback | On |
| Page transitions | On |
| Sidebar and selection | On |
| Button and hover feedback | On |
| Ambient glass lighting | On |
| Battery saving | Automatic, Always or Off; Automatic by default |

Refresh targets apply to Cairo’s ambient lighting. Native controls and scrolling follow the OS and display. Battery saving pauses decorative motion when enabled, or when system low-power mode is active in Automatic.

## 6. Controls and interaction

### Buttons

- Primary action uses accent fill and contrasting on-accent text.
- Secondary buttons use a quiet fill. Toolbar actions stay small and visually light.
- Compact buttons use 10 pt horizontal and 8 pt vertical padding. Standard buttons use 15 pt and 10 pt.
- Show a clear pressed state, restrained hover lighting and a visible keyboard focus indicator.
- Disabled controls must remain recognizable. Explain unavailable actions when the reason is unclear.

### Toggles

Cairo uses a magnetic switch style. The thumb responds directly to dragging and settles with a short spring on release. The macOS spring uses response 0.26 and damping fraction 0.65. Keep the hit area stable and preserve keyboard and accessibility activation. Use a standard switch when reduced motion calls for it.

### Sliders

Use a thin neutral track, accent-to-highlight fill and a small bright thumb. Increase glow on hover, drag and keyboard focus. Clicking the track sets a value directly. Provide a persistent label, current value, keyboard arrows and accessibility increment/decrement actions. Clamp values to the range.

### Selection and navigation

- Keep selected state persistent and distinguish it from hover.
- Use a subtle tinted fill or moving selection highlight.
- Keep back and forward controls discoverable and compact.
- Preserve scroll position and page state when returning.
- Reveal secondary content with disclosure controls, including long source lists.
- Keep major navigation in the same window and let playback pop out where supported.

## 7. Motion behavior

| Interaction | Cairo macOS reference |
| --- | --- |
| Control hover / press | Ease-out 180 ms at 1× |
| Page transition | Cubic (0.20, 0.72, 0.22, 1), 340 ms Balanced / 480 ms Cinematic |
| Sidebar | Cubic (0.22, 0.72, 0.24, 1), 380 ms |
| Magnetic switch | Spring response 0.26, damping 0.65 |
| Scroll feedback | Interactive horizontal opacity change to 0.86 at non-identity phases |
| Ambient light | Slow radial gradient movement, active only while allowed |

Durations for page, sidebar and control transitions are divided by the speed setting. Respect Reduce Motion, animation preferences and battery saving. Keep actions immediate, interrupt transitions cleanly, and avoid animating an entire page for a small value change. Decorative lighting must stop while hidden or paused.

## 8. Accessibility and performance

- Support keyboard focus, logical tab order, Return, Space and Escape where appropriate.
- Give icon-only actions accessibility labels and tooltips.
- Expose selected state, slider values and adjustable actions to assistive technology.
- Respect system Reduce Motion and Reduce Transparency.
- Use solid surfaces and stronger edges for increased contrast.
- Check dark and light palettes over busy backgrounds. Test long titles and enlarged text.
- Keep controls usable at minimum window sizes. Separate visible glyph size from hit-target size.
- Cache expensive artwork processing and texture generation. Cancel stale image requests.
- Verify with VoiceOver or the platform equivalent and test keyboard-only workflows.

## 9. Linux adaptation

The Linux client uses Qt 6 widgets, native desktop integration and a stylesheet. It shares the visual direction with platform-specific rendering.

- Cinema starts with base #17191E and accent #AAB5C5.
- Ember, Nord, Dracula, Catppuccin and Tokyo Night presets are available alongside custom colors.
- Panels use restrained translucent fills and 14 px rounded corners.
- Buttons use quiet resting states, hover fills and 8 px corners.
- Browse tabs use a 16 px radius and an accent selected fill.
- Inputs use 7 px corners and a visible border.
- Slider handles use the accent color and a rounded shape.
- Window transparency, theme selection and magnetic switches are available in settings.

Qt and the desktop compositor determine blur, opacity, tray behavior and video rendering. Validate on the target Linux desktop, including Bazzite. Apple native glass is unavailable on Linux.

## 10. Implementation map

| Concern | Cairo source |
| --- | --- |
| Tokens, type, artwork focus | `Sources/AniFlow/CairoDesign.swift` |
| Theme state, materials, buttons, sliders | `Sources/AniFlow/Appearance.swift` |
| Settings controls | `Sources/AniFlow/AppearancePanel.swift` |
| Imported palettes | `Sources/AniFlow/PaletteLibrary.swift` |
| Artwork atmosphere | `Sources/AniFlow/SeriesAtmosphere.swift` |
| Motion primitives | `Sources/AniFlow/InterfaceMotion.swift` |
| Page headings and library | `Sources/AniFlow/BrowsePages.swift` |
| Settings layout | `Sources/AniFlow/Editors.swift` |
| Linux styling and controls | `linux/cairo_linux.py` |

## 11. Checklist for another app

1. Define the app’s primary tasks and identity.
2. Create semantic color, type, spacing, radius and motion tokens.
3. Implement a shared surface, button, toggle, slider, selection row and focus style.
4. Build theme, material, lighting, motion and accessibility settings where useful.
5. Save preferences locally and provide a reset.
6. Test dark/light themes, busy backgrounds, keyboard access, reduced motion and solid surfaces.
7. Profile scrolling and idle rendering on each supported platform.
8. Keep artwork, navigation and product-specific controls appropriate to the app.

Preserve the visual language while adapting the content and controls to each product.


## Playback overlay · 0.3.13

Use one visibility state for transport, toast settings and timed skip actions. Controls fade over 200 ms after three seconds without pointer interaction. An open menu, an active seek or VoiceOver keeps controls available. Reduced Motion disables the fade and menu spring. Never let a hidden overlay intercept clicks.

The toast is a circular 42-point control at the lower left. Keep the time-sensitive skip action on the opposite side. Show that action only within a real intro/outro interval; do not infer timestamps from episode length. Media controls stay white over a dark glass surface, using the current accent for emphasis.

Provide three menu arrangements: **1 · Stack**, **2 · Row**, **3 · Fan**. Categories open a readable glass panel with a 280-point maximum width. Compact players use a popover to avoid clipping. The visual reference is a floating category menu with a short slide-in transition; no franchise icons, sounds or artwork are bundled.

HDR controls describe actual platform capability. macOS 26 supports explicit dynamic range selection; older builds use the system default. Audio and subtitle menus list only the current file’s selectable tracks. Subtitle styling does not claim to alter captions burned into the video.
