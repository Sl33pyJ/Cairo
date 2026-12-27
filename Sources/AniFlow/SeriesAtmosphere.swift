import SwiftUI
import CoreImage
import AppKit

// Downsample and blur once off the UI thread. Keep only a small in-memory cache.
actor ArtworkAtmosphereCache {
    static let shared = ArtworkAtmosphereCache()
    private var images: [String: NSImage] = [:]
    private var order: [String] = []
    private let context = CIContext(options: [.cacheIntermediates: false])

    func image(for url: URL, quality: String = "High") async -> NSImage? {
        let key = url.absoluteString + "|" + quality
        if let image = images[key] { return image }
        let data: Data
        if url.isFileURL && Store.isDesignDemo {
            guard let local = try? Data(contentsOf: url) else { return nil }
            data = local
        } else {
            guard url.scheme == "https",
                  let (remote, response) = try? await URLSession.shared.data(from: url),
                  let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return nil }
            data = remote
        }
        guard !Task.isCancelled, let source = CIImage(data: data), !source.extent.isEmpty else { return nil }
        let limit: CGFloat = quality == "High" ? 2400 : 1200
        let scale = min(1, limit / max(source.extent.width, source.extent.height))
        let small = source.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let blurred = small.clampedToExtent().applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 38])
            .cropped(to: small.extent)
        guard let cg = context.createCGImage(blurred, from: small.extent) else { return nil }
        let image = NSImage(cgImage: cg, size: .zero)
        images[key] = image; order.append(key)
        if order.count > 8 { images.removeValue(forKey: order.removeFirst()) }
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

struct SettingsSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 12) {
            configuration.label
            Spacer(minLength: 12)
            Toggle(configuration.isOn ? "On" : "Off", isOn: configuration.$isOn)
                .labelsHidden().toggleStyle(.switch)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
