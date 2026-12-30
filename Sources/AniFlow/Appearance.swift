import SwiftUI
import AppKit

// Adapted from the local Arcveil appearance system for AniFlow's library interface.
enum LibraryTheme: String, CaseIterable, Identifiable {
    case cinema = "Cinema", ember = "Ember", violet = "Violet", midnight = "Midnight", pearl = "Pearl"
    case arc = "Arcveil", neon = "Neon Drift", gruv = "Gruvbox", mocha = "Catppuccin Mocha", nord = "Nord"
    case dracula = "Dracula", tokyo = "Tokyo Night", solar = "Solarized Dark", rose = "Rosé Pine"
    case daylight = "Daylight", mist = "Morning Mist", sakura = "Sakura"
    var id: String { rawValue }
    // Base, accent, highlight. Palette values follow the local Arcveil appearance roles.
    var colors: (Int, Int, Int) {
        switch self {
        case .cinema: (0x101010, 0xd8d8d8, 0xffffff)
        case .ember: (0x14110f, 0xff842f, 0xffcd86)
        case .violet: (0x14111d, 0xb69aff, 0xe9baff)
        case .midnight: (0x0d1720, 0x73c7eb, 0xb5e7ee)
        case .pearl: (0xf0ebe4, 0xb85322, 0xe0a273)
        case .arc: (0x121827, 0x63e8e3, 0xb8a3ff)
        case .neon: (0x0b1026, 0x52dfff, 0xff58ae)
        case .gruv: (0x282828, 0xfabd2f, 0xb8bb26)
        case .mocha: (0x1e1e2e, 0xcba6f7, 0x89dceb)
        case .nord: (0x2e3440, 0x88c0d0, 0xa3be8c)
        case .dracula: (0x282a36, 0xbd93f9, 0xff79c6)
        case .tokyo: (0x1a1b26, 0x7aa2f7, 0x9ece6a)
        case .solar: (0x002b36, 0x2aa198, 0xb58900)
        case .rose: (0x191724, 0xebbcba, 0xc4a7e7)
        case .daylight: (0xf5f6fa, 0x435db5, 0x7595dd)
        case .mist: (0xe8f1ef, 0x28746e, 0x68a69d)
        case .sakura: (0xf8eaf0, 0xa34272, 0xdb86ac)
        }
    }
    var isLight: Bool { [.pearl, .daylight, .mist, .sakura].contains(self) }
    var accent: Color { Color(hex: colors.1) }
    var highlight: Color { Color(hex: colors.2) }
    var base: Color { Color(hex: colors.0) }
    var foreground: Color { Color(hex: isLight ? 0x282320 : 0xf6f0e9) }
    var muted: Color { foreground.opacity(isLight ? 0.66 : 0.58) }
    var scheme: ColorScheme { isLight ? .light : .dark }
}
extension Color {
    init(hex: Int) { self.init(red: Double((hex >> 16) & 255) / 255, green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255) }
}
@MainActor final class Appearance: ObservableObject {
    static let maximumTransparency = 0.50
    @Published var menuMascot: MenuMascot {
        didSet { defaults.set(menuMascot.rawValue, forKey: "appearance.menuMascot") }
    }
    @Published var dockLayout: DockLayout { didSet { defaults.set(dockLayout.rawValue, forKey: "appearance.dockLayout") } }
    @Published var theme: LibraryTheme {
        willSet { saveMaterialProfile() }
        didSet {
            defaults.set(theme.rawValue, forKey: "appearance.theme")
            imported = nil; overrides = [:]
            loadMaterialProfile()
        }
    }
    @Published var imported: String? {
        didSet { defaults.set(imported, forKey: "appearance.imported") }
    }
    @Published var overrides: [String: Int] = [:] {
        didSet { defaults.set(overrides, forKey: "appearance.overrides") }
    }
    var style: ThemeStyle {
        let entry = imported.flatMap { PaletteEntry.byID[$0] }
        let base = overrides["Background"] ?? entry?.base ?? theme.colors.0
        let accent = overrides["Accent"] ?? entry?.accent ?? theme.colors.1
        let highlight = overrides["Highlight"] ?? entry?.highlight ?? theme.colors.2
        let light = Double((base >> 16) & 255) * 0.2126 + Double((base >> 8) & 255) * 0.7152 + Double(base & 255) * 0.0722 > 140
        let text = overrides["Text"] ?? entry?.text ?? (light ? 0x242424 : 0xf2f2f2)
        let accentLight = Double((accent >> 16) & 255) * 0.2126 + Double((accent >> 8) & 255) * 0.7152 + Double(accent & 255) * 0.0722 > 145
        return ThemeStyle(base: Color(hex: base), accent: Color(hex: accent), highlight: Color(hex: highlight), foreground: Color(hex: text), isLight: light, onAccent: accentLight ? Color(hex: 0x171717) : .white)
    }
    func colorValue(_ role: String) -> Int {
        let entry = imported.flatMap { PaletteEntry.byID[$0] }
        let values: [String: Int] = [
            "Background": entry?.base ?? theme.colors.0,
            "Accent": entry?.accent ?? theme.colors.1,
            "Highlight": entry?.highlight ?? theme.colors.2,
            "Text": entry?.text ?? (style.isLight ? 0x242424 : 0xf2f2f2)
        ]
        return overrides[role] ?? values[role] ?? 0xffffff
    }
    var selectedName: String { imported ?? theme.rawValue }
    func select(_ entry: PaletteEntry) {
        saveMaterialProfile()
        imported = entry.id; overrides = [:]
        loadMaterialProfile()
    }
    private func saveMaterialProfile() {
        defaults.set(["window": opacity, "settings": panelTint, "clear": clearWindow ? 1.0 : 0.0,
                      "blur": glass ? 1.0 : 0.0, "cards": cardSurfaces ? 1.0 : 0.0],
                     forKey: "appearance.materialProfile." + selectedName)
    }
    private func loadMaterialProfile() {
        let profile = defaults.dictionary(forKey: "appearance.materialProfile." + selectedName) as? [String: Double]
        opacity = max(1 - Self.maximumTransparency, min(1, profile?["window"] ?? 0.86))
        panelTint = profile?["settings"] ?? 0.42
        glass = (profile?["blur"] ?? 1) > 0.5
        cardSurfaces = (profile?["cards"] ?? 1) > 0.5
        if (profile?["clear"] ?? 0) > 0.5 { opacity = 1 - Self.maximumTransparency }
        clearWindow = false
    }
    @Published var opacity: Double { didSet { defaults.set(opacity, forKey: "appearance.opacity") } }
    var transparency: Double {
        get { min(Self.maximumTransparency, max(0, 1 - opacity)) }
        set {
            opacity = 1 - min(Self.maximumTransparency, max(0, newValue))
            clearWindow = false
        }
    }
    // The control spans 1–100 while the material spans 0–50% transparency.
    var transparencyPosition: Double {
        get { 1 + 99 * transparency / Self.maximumTransparency }
        set { transparency = (min(100, max(1, newValue)) - 1) / 99 * Self.maximumTransparency }
    }
    @Published var glass: Bool { didSet { defaults.set(glass, forKey: "appearance.glass") } }
    @Published var clearWindow: Bool { didSet { defaults.set(clearWindow, forKey: "appearance.clearWindow") } }
    @Published var bloom: Bool { didSet { defaults.set(bloom, forKey: "appearance.bloom") } }
    @Published var motion: Bool { didSet { defaults.set(motion, forKey: "appearance.motion") } }
    @Published var grain: Bool { didSet { defaults.set(grain, forKey: "appearance.grain") } }
    @Published var refreshQuality: String { didSet { defaults.set(refreshQuality, forKey: "motion.refreshQuality") } }
    @Published var scrollEffects: Bool { didSet { defaults.set(scrollEffects, forKey: "motion.scrollEffects") } }
    @Published var artworkQuality: String { didSet { defaults.set(artworkQuality, forKey: "appearance.artworkQuality") } }
    var motionFrameInterval: Double? {
        switch refreshQuality {
        case "120 Hz": return 1.0 / 120
        case "60 Hz": return 1.0 / 60
        case "30 Hz": return 1.0 / 30
        default: return nil
        }
    }
    @Published var artworkBackdrop: Bool { didSet { defaults.set(artworkBackdrop, forKey: "appearance.artworkBackdrop") } }
    @Published var artworkStrength: Double { didSet { defaults.set(artworkStrength, forKey: "appearance.artworkStrength") } }
    @Published var panelTint: Double { didSet { defaults.set(panelTint, forKey: "appearance.panelTint") } }
    @Published var cardSurfaces: Bool { didSet { defaults.set(cardSurfaces, forKey: "appearance.cards") } }
    @Published var glowStrength: Double { didSet { defaults.set(glowStrength, forKey: "appearance.glowStrength") } }
    @Published var energyMode: String { didSet { defaults.set(energyMode, forKey: "motion.energy") } }
    @Published var motionStyle: String { didSet { defaults.set(motionStyle, forKey: "motion.style") } }
    @Published var motionSpeed: Double { didSet { defaults.set(motionSpeed, forKey: "motion.speed") } }
    @Published var animatePages: Bool { didSet { defaults.set(animatePages, forKey: "motion.pages") } }
    @Published var animateSidebar: Bool { didSet { defaults.set(animateSidebar, forKey: "motion.sidebar") } }
    @Published var animateControls: Bool { didSet { defaults.set(animateControls, forKey: "motion.controls") } }
    @Published var ambient: Bool { didSet { defaults.set(ambient, forKey: "motion.ambient") } }
    @Published private(set) var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    @Published private(set) var appActive = NSApp?.isActive ?? true
    private var observers: [NSObjectProtocol] = []
    var savingEnergy: Bool { energyMode == "Always" || (energyMode == "Automatic" && lowPower) }
    var motionAllowed: Bool { motion && !savingEnergy }
    var pageAnimation: Animation? {
        guard motionAllowed && animatePages else { return nil }
        return .timingCurve(0.20, 0.72, 0.22, 1, duration: (motionStyle == "Cinematic" ? 0.48 : 0.34) / motionSpeed)
    }
    var sidebarAnimation: Animation? {
        guard motionAllowed && animateSidebar else { return nil }
        return .timingCurve(0.22, 0.72, 0.24, 1, duration: 0.38 / motionSpeed)
    }
    func sidebarAnimationIfAllowed(reduced: Bool) -> Animation? { reduced ? nil : sidebarAnimation }
    var controlAnimation: Animation? {
        guard motionAllowed && animateControls else { return nil }
        return .easeOut(duration: CairoDesign.controlDuration / motionSpeed)
    }
    func resetMotion() {
        motion = true; energyMode = "Automatic"; motionStyle = "Balanced"; motionSpeed = 1
        animatePages = true; animateSidebar = true; animateControls = true; ambient = true
        refreshQuality = "Display"; scrollEffects = true
    }
    @Published var favoriteThemes: Set<String> {
        didSet { defaults.set(favoriteThemes.sorted(), forKey: "appearance.favoriteThemes") }
    }
    @Published var favoriteAccents: [Int] {
        didSet { defaults.set(favoriteAccents, forKey: "appearance.favoriteAccents") }
    }
    private let defaults: UserDefaults
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        favoriteThemes = Set(defaults.stringArray(forKey: "appearance.favoriteThemes") ?? [])
        favoriteAccents = defaults.array(forKey: "appearance.favoriteAccents") as? [Int] ?? []
        menuMascot = MenuMascot(rawValue: defaults.string(forKey: "appearance.menuMascot") ?? "") ?? .toast
        dockLayout = DockLayout(rawValue: defaults.string(forKey: "appearance.dockLayout") ?? "") ?? .bottom
        if !defaults.bool(forKey: "appearance.cinemaIntroduced") {
            theme = .cinema
            defaults.set(LibraryTheme.cinema.rawValue, forKey: "appearance.theme")
            defaults.set(true, forKey: "appearance.cinemaIntroduced")
        } else {
            theme = LibraryTheme(rawValue: defaults.string(forKey: "appearance.theme") ?? "") ?? .cinema
        }
        imported = defaults.string(forKey: "appearance.imported")
        overrides = defaults.dictionary(forKey: "appearance.overrides") as? [String: Int] ?? [:]
        opacity = defaults.object(forKey: "appearance.opacity") == nil ? 0.86 : min(1, max(1 - Self.maximumTransparency, defaults.double(forKey: "appearance.opacity")))
        glass = defaults.object(forKey: "appearance.glass") as? Bool ?? true
        clearWindow = defaults.object(forKey: "appearance.clearWindow") as? Bool ?? false
        bloom = defaults.object(forKey: "appearance.bloom") as? Bool ?? true
        motion = defaults.object(forKey: "appearance.motion") as? Bool ?? true
        grain = defaults.object(forKey: "appearance.grain") as? Bool ?? true
        refreshQuality = defaults.string(forKey: "motion.refreshQuality") ?? "Display"
        scrollEffects = defaults.object(forKey: "motion.scrollEffects") as? Bool ?? true
        artworkQuality = defaults.string(forKey: "appearance.artworkQuality") ?? "High"
        artworkBackdrop = defaults.object(forKey: "appearance.artworkBackdrop") as? Bool ?? true
        artworkStrength = defaults.object(forKey: "appearance.artworkStrength") == nil ? 0.70 : min(1, max(0, defaults.double(forKey: "appearance.artworkStrength")))
        panelTint = defaults.object(forKey: "appearance.panelTint") == nil ? 0.42 : min(1, max(0, defaults.double(forKey: "appearance.panelTint")))
        cardSurfaces = defaults.object(forKey: "appearance.cards") as? Bool ?? true
        glowStrength = defaults.object(forKey: "appearance.glowStrength") == nil ? 0.65 : min(1, max(0, defaults.double(forKey: "appearance.glowStrength")))
        energyMode = defaults.string(forKey: "motion.energy") ?? "Automatic"
        motionStyle = defaults.string(forKey: "motion.style") ?? "Balanced"
        let speed = defaults.object(forKey: "motion.speed") == nil ? 1 : defaults.double(forKey: "motion.speed")
        motionSpeed = min(1.5, max(0.65, speed))
        animatePages = defaults.object(forKey: "motion.pages") as? Bool ?? true
        animateSidebar = defaults.object(forKey: "motion.sidebar") as? Bool ?? true
        animateControls = defaults.object(forKey: "motion.controls") as? Bool ?? true
        ambient = defaults.object(forKey: "motion.ambient") as? Bool ?? true
        // Migrate the former binary clear mode to the continuous opacity value.
        if clearWindow {
            opacity = 1 - Self.maximumTransparency
            clearWindow = false
            defaults.set(1 - Self.maximumTransparency, forKey: "appearance.opacity")
            defaults.set(false, forKey: "appearance.clearWindow")
        }
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled }
        })
        observers.append(center.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.appActive = true }
        })
        observers.append(center.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.appActive = false }
        })
    }
}
private struct MenuPanelEnvironmentKey: EnvironmentKey {
    static let defaultValue = false
}
extension EnvironmentValues {
    var inMenuPanel: Bool {
        get { self[MenuPanelEnvironmentKey.self] }
        set { self[MenuPanelEnvironmentKey.self] = newValue }
    }
}

struct WindowBackdrop: NSViewRepresentable {
    var strength: Double
    var manageWindow = true
    final class Effect: NSVisualEffectView {
        var manageWindow = true
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard manageWindow, let window else { return }
            window.isOpaque = false
            window.backgroundColor = .clear
            window.titlebarAppearsTransparent = true
        }
    }
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = Effect()
        view.manageWindow = manageWindow
        view.blendingMode = .behindWindow; view.material = .underWindowBackground; view.state = .active
        view.alphaValue = min(1, max(0, strength))
        return view
    }
    func updateNSView(_ view: NSVisualEffectView, context: Context) {
        view.alphaValue = min(1, max(0, strength))
        (view as? Effect)?.manageWindow = manageWindow
        guard manageWindow else { return }
        DispatchQueue.main.async {
            guard let window = view.window else { return }
            window.isOpaque = false; window.backgroundColor = .clear; window.titlebarAppearsTransparent = true
        }
    }
}
struct FineGrain: View {
    private static let image: CGImage = {
        var seed: UInt32 = 92831
        let pixels = (0..<16384).map { _ -> UInt8 in seed = seed &* 1664525 &+ 1013904223; return UInt8(seed >> 24) }
        let provider = CGDataProvider(data: Data(pixels) as CFData)!
        return CGImage(width: 128, height: 128, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: 128, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: [], provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
    }()
    var body: some View { Image(decorative: Self.image, scale: 2).resizable(resizingMode: .tile).interpolation(.none).allowsHitTesting(false).accessibilityHidden(true) }
}

// A pair of inset highlights follows the same continuous curve at every scale.
struct LiquidRim: View {
    let radius: CGFloat
    var strength: Double = 1
    @EnvironmentObject private var look: Appearance
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reducedTransparency
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        ZStack {
            if contrast == .increased || reducedTransparency {
                shape.strokeBorder(look.style.foreground.opacity(contrast == .increased ? 0.65 : 0.20), lineWidth: 1)
            } else {
            shape.strokeBorder(
                AngularGradient(colors: [
                    look.style.highlight.opacity(0.35), .white.opacity(0.12),
                    .white.opacity(0.035), look.style.accent.opacity(0.17),
                    .white.opacity(0.05), .white.opacity(0.25), look.style.highlight.opacity(0.35)
                ], center: .center, angle: .degrees(-115)), lineWidth: 0.85)
            shape.inset(by: 1.6).strokeBorder(
                LinearGradient(colors: [.white.opacity(0.11), .clear, .white.opacity(0.045)],
                               startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.5)
            }
        }
        .opacity(contrast == .increased ? 1 : strength)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
struct LibraryBackdrop: View {
    var animated = false
    @Environment(\.inMenuPanel) private var inMenuPanel
    @EnvironmentObject var look: Appearance
    @Environment(\.accessibilityReduceTransparency) private var solid
    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    var body: some View {
        GeometryReader { geo in
            ZStack {
                if !solid { WindowBackdrop(strength: look.glass ? look.opacity * 0.35 : 0, manageWindow: !inMenuPanel) }
                look.style.base.opacity(solid ? 1 : look.opacity)
                Group {
                Ellipse().fill(look.style.accent.opacity(look.style.isLight ? 0.10 : 0.13)).frame(width: geo.size.width * 0.70, height: geo.size.height * 0.65).blur(radius: 100).offset(x: geo.size.width * 0.25, y: -geo.size.height * 0.40)
                Ellipse().fill(look.style.highlight.opacity(0.035)).frame(width: 500, height: 500).blur(radius: 100).offset(x: -geo.size.width * 0.45, y: geo.size.height * 0.40)
                }
                .opacity(solid ? 1 : look.opacity)
                if animated && look.motionAllowed && look.ambient && look.appActive && !solid && !reducedMotion {
                    AmbientLight(color: look.style.highlight, intensity: look.motionStyle == "Cinematic" ? 0.10 : 0.045,
                                 minimumInterval: look.motionFrameInterval)
                        .frame(width: geo.size.width, height: geo.size.height).opacity(look.opacity)
                }
                if look.grain && !solid { FineGrain().opacity((look.style.isLight ? 0.018 : 0.025) * look.opacity).blendMode(.softLight) }
            }.frame(width: geo.size.width, height: geo.size.height).clipped()
        }.ignoresSafeArea().allowsHitTesting(false)
    }
}
struct LibrarySurface: ViewModifier {
    @EnvironmentObject var look: Appearance
    @Environment(\.accessibilityReduceTransparency) private var solid
    var radius: CGFloat = 18
    var elevated = false
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content.background {
            if !look.cardSurfaces && !elevated {
                Color.clear
            } else if solid {
                shape.fill(look.style.base).overlay(shape.fill(look.style.foreground.opacity(elevated ? 0.065 : 0.035)))
            } else {
                ZStack {
                    if look.glass {
                        #if compiler(>=6.2)
                        if #available(macOS 26, *) {
                            shape.fill(.clear).glassEffect(.clear, in: shape)
                                .opacity(look.opacity * (elevated ? 0.50 : 0.35))
                        } else {
                            shape.fill(.ultraThinMaterial).opacity(look.opacity * 0.35)
                        }
                        #else
                        shape.fill(.ultraThinMaterial).opacity(look.opacity * 0.35)
                        #endif
                    }
                    shape.fill(look.style.base.opacity(look.opacity * (elevated ? 0.60 : 0.40)))
                    shape.fill(look.style.foreground.opacity(look.opacity * (elevated ? 0.045 : 0.025)))
                }
            }
        }
        .overlay {
            if look.cardSurfaces || elevated { LiquidRim(radius: radius, strength: solid ? 0.45 : 0.8) }
        }
        .shadow(color: .black.opacity(look.opacity * (elevated ? 0.12 : look.cardSurfaces ? 0.035 : 0)), radius: elevated ? 22 : 10, y: elevated ? 10 : 4)
    }
}
extension View {
    func librarySurface(radius: CGFloat = 18, elevated: Bool = false) -> some View { modifier(LibrarySurface(radius: radius, elevated: elevated)) }
}
struct GlowButtonStyle: ButtonStyle {
    var prominent = false
    var compact = false
    func makeBody(configuration: Configuration) -> some View { GlowButton(configuration: configuration, prominent: prominent, compact: compact) }
    private struct GlowButton: View {
        @EnvironmentObject var look: Appearance
        @Environment(\.accessibilityReduceMotion) var reduceMotion
        @Environment(\.isEnabled) var enabled
        @State var hovered = false
        let configuration: ButtonStyleConfiguration
        let prominent: Bool
        let compact: Bool
        var lit: Bool { enabled && look.bloom && (hovered || configuration.isPressed) }
        var body: some View {
            configuration.label
                .font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, compact ? 10 : 15).padding(.vertical, compact ? 8 : 10)
                .foregroundStyle(prominent ? look.style.onAccent : look.style.foreground)
                .shadow(color: look.style.highlight.opacity(lit && !prominent ? look.glowStrength : 0), radius: 5)
                .background {
                    let shape = RoundedRectangle(cornerRadius: compact ? 9 : 12, style: .continuous)
                    shape.fill(prominent ? look.style.accent : look.style.foreground.opacity(configuration.isPressed ? 0.12 : lit ? 0.065 : 0.025))
                    if prominent {
                        shape.strokeBorder(look.style.highlight.opacity(0.4), lineWidth: 0.8)
                    }
                }
                .overlay { if look.glass && prominent { LiquidRim(radius: compact ? 9 : 12, strength: lit ? 0.9 : 0.35) } }
                .shadow(color: look.style.accent.opacity(lit ? 0.36 : 0), radius: 9)
                .scaleEffect(configuration.isPressed && look.motionAllowed && look.animateControls && !reduceMotion ? 0.975 : 1)
                .opacity(enabled ? 1 : 0.36)
                .animation(!reduceMotion ? look.controlAnimation : nil, value: hovered)
                .animation(!reduceMotion ? look.controlAnimation : nil, value: configuration.isPressed)
                .onHover { hovered = $0 }
        }
    }
}
struct EmberSlider: View {
    @EnvironmentObject var look: Appearance
    @Binding var value: Double
    var range: ClosedRange<Double> = 0...1
    let label: String
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack { Text(label); Spacer(); Text("\(Int(value * 100))%").monospacedDigit().foregroundStyle(look.style.muted) }.font(.system(size: 12))
            CairoSlider(value: $value, range: range, label: label)
        }
    }
}

struct CairoSlider: View {
    @EnvironmentObject private var look: Appearance
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var hovering = false
    @State private var dragging = false
    @FocusState private var focused: Bool
    @Binding var value: Double
    let range: ClosedRange<Double>
    let label: String
    var step: Double? = nil
    private let knob: CGFloat = CairoDesign.thumbSize
    private var fraction: Double {
        guard range.upperBound > range.lowerBound else { return 0 }
        return min(1, max(0, (value - range.lowerBound) / (range.upperBound - range.lowerBound)))
    }
    private func setFraction(_ fraction: Double) {
        let raw = range.lowerBound + min(1, max(0, fraction)) * (range.upperBound - range.lowerBound)
        let snapped = step.map { range.lowerBound + ((raw - range.lowerBound) / $0).rounded() * $0 } ?? raw
        value = min(range.upperBound, max(range.lowerBound, snapped))
    }
    var body: some View {
        GeometryReader { geo in
            let width = max(1, geo.size.width - knob)
            let x = width * fraction
            let lit = enabled && look.bloom && (hovering || dragging || focused)
            ZStack(alignment: .leading) {
                Capsule().fill(look.style.foreground.opacity(0.16))
                    .frame(height: CairoDesign.trackHeight).padding(.horizontal, knob / 2)
                if fraction > 0 {
                    Capsule().fill(LinearGradient(colors: [look.style.highlight, look.style.accent],
                                                   startPoint: .leading, endPoint: .trailing))
                        .frame(width: x + knob / 2, height: CairoDesign.trackHeight)
                        .shadow(color: look.style.accent.opacity(lit ? look.glowStrength * 0.8 : 0), radius: 5)
                        .offset(x: knob / 2)
                }
                Circle().fill(.white)
                    .overlay(Circle().strokeBorder(look.style.accent.opacity(0.75), lineWidth: 1))
                    .frame(width: knob, height: knob)
                    .scaleEffect(dragging ? 1.26 : 1)
                    .shadow(color: look.style.accent.opacity(lit ? look.glowStrength : 0.15), radius: lit ? 6 : 2)
                    .offset(x: x)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { gesture in
                guard enabled else { return }
                dragging = true
                setFraction((gesture.location.x - knob / 2) / width)
            }.onEnded { _ in dragging = false })
        }
        .frame(height: 24)
        .opacity(enabled ? 1 : 0.4)
        .focusable(enabled)
        .focused($focused)
        .onKeyPress(.leftArrow) { adjust(-1); return .handled }
        .onKeyPress(.rightArrow) { adjust(1); return .handled }
        .onHover { hovering = $0 }
        .animation(reduced ? nil : look.controlAnimation, value: hovering)
        .accessibilityLabel(label)
        .accessibilityValue(Text("\(Int(fraction * 100)) percent"))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: adjust(1)
            case .decrement: adjust(-1)
            @unknown default: break
            }
        }
    }
    private func adjust(_ direction: Double) {
        let increment = step ?? (range.upperBound - range.lowerBound) / 100
        value = min(range.upperBound, max(range.lowerBound, value + direction * increment))
    }
}
struct LocalPoster: View {
    @EnvironmentObject var look: Appearance
    let series: Series
    private var cover: NSImage? {
        guard !series.malID.isEmpty else { return nil }
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Chibiori/Covers")
        return NSImage(contentsOf: folder.appendingPathComponent("cover_\(series.malID).jpg"))
    }
    var body: some View {
        if let cover { Image(nsImage: cover).resizable().scaledToFill().accessibilityHidden(true) }
        else if let url = series.artworkURL {
            RemoteArtwork(url: url).accessibilityHidden(true)
        }
        else {
            ZStack {
                LinearGradient(colors: [look.style.accent.opacity(0.22), look.style.base], startPoint: .topLeading, endPoint: .bottomTrailing)
                Image(systemName: "play.rectangle.fill").font(.system(size: 17)).foregroundStyle(look.style.accent.opacity(0.85))
            }.accessibilityHidden(true)
        }
    }
}
struct ReleaseMetrics: View {
    let release: Release
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) { seeders; leechers; size }
            VStack(alignment: .leading, spacing: 6) { HStack(spacing: 16) { seeders; leechers }; size }
        }.font(.system(size: 11, weight: .medium)).monospacedDigit()
    }
    private var seeders: some View { Label("\(release.seeders) seeders", systemImage: "arrow.up.circle").foregroundStyle(.green).accessibilityLabel("\(release.seeders) seeders") }
    private var leechers: some View { Label(release.leechers.map { "\($0) leechers" } ?? "Leechers unavailable", systemImage: "arrow.down.circle").foregroundStyle(.secondary) }
    private var size: some View { Label(release.size ?? "Size unavailable", systemImage: "internaldrive").foregroundStyle(.secondary) }
}

// Selection remains legible in monochrome and when hover effects are disabled.
struct SelectionRow: View {
    @EnvironmentObject private var look: Appearance
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var hovering = false
    let title: String
    let icon: String
    let selected: Bool
    var body: some View {
        Label(title, systemImage: icon)
            .font(.system(size: 13, weight: selected ? .semibold : .medium))
            .foregroundStyle(look.style.foreground.opacity(selected || hovering ? 1 : 0.72))
            .shadow(color: look.style.highlight.opacity(hovering && look.bloom ? look.glowStrength : 0), radius: 5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12).padding(.vertical, 11)
            .background {
                if selected {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(look.style.selectedSurface)
                        .overlay { RoundedRectangle(cornerRadius: CairoDesign.Radius.control, style: .continuous).strokeBorder(look.style.selectionEdge, lineWidth: 1) }
                }
            }
            .contentShape(Rectangle())
            .animation(reduced ? nil : look.controlAnimation, value: hovering)
            .onHover { hovering = $0 }
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
