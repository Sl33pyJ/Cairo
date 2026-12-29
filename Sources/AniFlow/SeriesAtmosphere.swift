import SwiftUI
import CoreImage
import AppKit

// Downsample and blur once off the UI thread. Keep only a small in-memory cache.
actor ArtworkAtmosphereCache {
    static let shared = ArtworkAtmosphereCache()
    private var images: [String: NSImage] = [:]
    private var order: [String] = []
    private let context = CIContext(options: [.cacheIntermediates: false])

    func clear() { images.removeAll(); order.removeAll() }

    func image(for url: URL, quality: String = "High") async -> NSImage? {
        let key = url.absoluteString + "|" + quality
        if let image = images[key] { return image }
        let data: Data
        if url.isFileURL && Store.isDesignDemo {
            guard let local = try? Data(contentsOf: url) else { return nil }
            data = local
        } else {
            guard url.scheme == "https",
                  let remote = await ArtworkStore.shared.data(for: url) else { return nil }
            data = remote
        }
        guard !Task.isCancelled, let source = CIImage(data: data), !source.extent.isEmpty else { return nil }
        let lowMemory = UserDefaults.standard.bool(forKey: "storage.lowMemory")
        let limit: CGFloat = quality == "High" && !lowMemory ? 2400 : 1200
        let scale = min(1, limit / max(source.extent.width, source.extent.height))
        let small = source.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let blurred = small.clampedToExtent().applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 38])
            .cropped(to: small.extent)
        guard let cg = context.createCGImage(blurred, from: small.extent) else { return nil }
        let image = NSImage(cgImage: cg, size: .zero)
        images[key] = image; order.append(key)
        while order.count > (lowMemory ? 3 : 8) { images.removeValue(forKey: order.removeFirst()) }
        return image
    }
}

struct SeriesAtmosphere: View {
    @EnvironmentObject var look: Appearance
    @Environment(\.accessibilityReduceTransparency) private var solid
    let url: String?
    @State private var image: NSImage?
    var body: some View {
        GeometryReader { geo in
            ZStack {
                if let image, !solid {
                    Image(nsImage: image).resizable().scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height).clipped()
                        .opacity(look.artworkStrength)
                    LinearGradient(colors: [look.style.base.opacity(0.52), look.style.base.opacity(0.30), look.style.base.opacity(0.90)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                }
            }.frame(width: geo.size.width, height: geo.size.height).clipped()
        }
        .opacity(look.opacity)
        .ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
        .task(id: (url ?? "") + look.artworkQuality) {
            image = nil
            guard let url = url.flatMap(URL.init(string:)) else { return }
            let result = await ArtworkAtmosphereCache.shared.image(for: url, quality: look.artworkQuality)
            if !Task.isCancelled { image = result }
        }
    }
}

// A within-window material can sample the app's artwork behind the settings panel.
struct SettingsGlass: View {
    var artworkURL: String? = nil
    @State private var artwork: NSImage?
    @EnvironmentObject var look: Appearance
    @Environment(\.accessibilityReduceTransparency) private var solid
    var body: some View {
        ZStack {
            if !solid {
                if look.glass && look.cardSurfaces {
                    Rectangle().fill(.ultraThinMaterial).opacity(look.opacity * 0.25)
                }
                if look.artworkBackdrop, let artwork {
                    GeometryReader { geo in
                        Image(nsImage: artwork).resizable().scaledToFill()
                            .frame(width: geo.size.width, height: geo.size.height).clipped()
                    }.opacity(look.artworkStrength * look.opacity)
                }
                look.style.base.opacity(look.opacity)
            } else {
                look.style.base
            }
        }
        .allowsHitTesting(false)
        .task(id: (artworkURL ?? "") + look.artworkQuality) {
            artwork = nil
            guard let url = artworkURL.flatMap(URL.init(string:)) else { return }
            let image = await ArtworkAtmosphereCache.shared.image(for: url, quality: look.artworkQuality)
            if !Task.isCancelled { artwork = image }
        }
    }
}
private struct WithinWindowMaterial: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .withinWindow
        view.state = .active
        return view
    }
    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

// A spring-driven switch with a draggable thumb and optional alignment feedback.
struct MagneticSwitchStyle: ToggleStyle {
    var compact: Bool
    init(compact: Bool = false) { self.compact = compact }
    @AppStorage("controls.magnetic") private var magnetic = true
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.isEnabled) private var enabled
    @EnvironmentObject private var look: Appearance
    @State private var drag: CGFloat = 0
    @State private var dragging = false
    @State private var crossed = false

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 12) {
            if !compact {
                configuration.label
                Spacer(minLength: 12)
            }
            if magnetic {
                let position: CGFloat = configuration.isOn ? 16 : 0
                Button {
                    set(!configuration.isOn, configuration: configuration)
                } label: {
                    ZStack(alignment: .leading) {
                        Capsule().fill(configuration.isOn ? look.style.accent : look.style.foreground.opacity(0.18))
                        Capsule().strokeBorder(.white.opacity(0.20), lineWidth: 0.7)
                        Circle().fill(.white)
                            .shadow(color: .black.opacity(0.20), radius: 2, y: 1)
                            .frame(width: 16, height: 16)
                            .offset(x: 3 + min(16, max(0, position + drag)))
                    }
                    .frame(width: 38, height: 22)
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .simultaneousGesture(DragGesture(minimumDistance: 3)
                    .onChanged { value in
                        guard enabled else { return }
                        dragging = true
                        drag = value.translation.width
                        let side = position + drag >= 8
                        if side != crossed {
                            crossed = side
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        }
                    }
                    .onEnded { _ in
                        guard dragging else { return }
                        let target = position + drag >= 8
                        dragging = false
                        withAnimation(reduced ? nil : .spring(response: 0.26, dampingFraction: 0.65)) {
                            configuration.isOn = target
                            drag = 0
                        }
                    })
                .onHover { hovering in
                    if hovering { crossed = configuration.isOn }
                }
                .accessibilityValue(configuration.isOn ? "On" : "Off")
                .accessibilityAddTraits(configuration.isOn ? [.isSelected] : [])
                .disabled(!enabled)
            } else {
                Toggle("Switch", isOn: configuration.$isOn).labelsHidden().toggleStyle(.switch)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private func set(_ value: Bool, configuration: Configuration) {
        guard !dragging else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        withAnimation(reduced ? nil : .spring(response: 0.26, dampingFraction: 0.65)) {
            configuration.isOn = value
        }
    }
}

struct SettingsSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Toggle(isOn: configuration.$isOn) { configuration.label }
            .toggleStyle(MagneticSwitchStyle())
    }
}
