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
        } else {
            play(episode)
        }
    }
    func playInApp(_ episode: Episode, series: Series) {
        guard let url = videoURL(episode) else { error = "This episode is not available locally."; return }
        guard ["mp4", "m4v", "mov"].contains(url.pathExtension.lowercased()) else {
            error = "This format is best played in IINA. Use Play in IINA for MKV and other formats."; return
        }
        playerItem = PlayerItem(seriesID: series.id, episode: episode, url: url)
    }
}

struct NativePlayer: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var look: Appearance
    @Environment(\.dismiss) private var dismiss
    let item: PlayerItem
    @State private var player = AVPlayer()
    @State private var observer: Any?
    @State private var ended = false
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label("Cairo Player", systemImage: "play.rectangle.fill").font(.headline).foregroundStyle(look.style.accent)
                Spacer()
                Text("Episode \(item.episode.number)").foregroundStyle(.secondary)
                Button("Close") { dismiss() }.buttonStyle(GlowButtonStyle(compact: true))
            }.padding(16)
            VideoPlayer(player: player).background(.black)
            HStack {
                Text("Playback position saves automatically.").font(.caption).foregroundStyle(.secondary)
                Spacer()
                if ended { Text("Finished · mark watched in your library").font(.caption).foregroundStyle(look.style.accent) }
            }.padding(14)
        }.frame(minWidth: 800, minHeight: 490).background(look.style.base)
        .onAppear {
            let video = AVPlayerItem(url: item.url)
            player.replaceCurrentItem(with: video)
            if let progress = item.episode.playback, progress.fraction < 0.95 {
                player.seek(to: CMTime(seconds: progress.position, preferredTimescale: 600))
            }
            observer = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 5, preferredTimescale: 600), queue: .main) { time in
                let duration = player.currentItem?.duration.seconds ?? 0
                let position = time.seconds
                guard duration.isFinite, duration > 0, position.isFinite else { return }
                ended = position / duration >= 0.98
                Task { @MainActor in store.savePlayback(seriesID: item.seriesID, number: item.episode.number, position: position, duration: duration) }
            }
            player.play()
        }
        .onDisappear {
            let position = player.currentTime().seconds
            let duration = player.currentItem?.duration.seconds ?? 0
            store.savePlayback(seriesID: item.seriesID, number: item.episode.number, position: position, duration: duration)
            if let observer { player.removeTimeObserver(observer); self.observer = nil }
            player.pause()
        }
    }
}
