import SwiftUI
import AVKit
import Combine

@MainActor final class PlaybackSession: ObservableObject {
    let player = AVPlayer()
    let screen = PlaybackScreen()
    @Published var skipIntervals: [SkipInterval] = []
    @Published private(set) var title: String?
    @Published private(set) var key: String?
    @Published private(set) var isPlaying = false
    private var status: AnyCancellable?
    var onProgress: ((Double, Double) -> Void)?
    private var timeObserver: Any?

    init() {
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 5, preferredTimescale: 600), queue: .main) { [weak self] time in
            MainActor.assumeIsolated { self?.reportProgress(time.seconds) }
        }
        status = player.publisher(for: \.timeControlStatus)
            .receive(on: RunLoop.main)
            .sink { [weak self] value in self?.isPlaying = value == .playing }
    }
    private func reportProgress(_ position: Double) {
        let duration = player.currentItem?.duration.seconds ?? 0
        guard position.isFinite, duration.isFinite, duration > 0 else { return }
        onProgress?(position, duration)
    }
    func load(url: URL, key: String, title: String) {
        guard self.key != key || player.currentItem == nil else { return }
        reportProgress(player.currentTime().seconds)
        onProgress = nil
        skipIntervals = []
        player.pause()
        self.key = key
        self.title = title
        player.replaceCurrentItem(with: AVPlayerItem(url: url))
    }
    // Start only after the seek completes so resumed videos and episode segments
    // do not briefly play from the beginning. Ignore stale seeks after a switch.
    func start(at position: Double = 0, autoplay: Bool = true) {
        guard let item = player.currentItem else { return }
        guard position.isFinite, position > 0 else {
            if autoplay { player.play() }
            return
        }
        player.seek(to: CMTime(seconds: position, preferredTimescale: 600),
                    toleranceBefore: .zero, toleranceAfter: .zero) { [weak self, weak item] finished in
            Task { @MainActor in
                guard let self, let item, self.player.currentItem === item, finished else { return }
                if autoplay { self.player.play() }
            }
        }
    }
    func toggle() {
        if player.timeControlStatus == .playing || player.timeControlStatus == .waitingToPlayAtSpecifiedRate {
            player.pause()
        } else { player.play() }
    }
    func close() {
        screen.close()
        reportProgress(player.currentTime().seconds)
        onProgress = nil
        skipIntervals = []
        player.pause()
        player.replaceCurrentItem(with: nil)
        key = nil; title = nil; isPlaying = false
    }
}

/// Keep the same native player mounted while the browser changes routes.
struct PlayerPanel<Options: View>: View {
    @ObservedObject var session: PlaybackSession
    @EnvironmentObject private var look: Appearance
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.compactPlayback) private var compact
    @Environment(\.togglePlaybackSize) private var toggleSize
    @Environment(\.returnToPlayingTitle) private var returnToTitle
    let title: String
    let close: () -> Void
    @ViewBuilder let options: () -> Options

    var body: some View {
        let layout = compact ? AnyLayout(HStackLayout(spacing: 18)) : AnyLayout(VStackLayout(spacing: 6))
        layout {
            PlaybackSurface(session: session, screen: session.screen, accent: look.style.accent)
                .frame(width: compact ? 320 : nil, height: compact ? 180 : nil)
                .frame(maxWidth: compact ? 320 : .infinity, maxHeight: .infinity)
                .background(.black)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    if let returnToTitle {
                        Button(action: returnToTitle) {
                            Label(title, systemImage: "arrow.uturn.backward").font(.headline).lineLimit(1)
                        }
                        .help("Return to playing title")
                        .accessibilityLabel("Return to playing title: " + title)
                    } else {
                        Text(title).font(.headline).lineLimit(1)
                    }
                    Spacer()
                    Button { session.toggle() } label: {
                        Image(systemName: session.isPlaying ? "pause.fill" : "play.fill")
                    }
                    .accessibilityLabel(session.isPlaying ? "Pause" : "Play")
                    Button { toggleSize() } label: {
                        Image(systemName: compact ? "arrow.up.left.and.arrow.down.right" : "arrow.down.right.and.arrow.up.left")
                    }
                    .help(compact ? "Expand player" : "Compact player")
                    .accessibilityLabel(compact ? "Expand player" : "Compact player")
                    Button(action: close) { Image(systemName: "xmark") }
                        .help("Close player").accessibilityLabel("Close player")
                }
                .buttonStyle(QuietControlStyle())
                options()
            }
            .padding(.horizontal, 12)
        }
        .padding(10)
        .foregroundStyle(.white)
        .background(.black.opacity(0.82), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(look.style.accent.opacity(0.35), lineWidth: 0.8)
                .allowsHitTesting(false)
        }
        .shadow(color: .black.opacity(0.22), radius: 12, y: 5)
        .animation(reduced ? nil : look.pageAnimation, value: compact)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Now playing")
    }
}

private struct CompactPlaybackKey: EnvironmentKey {
    static let defaultValue = false
}

private struct TogglePlaybackSizeKey: EnvironmentKey {
    static let defaultValue: () -> Void = {}
}

extension EnvironmentValues {
    var compactPlayback: Bool {
        get { self[CompactPlaybackKey.self] }
        set { self[CompactPlaybackKey.self] = newValue }
    }
    var togglePlaybackSize: () -> Void {
        get { self[TogglePlaybackSizeKey.self] }
        set { self[TogglePlaybackSizeKey.self] = newValue }
    }
}


private struct ReturnToTitleKey: EnvironmentKey {
    static let defaultValue: (() -> Void)? = nil
}

extension EnvironmentValues {
    var returnToPlayingTitle: (() -> Void)? {
        get { self[ReturnToTitleKey.self] }
        set { self[ReturnToTitleKey.self] = newValue }
    }
}

struct PlayerDivider: View {
    let height: CGFloat
    let maximum: CGFloat
    let compact: Bool
    let resize: (CGFloat) -> Void
    @State private var start: CGFloat?
    @State private var hovered = false
    @EnvironmentObject private var look: Appearance

    var body: some View {
        Capsule()
            .fill(hovered || start != nil ? look.style.accent : look.style.foreground.opacity(0.35))
            .frame(width: 48, height: 4)
            .frame(maxWidth: .infinity, minHeight: 18)
            .contentShape(Rectangle())
            .onHover { hovered = $0 }
            .gesture(DragGesture(minimumDistance: 3, coordinateSpace: .global)
                .onChanged { drag in
                    if start == nil { start = compact ? 200 : height }
                    let next = (start ?? height) + drag.translation.height
                    resize(min(maximum, max(250, next)))
                }
                .onEnded { _ in start = nil })
            .onTapGesture(count: 2) { resize(min(maximum, 420)) }
            .help("Drag to resize. Double-click to reset.")
            .accessibilityLabel("Player height")
            .accessibilityValue("\(Int(compact ? 200 : height)) points")
            .accessibilityAdjustableAction { direction in
                let current = compact ? 200 : height
                resize(min(maximum, max(250, current + (direction == .increment ? 30 : -30))))
            }
    }
}
