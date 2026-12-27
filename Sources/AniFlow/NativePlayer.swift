import SwiftUI
import AVKit
import AppKit

struct PlayerItem: Identifiable {
    let seriesID: UUID
    let episode: Episode
    let url: URL
    var id: String { "\(seriesID)-\(episode.number)" }
}

extension Store {
    func savePlayback(seriesID: UUID, number: Int, position: Double, duration: Double) {
        guard position.isFinite, duration.isFinite, duration > 0,
              let i = library.series.firstIndex(where: { $0.id == seriesID }),
              let e = library.series[i].downloads.firstIndex(where: { $0.number == number }) else { return }
        library.series[i].downloads[e].playback = PlaybackProgress(position: min(max(0, position), duration), duration: duration, updated: Date())
        save()
    }
    func playPreferred(_ episode: Episode, series: Series) {
        guard let url = videoURL(episode) else { error = "This episode is not available locally."; return }
        if ["mp4", "m4v", "mov"].contains(url.pathExtension.lowercased()) {
            playInApp(episode, series: series)
        } else { play(episode) }
    }
    func playInApp(_ episode: Episode, series: Series) {
        guard let url = videoURL(episode) else { error = "This episode is not available locally."; return }
        guard ["mp4", "m4v", "mov"].contains(url.pathExtension.lowercased()) else {
            error = "Use Play in IINA for MKV and other formats."; return
        }
        playerItem = PlayerItem(seriesID: series.id, episode: episode, url: url)
    }
}

struct SkipInterval: Decodable {
    struct Interval: Decodable { let startTime: Double; let endTime: Double }
    let interval: Interval
    let skipType: String
    func contains(_ time: Double) -> Bool { time >= interval.startTime && time < interval.endTime }
}

private struct InlineVideo: NSViewRepresentable {
    let player: AVPlayer
    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.controlsStyle = .floating
        view.showsFullScreenToggleButton = true
        view.player = player
        return view
    }
    func updateNSView(_ view: AVPlayerView, context: Context) { view.player = player }
}

struct NativePlayer: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var look: Appearance
    @EnvironmentObject var mode: WindowMode
    @AppStorage("player.autoplay") private var autoplay = true
    @AppStorage("player.autoSkip") private var autoSkip = false
    @AppStorage("player.autoNext") private var autoNext = false
    @AppStorage("player.lightsOff") private var lightsOff = false
    @State private var player = AVPlayer()
    @State private var observer: Any?
    @State private var intervals: [SkipInterval] = []
    @State private var activeSkip: SkipInterval?
    @State private var lastSave = -10.0
    @State private var endObserver: NSObjectProtocol?
    let item: PlayerItem
    private var series: Series? { store.library.series.first { $0.id == item.seriesID } }
    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Label("Episode \(item.episode.number)", systemImage: "play.rectangle.fill").font(.headline)
                Spacer()
                if !mode.playerDetached {
                    Button("Pop out player", systemImage: "macwindow.on.rectangle") { mode.detachPlayer() }
                        .buttonStyle(GlowButtonStyle(compact: true))
                }
                Button("Close player", systemImage: "xmark.circle") {
                    if mode.playerDetached { mode.closeDetached() } else { store.playerItem = nil }
                }
                    .buttonStyle(GlowButtonStyle(compact: true))
            }
            InlineVideo(player: player)
                .aspectRatio(16/9, contentMode: .fit)
                .frame(maxHeight: 520)
                .background(.black)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            HStack {
                Toggle("Autoplay", isOn: $autoplay)
                Toggle("Auto skip", isOn: $autoSkip)
                Toggle("Auto next", isOn: $autoNext)
                Toggle("Lights off", isOn: $lightsOff)
                Spacer()
                if let activeSkip {
                    Button(activeSkip.skipType == "op" ? "Skip opening" : "Skip ending") { skip(activeSkip) }
                        .buttonStyle(GlowButtonStyle(prominent: true))
                }
            }.font(.caption).toggleStyle(MagneticSwitchStyle()).controlSize(.small)
            Text("Space play/pause · ←/→ seek 10s · M mute · Full screen in video controls")
                .font(.caption2).foregroundStyle(.secondary)
        }.padding(14).librarySurface(radius: 14)
        .onAppear { start() }
        .onDisappear { stop() }
        .background {
            Group {
                Button("Play or pause") { if player.rate == 0 { player.play() } else { player.pause() } }.keyboardShortcut(.space, modifiers: [])
                Button("Seek backward") { seek(by: -10) }.keyboardShortcut(.leftArrow, modifiers: [])
                Button("Seek forward") { seek(by: 10) }.keyboardShortcut(.rightArrow, modifiers: [])
                Button("Mute") { player.isMuted.toggle() }.keyboardShortcut("m", modifiers: [])
            }.hidden()
        }
        .task(id: item.id) { await loadSkips() }
    }
    private func start() {
        let video = AVPlayerItem(url: item.url)
        player.replaceCurrentItem(with: video)
        if let progress = item.episode.playback, progress.fraction < 0.95 {
            player.seek(to: CMTime(seconds: progress.position, preferredTimescale: 600))
        }
        observer = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.5, preferredTimescale: 600), queue: .main) { time in
            let position = time.seconds
            let duration = player.currentItem?.duration.seconds ?? 0
            guard position.isFinite, duration.isFinite, duration > 0 else { return }
            activeSkip = intervals.first { $0.contains(position) }
            if autoSkip, let activeSkip { skip(activeSkip) }
            if abs(position - lastSave) >= 5 {
                lastSave = position
                Task { @MainActor in
                    store.savePlayback(seriesID: item.seriesID, number: item.episode.number, position: position, duration: duration)
                }
            }
        }
        endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: video, queue: .main) { _ in
            Task { @MainActor in
                guard let series else { return }
                if let episode = series.downloads.first(where: { $0.number == item.episode.number + 1 }), store.videoURL(episode) != nil, autoNext {
                    store.playPreferred(episode, series: series)
                }
            }
        }
        if autoplay { player.play() }
    }
    private func stop() {
        let position = player.currentTime().seconds
        let duration = player.currentItem?.duration.seconds ?? 0
        store.savePlayback(seriesID: item.seriesID, number: item.episode.number, position: position, duration: duration)
        if let observer { player.removeTimeObserver(observer); self.observer = nil }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver); self.endObserver = nil }
        player.pause()
    }
    private func seek(by seconds: Double) {
        let now = player.currentTime().seconds
        guard now.isFinite else { return }
        player.seek(to: CMTime(seconds: max(0, now + seconds), preferredTimescale: 600))
    }
    private func skip(_ interval: SkipInterval) {
        player.seek(to: CMTime(seconds: interval.interval.endTime, preferredTimescale: 600))
        activeSkip = nil
    }
    private func loadSkips() async {
        guard let mal = series?.malID, Int(mal) != nil else { return }
        var duration = 0.0
        for _ in 0..<40 {
            guard !Task.isCancelled else { return }
            duration = player.currentItem?.duration.seconds ?? 0
            if duration.isFinite && duration > 0 { break }
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        guard duration.isFinite, duration > 0,
              var url = URLComponents(string: "https://api.aniskip.com/v2/skip-times/\(mal)/\(item.episode.number)") else { return }
        url.queryItems = [URLQueryItem(name: "types", value: "op"), URLQueryItem(name: "types", value: "ed"),
                          URLQueryItem(name: "episodeLength", value: String(Int(duration)))]
        guard let endpoint = url.url else { return }
        struct Response: Decodable { let results: [SkipInterval]? }
        do {
            let (data, response) = try await URLSession.shared.data(from: endpoint)
            guard !Task.isCancelled, let http = response as? HTTPURLResponse, http.statusCode == 200 else { return }
            intervals = try JSONDecoder().decode(Response.self, from: data).results?.filter {
                $0.interval.startTime >= 0 && $0.interval.endTime > $0.interval.startTime && $0.interval.endTime <= duration
            } ?? []
        } catch { }
    }
}
