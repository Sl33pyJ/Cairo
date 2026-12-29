import SwiftUI

enum DockLayout: String, CaseIterable, Identifiable {
    case bottom = "Bottom Pill"
    case top = "Top Capsule"
    case rail = "Left Floating Rail"
    case corner = "Compact Corner Dock"
    case split = "Split Glass Dock"
    case adaptive = "Adaptive Glass Dock"

    var id: String { rawValue }
    var description: String {
        switch self {
        case .bottom: "A floating pill centered over the bottom of the page."
        case .top: "A floating capsule over the top of the page."
        case .rail: "A compact vertical dock along the left edge."
        case .corner: "An icon dock in the lower right corner."
        case .split: "Navigation and utilities in separate bottom groups."
        case .adaptive: "A bottom dock that switches to a rail in narrow windows."
        }
    }
}

// Shared surface for all dock placements, using the active Cairo palette.
struct DockSurface: ViewModifier {
    @EnvironmentObject private var look: Appearance
    @Environment(\.accessibilityReduceTransparency) private var reduced
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        content
            .padding(6)
            .background {
                if look.glass && !reduced {
                    shape.fill(.thickMaterial)
                        .overlay(shape.fill(look.style.base.opacity(0.12 + look.transparency * 0.18)))
                } else {
                    shape.fill(look.style.base)
                }
            }
            .overlay {
                shape.strokeBorder(
                    LinearGradient(colors: [look.style.highlight.opacity(0.42),
                                            look.style.foreground.opacity(0.07),
                                            look.style.accent.opacity(0.34)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
                    .allowsHitTesting(false)
            }
            .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
    }
}

struct CairoDock: View {
    @EnvironmentObject private var look: Appearance
    @Environment(\.accessibilityReduceMotion) private var reduced
    let layout: DockLayout
    let narrow: Bool
    let showLabels: Bool
    let selected: KairoSection
    let navigate: (KairoSection) -> Void
    let settings: () -> Void
    @Namespace private var selection

    private var vertical: Bool { layout == .rail || (layout == .adaptive && narrow) }
    private var iconsOnly: Bool { !showLabels || vertical || layout == .corner || narrow }
    private let sections: [KairoSection] = [.discover, .library, .schedule]

    var body: some View {
        Group {
            if layout == .split && !narrow {
                HStack {
                    group(sections, settingsButton: false)
                    Spacer(minLength: 12)
                    group([], settingsButton: true)
                }
            } else {
                group(sections, settingsButton: true)
            }
        }
        .animation(reduced ? nil : look.sidebarAnimation, value: selected)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Cairo navigation")
    }

    private func group(_ items: [KairoSection], settingsButton: Bool) -> some View {
        let stack = vertical ? AnyLayout(VStackLayout(spacing: 4)) : AnyLayout(HStackLayout(spacing: 4))
        return stack {
            ForEach(items, id: \.self) { item in
                dockButton(item.rawValue, icon: item.icon, active: selected == item) { navigate(item) }
            }
            if settingsButton {
                dockButton("Settings", icon: "gearshape", active: false, action: settings)
            }
        }
        .modifier(DockSurface())
    }

    private func dockButton(_ title: String, icon: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 15, weight: .medium))
                if !iconsOnly { Text(title).font(.system(size: 12, weight: .semibold)) }
            }
            .foregroundStyle(active ? look.style.foreground : look.style.foreground.opacity(0.72))
            .padding(.horizontal, iconsOnly ? 10 : 12)
            .frame(minHeight: 34)
            .background {
                if active {
                    Capsule().fill(look.style.accent.opacity(0.20))
                        .overlay { Capsule().strokeBorder(look.style.accent.opacity(0.45)) }
                        .matchedGeometryEffect(id: "dock selection", in: selection)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(DockButtonStyle())
        .accessibilityLabel(title)
        .accessibilityAddTraits(active ? [.isSelected] : [])
        .help(title)
    }
}

private struct DockButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        DockButton(configuration: configuration)
    }
    private struct DockButton: View {
        @EnvironmentObject private var look: Appearance
        @Environment(\.accessibilityReduceMotion) private var reduced
        @Environment(\.isFocused) private var focused
        @State private var hovering = false
        let configuration: ButtonStyleConfiguration
        var body: some View {
            configuration.label
                .background(Capsule().fill(look.style.foreground.opacity(configuration.isPressed ? 0.14 : hovering ? 0.07 : 0)))
                .shadow(color: look.style.accent.opacity(hovering && look.bloom ? 0.38 : 0), radius: 8)
                .overlay { if focused { Capsule().strokeBorder(look.style.accent, lineWidth: 2).allowsHitTesting(false) } }
                .animation(reduced ? nil : look.controlAnimation, value: hovering)
                .onHover { hovering = $0 }
        }
    }
}
