import SwiftUI

// Cairo's desktop interpretation of the Sleepy Builds visual system.
enum CairoDesign {
    enum Radius {
        static let window: CGFloat = 22
        static let settings: CGFloat = 16
        static let card: CGFloat = 15
        static let control: CGFloat = 10
    }
    enum Space {
        static let small: CGFloat = 7
        static let row: CGFloat = 9
        static let section: CGFloat = 16
    }
    enum TypeStyle {
        static let section = Font.system(size: 10, weight: .bold, design: .monospaced)
        static let title = Font.system(size: 28, weight: .semibold, design: .rounded)
        static let page = Font.system(size: 36, weight: .semibold)
        static let heading = Font.system(size: 21, weight: .semibold)
        static let supporting = Font.system(size: 13)
        static let label = Font.system(size: 13, weight: .medium)
        static let caption = Font.system(size: 11)
    }
    static let hoverIn = 0.145
    static let hoverOut = 0.230
    static let selectionDuration = 0.285
    static let controlDuration = 0.180
    static let trackHeight: CGFloat = 2.25
    static let thumbSize: CGFloat = 10
}

extension ThemeStyle {
    var quietSurface: Color { foreground.opacity(isLight ? 0.045 : 0.035) }
    var selectedSurface: Color { accent.opacity(isLight ? 0.16 : 0.20) }
    var selectionEdge: Color { accent.opacity(0.52) }
    var separator: Color { foreground.opacity(0.09) }
}

// Keyboard and pointer feedback for artwork. The hit target stays fixed.
struct ArtworkButtonStyle: ButtonStyle {
    var radius: CGFloat = 13
    func makeBody(configuration: Configuration) -> some View {
        ArtworkButton(configuration: configuration, radius: radius)
    }
    private struct ArtworkButton: View {
        let configuration: ButtonStyleConfiguration
        let radius: CGFloat
        @EnvironmentObject private var look: Appearance
        @Environment(\.accessibilityReduceMotion) private var reduced
        @Environment(\.colorSchemeContrast) private var contrast
        @Environment(\.isFocused) private var focused
        @State private var hovering = false
        var body: some View {
            let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
            configuration.label
                .overlay {
                    if focused || contrast == .increased {
                        shape.strokeBorder(look.style.foreground, lineWidth: focused ? 2 : 1)
                            .allowsHitTesting(false)
                    } else if hovering {
                        shape.strokeBorder(look.style.highlight.opacity(0.65), lineWidth: 1)
                            .allowsHitTesting(false)
                    }
                }
                .background {
                    shape.fill(look.style.accent.opacity(hovering && look.bloom ? 0.32 : 0))
                        .shadow(color: look.style.accent.opacity(hovering && look.bloom ? 0.65 * look.glowStrength : 0), radius: 14)
                        .shadow(color: look.style.highlight.opacity(hovering && look.bloom ? 0.25 : 0), radius: 5)
                        .allowsHitTesting(false)
                }
                .opacity(configuration.isPressed ? 0.88 : 1)
                .animation(reduced ? nil : look.controlAnimation, value: hovering)
                .onHover { hovering = $0 }
        }
    }
}

// Keep the navigation surface still while lighting only its symbol.
struct HistoryGlyphStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        HistoryGlyph(configuration: configuration)
    }
    private struct HistoryGlyph: View {
        let configuration: ButtonStyleConfiguration
        @EnvironmentObject private var look: Appearance
        @Environment(\.accessibilityReduceMotion) private var reduced
        @State private var hovering = false
        var body: some View {
            configuration.label
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(look.style.foreground.opacity(configuration.isPressed || hovering ? 1 : 0.75))
                .shadow(color: look.style.highlight.opacity(hovering && look.bloom ? look.glowStrength : 0), radius: 5)
                .frame(width: 32, height: 32)
                .background(look.style.foreground.opacity(0.045), in: Circle())
                .overlay { Circle().strokeBorder(look.style.highlight.opacity(0.22), lineWidth: 0.8) }
                .contentShape(Circle())
                .onHover { hovering = $0 }
                .animation(reduced ? nil : look.controlAnimation, value: hovering)
        }
    }
}

// Apply the halo outside the clipped artwork, with equal space on every edge.
struct ArtworkHalo: ViewModifier {
    let radius: CGFloat
    @EnvironmentObject private var look: Appearance
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var hovering = false
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background {
                shape.fill(look.style.accent.opacity(hovering && look.bloom ? 0.40 : 0))
                    .shadow(color: look.style.accent.opacity(hovering && look.bloom ? 0.65 * look.glowStrength : 0), radius: 14)
                    .shadow(color: look.style.highlight.opacity(hovering && look.bloom ? 0.25 : 0), radius: 5)
                    .allowsHitTesting(false)
            }
            .onHover { hovering = $0 }
            .animation(reduced ? nil : look.controlAnimation, value: hovering)
    }
}

struct FeaturedNavigation: View {
    let previous: () -> Void
    let next: () -> Void
    var body: some View {
        HStack {
            arrow("chevron.left", help: "Previous featured title", action: previous)
            Spacer()
            arrow("chevron.right", help: "Next featured title", action: next)
        }
        .padding(16)
    }
    private func arrow(_ icon: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 32, height: 32)
                .background(.black.opacity(0.55), in: Circle())
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help)
    }
}

// Scroll views need space inside their clipping boundary for artwork shadows.
struct ShelfGlowSpace: ViewModifier {
    func body(content: Content) -> some View {
        content.padding(20)
    }
}

// Shared section typography keeps metadata subordinate to titles.
struct CairoSectionTitle: View {
    let title: String
    var body: some View {
        Text(title).font(CairoDesign.TypeStyle.heading).tracking(-0.5)
            .accessibilityAddTraits(.isHeader)
    }
}

// A restrained, palette-aware outline for artwork at any display size.
struct ArtworkOutline: View {
    @EnvironmentObject private var look: Appearance
    @Environment(\.colorSchemeContrast) private var contrast
    var radius: CGFloat
    var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .strokeBorder(
                LinearGradient(colors: [
                    look.style.highlight.opacity(contrast == .increased ? 0.8 : 0.40),
                    look.style.accent.opacity(contrast == .increased ? 0.7 : 0.20),
                    look.style.highlight.opacity(contrast == .increased ? 0.8 : 0.32)
                ], startPoint: .topLeading, endPoint: .bottomTrailing),
                lineWidth: 1
            )
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

// Fade the material into the scrolling content at the lower edge.
struct FadingToolbarGlass: View {
    @EnvironmentObject private var look: Appearance
    @Environment(\.accessibilityReduceTransparency) private var reduced
    var body: some View {
        GeometryReader { geo in
            if look.glass && !reduced {
                Rectangle().fill(.regularMaterial)
                    .overlay { look.style.base.opacity(0.22) }
                    .frame(height: geo.size.height + 16)
                    .mask(alignment: .top) {
                        LinearGradient(stops: [.init(color: .black, location: 0),
                                               .init(color: .black, location: 0.68),
                                               .init(color: .clear, location: 1)],
                                       startPoint: .top, endPoint: .bottom)
                    }
            } else {
                look.style.base
            }
        }
        .allowsHitTesting(false)
    }
}
