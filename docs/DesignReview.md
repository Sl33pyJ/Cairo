# Design review

The previous settings sheet was opaque on macOS, and selection animated the entire settings hierarchy. Cairo now presents settings inside the main window, selects pages immediately and uses a separate artwork layer with adjustable tint. Series backdrops are downsampled and blurred once, then cached. The compact navigation rail uses consistent hit targets and selected states.

Native scrolling remains under macOS control. Cairo’s ambient layer can request a display-following, 120, 60 or 30 Hz timeline. Actual frame delivery depends on hardware, power policy and system scheduling. The preview video is rendered from demo window captures at 60 FPS and does not measure live rendering performance.

## References

- [Apple: presentation backgrounds](https://developer.apple.com/documentation/swiftui/view/presentationbackground%28_%3A%29) — macOS sheets have opaque backgrounds.
- [Apple: SwiftUI performance](https://developer.apple.com/documentation/Xcode/understanding-and-improving-swiftui-performance) — keep updates focused and view computations inexpensive.
- [Apple: animations](https://developer.apple.com/documentation/SwiftUI/Animations) — state-driven, scoped transitions.
- [Apple: Reduce Transparency](https://developer.apple.com/documentation/swiftui/environmentvalues/accessibilityreducetransparency) — use opaque backgrounds when requested.

Preview captures use the built-in design-demo mode and original fictional artwork. They do not contain a personal library.
