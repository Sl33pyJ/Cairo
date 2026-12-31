import SwiftUI
import WebKit
import AppKit

@MainActor private final class MediaScrollTracker: ObservableObject {
    @Published var collapse: CGFloat = 0

    func update(_ scroll: NSScrollView) {
        guard let document = scroll.documentView else { return }
        let visible = scroll.documentVisibleRect
        let distance = document.isFlipped ? visible.minY : document.bounds.height - visible.maxY
        let next = min(1, max(0, (distance / 248 * 20).rounded() / 20))
        if next != collapse { collapse = next }
    }
}

private struct MediaScrollTrackerKey: EnvironmentKey {
    static let defaultValue: MediaScrollTracker? = nil
}

private extension EnvironmentValues {
    var mediaScrollTracker: MediaScrollTracker? {
        get { self[MediaScrollTrackerKey.self] }
        set { self[MediaScrollTrackerKey.self] = newValue }
    }
}

/// A native bounds observer avoids geometry preferences being cached by SwiftUI's scroll view.
struct MediaHeroMarker: View {
    @Environment(\.mediaScrollTracker) private var tracker
    var body: some View {
        if let tracker { MediaScrollObserver(tracker: tracker).frame(height: 1).allowsHitTesting(false) }
    }
}

private struct MediaScrollObserver: NSViewRepresentable {
    let tracker: MediaScrollTracker
    final class Marker: NSView {
        weak var tracker: MediaScrollTracker?
        weak var scroll: NSScrollView?
        var observer: NSObjectProtocol?
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard window != nil else { return }
            DispatchQueue.main.async { [weak self] in self?.attach() }
        }
        func attach() {
            guard let scroll = enclosingScrollView, self.scroll !== scroll else { return }
            detach()
            self.scroll = scroll
            let clip = scroll.contentView
            clip.postsBoundsChangedNotifications = true
            observer = NotificationCenter.default.addObserver(forName: NSView.boundsDidChangeNotification,
                object: clip, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated {
                        if let self, let scroll = self.scroll { self.tracker?.update(scroll) }
                    }
                }
            tracker?.update(scroll)
        }
        func detach() {
            if let observer { NotificationCenter.default.removeObserver(observer) }
            observer = nil
            scroll = nil
        }
    }
    func makeNSView(context: Context) -> Marker {
        let marker = Marker()
        marker.tracker = tracker
        return marker
    }
    func updateNSView(_ view: Marker, context: Context) {
        view.tracker = tracker
        DispatchQueue.main.async { [weak view] in view?.attach() }
    }
    static func dismantleNSView(_ view: Marker, coordinator: ()) { view.detach() }
}

struct CollapsingMediaHeader<Artwork: View>: ViewModifier {
    let playing: Bool
    let title: String
    let artworkID: TitleArtworkID
    let subtitle: String?
    @ViewBuilder var artwork: () -> Artwork
    @StateObject private var tracker = MediaScrollTracker()

    func body(content: Content) -> some View {
        VStack(spacing: 0) {
            if !playing {
                banner.frame(height: 320 - 208 * tracker.collapse)
                    .clipped()
            }
            content.environment(\.mediaScrollTracker, tracker)
        }
    }

    private var banner: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottomLeading) {
                artwork()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
                LinearGradient(colors: [.black.opacity(0.08), .black.opacity(0.76)],
                               startPoint: .topTrailing, endPoint: .bottomLeading)
                VStack(alignment: .leading, spacing: 4) {
                    TitleArtwork(title: title, id: artworkID,
                                 height: 110 - 80 * tracker.collapse,
                                 textSize: 30 - 12 * tracker.collapse)
                        .accessibilityAddTraits(.isHeader)
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle).font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.white.opacity(0.85)).lineLimit(1).textSelection(.enabled)
                    }
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 24).padding(.bottom, 10)
            }
        }
    }
}

extension View {
    func mediaDetailHeader<Artwork: View>(
        title: String, artworkID: TitleArtworkID, subtitle: String?, playing: Bool,
        @ViewBuilder artwork: @escaping () -> Artwork
    ) -> some View {
        modifier(CollapsingMediaHeader(playing: playing, title: title, artworkID: artworkID, subtitle: subtitle, artwork: artwork))
    }
}

struct SupportCoffeeButton: View {
    @EnvironmentObject private var look: Appearance
    @State private var showing = false
    var compact = false
    var body: some View {
        Button { showing.toggle() } label: {
            Image(systemName: "cup.and.saucer").font(.system(size: 15, weight: .medium))
                .foregroundStyle(look.style.foreground)
                .frame(width: compact ? 42 : 34, height: compact ? 42 : 34)
                .background { if !compact { Capsule().fill(.regularMaterial) } }
                .shadow(color: showing ? look.style.accent.opacity(0.6) : .clear, radius: 8)
        }
        .buttonStyle(.plain)
        .contentShape(Circle())
        .help("Buy me a coffee")
        .accessibilityLabel("Buy me a coffee")
        .popover(isPresented: $showing, arrowEdge: .top) {
            SupportPopover()
                .environmentObject(look)
        }
    }
}

private struct SupportPopover: View {
    @EnvironmentObject private var look: Appearance
    @Environment(\.dismiss) private var dismiss
    @State private var checkout = false
    private let url = URL(string: "https://ko-fi.com/sl33pyt0ast")!
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("Sleepy Builds", systemImage: "cup.and.saucer").font(.headline)
                Spacer()
                Link(destination: url) { Image(systemName: "arrow.up.right.square") }.help("Open Ko-fi website")
                Button { dismiss() } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.plain).foregroundStyle(.secondary)
            }
            if checkout {
                Button("Back to support") { checkout = false }.buttonStyle(.plain)
                KoFiCheckout(url: url).frame(height: 460)
            } else {
                Text("Independent developer of Cairo, a personal media library for exploring and watching your collection.")
                    .font(.callout).foregroundStyle(.secondary)
                Text("Support Cairo’s development with a contribution of your choice on Ko-fi.")
                    .font(.callout)
                Button("Buy me a coffee") { checkout = true }
                    .buttonStyle(GlowButtonStyle(prominent: true))
            }
        }
        .padding(18).frame(width: 350)
    }
}

private struct KoFiCheckout: NSViewRepresentable {
    let url: URL
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: Context) -> WKWebView {
        let view = WKWebView()
        view.navigationDelegate = context.coordinator
        view.uiDelegate = context.coordinator
        view.load(URLRequest(url: url))
        return view
    }
    func updateNSView(_ view: WKWebView, context: Context) {}
    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if let url = navigationAction.request.url, url.scheme == "https" {
                NSWorkspace.shared.open(url)
            }
            return nil
        }
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = navigationAction.request.url else { decisionHandler(.cancel); return }
            if navigationAction.navigationType == .linkActivated,
               !(url.scheme == "https" && (url.host == "ko-fi.com" || url.host?.hasSuffix(".ko-fi.com") == true)) {
                if url.scheme == "https" { NSWorkspace.shared.open(url) }
                decisionHandler(.cancel)
            } else { decisionHandler(.allow) }
        }
    }
}

struct FloatingToolbarSurface: ViewModifier {
    @EnvironmentObject private var look: Appearance
    func body(content: Content) -> some View {
        content.background(.regularMaterial, in: Capsule())
            .overlay { Capsule().strokeBorder(look.style.highlight.opacity(0.23), lineWidth: 0.8) }
    }
}
