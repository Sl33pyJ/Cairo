import AVFoundation
import SwiftUI

/// Shared inline controls for anime, films and TV. Preferences are stored once
/// and applied by PlaybackSession before each new item begins playing.
struct PlayerTrackSettings: View {
    @ObservedObject var session: PlaybackSession
    @EnvironmentObject private var look: Appearance
    @AppStorage("player.subtitlesEnabled") private var subtitlesEnabled = true
    @AppStorage("player.subtitleSize") private var subtitleSize = 1.0
    @AppStorage("player.subtitleBackground") private var subtitleBackground = true
    @AppStorage("player.hdr") private var hdr = "Automatic"
    @AppStorage("player.speed") private var speed = 1.0
    @AppStorage("player.volume") private var volume = 1.0
    @State private var subtitles: AVMediaSelectionGroup?
    @State private var audio: AVMediaSelectionGroup?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 14) {
                if let subtitles, !subtitles.options.isEmpty {
                    HStack(spacing: 6) {
                        Text("Captions")
                        Toggle("Captions", isOn: $subtitlesEnabled)
                            .labelsHidden()
                            .toggleStyle(MagneticSwitchStyle(compact: true))
                            .accessibilityLabel("Captions")
                    }
                    .onChange(of: subtitlesEnabled) { _, _ in
                        Task { await session.applyTrackPreferencesToCurrentItem() }
                    }
                    Menu {
                        Button("Automatic") {
                            UserDefaults.standard.set("Automatic", forKey: "player.subtitleLanguage")
                            subtitlesEnabled = true
                            Task { await session.applyTrackPreferencesToCurrentItem() }
                        }
                        ForEach(Array(subtitles.options.enumerated()), id: \.offset) { _, option in
                            Button(option.displayName) {
                                subtitlesEnabled = true
                                session.selectSubtitle(option, in: subtitles)
                            }
                        }
                    } label: { Label("Language", systemImage: "captions.bubble") }
                } else {
                    Label("No captions", systemImage: "captions.bubble")
                        .foregroundStyle(.secondary)
                }
                if let audio, audio.options.count > 1 {
                    Menu {
                        ForEach(Array(audio.options.enumerated()), id: \.offset) { _, option in
                            Button(option.displayName) { session.selectAudio(option, in: audio) }
                        }
                    } label: { Label("Audio track", systemImage: "waveform") }
                }
                HStack(spacing: 6) {
                    Image(systemName: "speaker.wave.2")
                    Slider(value: $volume, in: 0...1)
                        .frame(width: 92)
                        .accessibilityLabel("Volume")
                        .onChange(of: volume) { _, value in session.player.volume = Float(value) }
                }
                Menu {
                    Picker("Speed", selection: $speed) {
                        ForEach([0.75, 1, 1.25, 1.5, 2], id: \.self) { value in
                            Text(String(format: "%g×", value)).tag(value)
                        }
                    }
                    Divider()
                    Picker("Dynamic range", selection: $hdr) {
                        Text("Automatic").tag("Automatic")
                        Text("HDR").tag("HDR")
                        Text("SDR").tag("SDR")
                    }
                    Toggle("Dark caption background", isOn: $subtitleBackground)
                } label: { Label("Video", systemImage: "slider.horizontal.3") }
                if subtitles != nil {
                    HStack(spacing: 6) {
                        Text("Caption size")
                        Slider(value: $subtitleSize, in: 0.7...1.8)
                            .frame(width: 92)
                            .accessibilityLabel("Caption size")
                    }
                }
            }
            .font(.caption)
            .foregroundStyle(look.style.foreground)
            .padding(.horizontal, 4)
            .padding(.vertical, 3)
        }
        .buttonStyle(.plain)
        .onChange(of: speed) { _, value in
            session.player.defaultRate = Float(value)
            if session.isPlaying { session.player.rate = Float(value) }
        }
        .task(id: session.key) {
            audio = nil
            subtitles = nil
            guard let item = session.player.currentItem else { return }
            let legible = try? await item.asset.loadMediaSelectionGroup(for: .legible)
            let audible = try? await item.asset.loadMediaSelectionGroup(for: .audible)
            guard !Task.isCancelled, session.player.currentItem === item else { return }
            subtitles = legible
            audio = audible
        }
    }
}
