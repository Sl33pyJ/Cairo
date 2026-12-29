import SwiftUI
import AppKit

@MainActor final class ScrollMemory {
    var offset: CGPoint = .zero
}

/// Keeps the visible position when a route is removed and later displayed again.
struct ScrollPositionReader: NSViewRepresentable {
    let memory: ScrollMemory?

    final class Marker: NSView {
        var memory: ScrollMemory?
        private var observer: NSObjectProtocol?
        private weak var observedScroll: NSScrollView?
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard window != nil else { return }
            DispatchQueue.main.async { [weak self] in self?.attach() }
        }
        private func attach() {
            guard let memory, let scroll = enclosingScrollView, observedScroll !== scroll else { return }
            detach()
            observedScroll = scroll
            let clip = scroll.contentView
            let saved = memory.offset
            clip.scroll(to: saved)
            scroll.reflectScrolledClipView(clip)
            clip.postsBoundsChangedNotifications = true
            observer = NotificationCenter.default.addObserver(
                forName: NSView.boundsDidChangeNotification, object: clip, queue: .main
            ) { [weak memory, weak clip] _ in
                MainActor.assumeIsolated {
                    if let clip { memory?.offset = clip.bounds.origin }
                }
            }
        }
        func detach() {
            if let observer { NotificationCenter.default.removeObserver(observer) }
            observer = nil
            observedScroll = nil
        }
    }

    func makeNSView(context: Context) -> Marker {
        let view = Marker()
        view.memory = memory
        return view
    }
    func updateNSView(_ nsView: Marker, context: Context) { nsView.memory = memory }
    static func dismantleNSView(_ nsView: Marker, coordinator: ()) { nsView.detach() }
}
