import SwiftUI
import AVKit
import Combine

/// One visibility clock for transport, toast menu and timed skip actions.
struct PlaybackVisibility {
    var lastInteraction = Date()
    var menuOpen = false
    var pinned = false
    func visible(at date: Date) -> Bool {
        menuOpen || pinned || date.timeIntervalSince(lastInteraction) < 3
    }
}

@MainActor final class PlaybackScreen: NSObject, ObservableObject, NSWindowDelegate {
    @Published var presented = false
    private var window: NSWindow?
    func open(session: PlaybackSession, accent: Color) {
        guard window == nil else { return }
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1100, height: 700),
                              styleMask: [.titled, .closable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        window.title = session.title ?? "Cairo player"
        window.isReleasedWhenClosed = false
        window.backgroundColor = .black
        window.collectionBehavior = [.fullScreenPrimary]
        window.delegate = self
        self.window = window
        presented = true
        window.contentView = NSHostingView(rootView: PlaybackSurface(session: session, screen: self, fullscreen: true, accent: accent))
        window.center()
        window.makeKeyAndOrderFront(nil)
        window.toggleFullScreen(nil)
    }
    func close() { window?.close() }
    func windowDidExitFullScreen(_ notification: Notification) { close() }
    func windowWillClose(_ notification: Notification) {
        window?.contentView = nil
        window = nil
        presented = false
    }
}

private struct PlaybackCanvas: NSViewRepresentable {
    let player: AVPlayer
    let hdr: String
    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.controlsStyle = .none
        view.showsFullScreenToggleButton = false
        view.videoGravity = .resizeAspect
        view.player = player
        return view
    }
    func updateNSView(_ view: AVPlayerView, context: Context) {
        if view.player !== player { view.player = player }
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            view.preferredDisplayDynamicRange = hdr == "SDR" ? .standard : hdr == "HDR" ? .high : .automatic
        }
        #endif
    }
    static func dismantleNSView(_ view: AVPlayerView, coordinator: ()) { view.player = nil }
}

struct PlaybackSurface: View {
    @ObservedObject var session: PlaybackSession
    @ObservedObject var screen: PlaybackScreen
    var fullscreen = false
    var accent: Color = .white
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @AppStorage("player.menuLayout") private var layout = "Stack"
    @AppStorage("player.hdr") private var hdr = "Automatic"
    @AppStorage("player.subtitleSize") private var subtitleSize = 1.0
    @AppStorage("player.subtitleBackground") private var subtitleBackground = true
    @AppStorage("player.volume") private var volume = 1.0
    @AppStorage("player.speed") private var speed = 1.0
    @State private var visibility = PlaybackVisibility()
    @State private var shown = true
    @State private var category = ""
    @State private var toastHovered = false
    @State private var hoveredCategory: String?
    @State private var position = 0.0
    @State private var duration = 0.0
    @State private var seeking = false
    @State private var audio: AVMediaSelectionGroup?
    @State private var subtitles: AVMediaSelectionGroup?
    @State private var audioIndex = -1
    @State private var subtitleIndex = -1
    @State private var keyMonitor: Any?
    @State private var revealedMenuItems = 0
    private let tick = Timer.publish(every: 0.25, on: .main, in: .common).autoconnect()
    private let categories = ["Video", "Audio", "Subtitles", "Menu"]
    private let symbols = ["slider.horizontal.3", "waveform", "captions.bubble", "circle.grid.2x2"]

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .bottomLeading) {
                Color.black.clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                if fullscreen || !screen.presented {
                    PlaybackCanvas(player: session.player, hdr: hdr)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                Color.black.opacity(0.001)
                    .contentShape(Rectangle())
                    .onContinuousHover { phase in if case .active = phase { interact() } }
                if screen.presented && !fullscreen {
                    Button("Return from full screen") { screen.close() }
                } else {
                    VStack(alignment: .leading, spacing: 10) {
                        Spacer(minLength: 0)
                        if visibility.menuOpen && fullscreen {
                            menu(maxHeight: geometry.size.height - 110, width: geometry.size.width)
                        }
                        HStack(alignment: .bottom, spacing: 12) {
                            Button {
                                visibility.menuOpen.toggle()
                                category = ""
                                revealedMenuItems = visibility.menuOpen ? categories.count : 0
                                interact()
                            } label: {
                                KairoMark(color: accent)
                                    .frame(width: 26, height: 26).frame(width: 50, height: 50)
                                    .contentShape(Circle())
                            }
                            .buttonStyle(.plain)
                            .contentShape(Circle())
                            .background(.ultraThinMaterial, in: Circle())
                            .overlay(Circle().strokeBorder(accent.opacity(toastHovered || visibility.menuOpen ? 1 : 0.5),
                                                           lineWidth: toastHovered || visibility.menuOpen ? 1.5 : 0.75))
                            .shadow(color: accent.opacity(toastHovered || visibility.menuOpen ? 0.65 : 0),
                                    radius: toastHovered || visibility.menuOpen ? 12 : 0)
                            .onHover { toastHovered = $0; if $0 { interact() } }
                            .accessibilityLabel("Playback settings").help("Video, audio and subtitle settings")
                            .accessibilityIdentifier("qa.player.settings")
                            transport(width: geometry.size.width)
                            if let interval = activeSkip {
                                Button(interval.skipType == "op" ? "Skip intro" : "Skip outro") {
                                    seek(interval.interval.endTime)
                                }
                                .padding(12).background(.ultraThinMaterial, in: Capsule())
                            }
                        }
                    }
                    .padding(fullscreen ? 28 : 12)
                    .opacity(shown ? 1 : 0)
                    .allowsHitTesting(shown)
                    .accessibilityHidden(!shown)
                    .animation(reduced ? nil : .easeOut(duration: 0.2), value: shown)
                    .animation(reduced ? nil : .spring(response: 0.28, dampingFraction: 0.85), value: visibility.menuOpen)
                }
            }
            .overlay(alignment: .bottomLeading) {
                if visibility.menuOpen && !fullscreen {
                    menu(maxHeight: min(250, geometry.size.height - 100), width: min(460, geometry.size.width - 24))
                        .padding(.leading, 14).padding(.bottom, 92)
                        .zIndex(30)
                }
            }
            .foregroundStyle(.white).tint(accent).buttonStyle(.plain)
            .simultaneousGesture(TapGesture().onEnded { interact() })
        }
        .preferredColorScheme(.dark)
        .onReceive(tick) { date in
            if !seeking { position = finite(session.player.currentTime().seconds) }
            duration = finite(session.player.currentItem?.duration.seconds ?? 0)
            visibility.pinned = voiceOver || seeking
            shown = visibility.visible(at: date)
        }
        .task(id: session.key) { await loadTracks(); styleSubtitles(); interact() }
        .onChange(of: session.trackPreferenceRevision) { _, _ in
            Task { await loadTracks() }
        }
        .onChange(of: subtitleSize) { _, _ in styleSubtitles() }
        .onChange(of: subtitleBackground) { _, _ in styleSubtitles() }
        .onChange(of: volume) { _, value in session.player.volume = Float(value) }
        .onChange(of: speed) { _, value in
            session.player.defaultRate = Float(value)
            if session.isPlaying { session.player.rate = Float(value) }
        }
        .onAppear { installKeys(); if visibility.menuOpen { revealedMenuItems = categories.count } }
        .onDisappear { if let keyMonitor { NSEvent.removeMonitor(keyMonitor); self.keyMonitor = nil } }
    }
    private var activeSkip: SkipInterval? { session.skipIntervals.first { $0.contains(position) } }
    private func transport(width: CGFloat) -> some View {
        VStack(spacing: 7) {
            HStack(spacing: 16) {
                if width >= 450 { control("gobackward.10", "Back ten seconds") { seek(position - 10) } }
                control(session.isPlaying ? "pause.fill" : "play.fill", session.isPlaying ? "Pause" : "Play") { session.toggle() }
                if width >= 450 { control("goforward.10", "Forward ten seconds") { seek(position + 10) } }
                if width >= 600 { Text(session.title ?? "Cairo").font(.caption).lineLimit(1) }
                Spacer(minLength: 0)
                control(session.player.isMuted ? "speaker.slash" : "speaker.wave.2", "Toggle mute") { session.player.isMuted.toggle() }
                control(fullscreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right", fullscreen ? "Exit full screen" : "Full screen") {
                    if fullscreen { screen.close() } else { screen.open(session: session, accent: accent) }
                }
            }
            HStack {
                Text(clock(position)).monospacedDigit()
                Slider(value: $position, in: 0...max(1, duration), onEditingChanged: { editing in
                    seeking = editing; visibility.menuOpen = false
                    if !editing { seek(position) }; interact()
                }).accessibilityLabel("Playback position").disabled(duration <= 0)
                Text(clock(duration)).monospacedDigit()
            }.font(.caption2)
        }
        .frame(maxWidth: min(700, max(260, width - 94)))
        .padding(10).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(.white.opacity(0.15), lineWidth: 0.75))
    }
    private func control(_ icon: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button { action(); interact() } label: { Image(systemName: icon).frame(minWidth: 26, minHeight: 26) }
            .accessibilityLabel(label).help(label)
    }
    private func menu(maxHeight: CGFloat, width: CGFloat) -> some View {
        let outer = layout == "Row" ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(alignment: .bottom, spacing: 10))
        return outer {
            let arrangement = layout == "Row" ? AnyLayout(HStackLayout(spacing: 8)) : AnyLayout(VStackLayout(spacing: 8))
            arrangement {
                ForEach(Array(categories.enumerated()), id: \.offset) { index, name in
                    Button { category = name; interact() } label: {
                        Image(systemName: symbols[index]).frame(width: 42, height: 42).contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .contentShape(Circle())
                    .background(.regularMaterial, in: Circle())
                    .overlay(Circle().strokeBorder(category == name ? accent : accent.opacity(0.35), lineWidth: 1))
                    .shadow(color: category == name ? accent.opacity(0.55) : .clear, radius: 10)
                    .offset(x: layout == "Fan" ? CGFloat(index * (3 - index)) * 8 : 0,
                            y: index < revealedMenuItems ? 0 : 18)
                    .opacity(index < revealedMenuItems ? 1 : 0)
                    .allowsHitTesting(index < revealedMenuItems)
                    .onHover { hoveredCategory = $0 ? name : nil }
                    .accessibilityLabel(name).help(name)
                    .accessibilityIdentifier("qa.player.category.\(name)")
                }
            }
            .padding(.trailing, layout == "Fan" ? 16 : 0)
            .overlay(alignment: .topLeading) {
                if let hoveredCategory, let index = categories.firstIndex(of: hoveredCategory), category.isEmpty {
                    Text(hoveredCategory)
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10).frame(height: 36)
                        .background(.ultraThinMaterial, in: Capsule())
                        .overlay(Capsule().strokeBorder(accent.opacity(0.5), lineWidth: 0.8))
                        .offset(x: layout == "Row" ? CGFloat(index) * 50 : 50,
                                y: layout == "Row" ? 0 : CGFloat(index) * 50)
                        .allowsHitTesting(false)
                }
            }
            if !category.isEmpty {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack { Text(category).font(.headline); Spacer(); control("xmark", "Close playback settings") { visibility.menuOpen = false } }
                    settings
                }.padding(16)
            }
            .frame(width: min(280, max(180, width - 110)), height: min(max(80, maxHeight - (layout == "Row" ? 50 : 0)), 280))
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(accent.opacity(0.3), lineWidth: 0.75))
            .transition(.move(edge: .leading).combined(with: .opacity))
            }
        }
        .transition(.asymmetric(insertion: .move(edge: .leading).combined(with: .opacity), removal: .opacity))
    }
    @ViewBuilder private var settings: some View {
        switch category {
        case "Audio":
            if let audio, !audio.options.isEmpty {
                Picker("Audio track", selection: Binding(get: { audioIndex }, set: { index in
                    audioIndex = index
                    if audio.options.indices.contains(index) { session.selectAudio(audio.options[index], in: audio) }
                })) {
                    ForEach(Array(audio.options.enumerated()), id: \.offset) { i, option in Text(option.displayName).tag(i) }
                }
            } else { Text("This file has no selectable audio tracks.").font(.caption) }
            Slider(value: $volume, in: 0...1) { Text("Volume") }
        case "Subtitles":
            if let subtitles, !subtitles.options.isEmpty {
                Picker("Subtitle track", selection: Binding(get: { subtitleIndex }, set: { index in
                    subtitleIndex = index
                    session.selectSubtitle(subtitles.options.indices.contains(index) ? subtitles.options[index] : nil, in: subtitles)
                })) {
                    Text("Off").tag(-1)
                    ForEach(Array(subtitles.options.enumerated()), id: \.offset) { i, option in Text(option.displayName).tag(i) }
                }
                Text("Text size").font(.caption)
                Slider(value: $subtitleSize, in: 0.7...1.8)
                Toggle("Dark subtitle background", isOn: $subtitleBackground)
                Text("Appearance applies to text subtitles. Burned-in captions cannot be changed.").font(.caption)
            } else { Text("No selectable subtitle track. Burned-in subtitles are part of the picture.").font(.caption) }
        case "Menu":
            Picker("Layout", selection: $layout) { Text("1 · Stack").tag("Stack"); Text("2 · Row").tag("Row"); Text("3 · Fan").tag("Fan") }
            Text("The toast, controls and skip action hide together after three seconds. Move the pointer to bring them back. An open menu stays visible.").font(.caption)
        default:
            #if compiler(>=6.2)
            if #available(macOS 26.0, *) {
                Picker("Dynamic range", selection: $hdr) { Text("Automatic").tag("Automatic"); Text("HDR").tag("HDR"); Text("SDR").tag("SDR") }
            } else { Text("HDR is managed automatically by macOS. Manual HDR selection requires macOS 26 or newer.").font(.caption) }
            #else
            Text("HDR is managed automatically by macOS in this build.").font(.caption)
            #endif
            Text("HDR needs an HDR source and a compatible display. It does not convert an SDR video to HDR.").font(.caption)
            Picker("Speed", selection: $speed) {
                ForEach([0.75, 1, 1.25, 1.5, 2], id: \.self) { Text(String(format: "%g×", $0)).tag($0) }
            }
        }
    }
    private func interact() {
        let now = Date()
        guard !shown || now.timeIntervalSince(visibility.lastInteraction) >= 0.1 else { return }
        visibility.lastInteraction = now
        shown = true
    }
    private func seek(_ value: Double) {
        guard duration > 0 else { return }
        session.player.seek(to: CMTime(seconds: min(duration, max(0, value)), preferredTimescale: 600))
        interact()
    }
    private func finite(_ value: Double) -> Double { value.isFinite ? max(0, value) : 0 }
    private func clock(_ value: Double) -> String { let n = Int(finite(value)); return String(format: "%d:%02d", n / 60, n % 60) }
    private func loadTracks() async {
        audio = nil; subtitles = nil; audioIndex = -1; subtitleIndex = -1
        guard let item = session.player.currentItem else { return }
        let a = try? await item.asset.loadMediaSelectionGroup(for: .audible)
        let s = try? await item.asset.loadMediaSelectionGroup(for: .legible)
        guard !Task.isCancelled, session.player.currentItem === item else { return }
        audio = a; subtitles = s
        if let a, let selected = item.currentMediaSelection.selectedMediaOption(in: a) { audioIndex = a.options.firstIndex(of: selected) ?? -1 }
        if let s, let selected = item.currentMediaSelection.selectedMediaOption(in: s) { subtitleIndex = s.options.firstIndex(of: selected) ?? -1 }
    }
    private func styleSubtitles() {
        let attributes: [String: Any] = [
            kCMTextMarkupAttribute_RelativeFontSize as String: subtitleSize * 100,
            kCMTextMarkupAttribute_BackgroundColorARGB as String: [subtitleBackground ? 0.75 : 0.0, 0.0, 0.0, 0.0]
        ]
        if let rule = AVTextStyleRule(textMarkupAttributes: attributes) { session.player.currentItem?.textStyleRules = [rule] }
    }
    private func installKeys() {
        guard fullscreen, keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard screen.presented, !visibility.menuOpen, event.window?.isKeyWindow == true else { return event }
            switch event.keyCode {
            case 53: screen.close()
            case 49: session.toggle()
            case 123: seek(position - 10)
            case 124: seek(position + 10)
            default: return event
            }
            interact(); return nil
        }
    }
}
