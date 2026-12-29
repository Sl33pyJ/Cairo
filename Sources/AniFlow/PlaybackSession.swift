import SwiftUI
import AVKit
import Combine

@MainActor final class PlaybackSession: ObservableObject {
    let player = AVPlayer()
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
        reportProgress(player.currentTime().seconds)
        onProgress = nil
        player.pause()
        player.replaceCurrentItem(with: nil)
        key = nil; title = nil; isPlaying = false
    }
}

struct MiniPlaybackBar: View {
    @ObservedObject var session: PlaybackSession
    @EnvironmentObject private var look: Appearance
    let onClose: () -> Void
    var body: some View {
        if let title = session.title {
            HStack(spacing: 10) {
                Image(systemName: "waveform").foregroundStyle(look.style.accent)
                Text(title).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                    .frame(maxWidth: 180, alignment: .leading)
                Button { session.toggle() } label: {
                    Image(systemName: session.isPlaying ? "pause.fill" : "play.fill")
                        .frame(width: 26, height: 26)
                }.buttonStyle(QuietControlStyle()).help(session.isPlaying ? "Pause" : "Play")
                Button { session.close(); onClose() } label: { Image(systemName: "xmark").font(.system(size: 10, weight: .bold)) }
                    .buttonStyle(QuietControlStyle()).help("Stop playback")
            }
            .padding(.horizontal, 12).padding(.vertical, 5)
            .background { Capsule().fill(.thickMaterial) }
            .overlay { Capsule().strokeBorder(look.style.highlight.opacity(0.3), lineWidth: 1).allowsHitTesting(false) }
            .shadow(color: .black.opacity(0.22), radius: 10, y: 4)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Now playing")
        }
    }
}
