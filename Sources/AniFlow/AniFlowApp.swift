import SwiftUI
import AppKit

@main struct AniFlowApp: App {
    @StateObject private var store = Store()
    @StateObject private var look = Appearance(defaults: Store.isDesignDemo ? UserDefaults(suiteName: "CairoDesignDemo")! : .standard)
    @StateObject private var mode = WindowMode()
    var body: some Scene {
        WindowGroup("Cairo", id: "main") {
            MainWindowRoot().onAppear { AppUpdates.shared.start() }.environmentObject(store).environmentObject(look).environmentObject(mode)
                .preferredColorScheme(look.style.scheme).tint(look.style.accent)
                .onOpenURL { url in Task { await store.callback(url) } }
                .frame(minWidth: 920, minHeight: 650)
        }.windowStyle(.hiddenTitleBar).defaultSize(width: Store.isDesignDemo ? 1100 : 1440, height: Store.isDesignDemo ? 740 : 900)
        .commands {
            CommandGroup(replacing: .newItem) { Button("Follow anime…") { store.adding = true }.keyboardShortcut("n") }
            CommandGroup(replacing: .appSettings) { Button("Settings…") { mode.show(); store.settings = true }.keyboardShortcut(",") }
            CommandMenu("Cairo") {
                Button("Show Cairo") { mode.show() }.keyboardShortcut("0")
                Toggle("Experimental menu bar mode", isOn: Binding(get: { mode.experimental }, set: {
                    mode.setExperimental($0, store: store, look: look)
                }))
            }
        }
    }
}

enum KairoSection: String, CaseIterable {
    case discover = "Discover", library = "Library", schedule = "Schedule", downloads = "Downloads", detail = "Series"
    var icon: String {
        switch self {
        case .discover: "sparkle.magnifyingglass"
        case .library: "square.grid.2x2"
        case .schedule: "calendar"
        case .downloads: "arrow.down.circle"
        case .detail: "play.rectangle"
        }
    }
}

struct MainView: View {
    var menuBarContent = false
    @StateObject private var discovery = DiscoveryStore()
    @State private var section: KairoSection = .discover
    @Namespace private var sidebarPill
    @AppStorage("window.sidebarExpanded") private var sidebarVisible = true
    @AppStorage("window.recentLibrary") private var recentLibrary = true
    @State private var setupOpen = false
    @State private var cleanupOpen = false
    @EnvironmentObject var store: Store
    @EnvironmentObject var look: Appearance
    @EnvironmentObject var mode: WindowMode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        HStack(spacing: 0) {
            Group {
                if sidebarVisible { sidebar.frame(width: 218) }
                else { compactSidebar.frame(width: 62) }
            }
            .transition(.opacity)
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Button { withAnimation(look.sidebarAnimationIfAllowed(reduced: reduceMotion)) { sidebarVisible.toggle() } } label: { Image(systemName: "sidebar.left") }
                        .buttonStyle(GlowButtonStyle(compact: true)).help("Show or hide sidebar")
                    menuBarSwitch
                    Text(section == .detail ? "Library / Series" : section.rawValue)
                        .font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
                    Spacer()
                    if !menuBarContent {
                        Button { NSApp.keyWindow?.toggleFullScreen(nil) } label: { Image(systemName: "arrow.up.left.and.arrow.down.right") }
                            .buttonStyle(GlowButtonStyle(compact: true)).help("Toggle full screen")
                    }
                    Menu {
                        Button("Follow anime…") { store.adding = true }
                        Button("Appearance…") { store.settings = true }
                        Button("Setup guide…") { setupOpen = true }
                        Button("Episode cleanup…") { cleanupOpen = true }
                        Divider()
                        Button("Connections & settings…") { store.settings = true }
                    } label: { Image(systemName: "ellipsis.circle") }
                        .menuStyle(.borderlessButton).fixedSize().help("More actions")
                }.padding(.horizontal, 22).padding(.top, 14).padding(.bottom, 10)
                ZStack {
                    Group {
                    switch section {
                    case .discover:
                        DiscoveryHome(discovery: discovery) { id in openSeries(id) }
                    case .library:
                        PosterLibrary { id in openSeries(id) }
                    case .schedule:
                        ScheduleBoard(discovery: discovery) { id in openSeries(id) }
                    case .downloads:
                        DownloadsView()
                    case .detail:
                        if let series = store.current { DetailView(series: series, openRelated: { id in openSeries(id) }).id(series.id) }
                        else { PosterLibrary { id in openSeries(id) } }
                    }
                    }.id(section)
                        .transition(pageTransition)
                }.animation(motionAnimation, value: section)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                if store.busy || store.connectionIssue != nil {
                    HStack {
                        if store.busy { ProgressView().controlSize(.small) }
                        Text(store.message).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        Spacer()
                        if store.connectionIssue != nil { Button("Connection settings") { store.settings = true }.font(.caption) }
                    }.padding(10).background(look.style.foreground.opacity(0.035))
                }
            }
        }
        .allowsHitTesting(!store.settings)
        .accessibilityHidden(store.settings)
        .foregroundStyle(look.style.foreground)
        .background {
            ZStack {
                LibraryBackdrop(animated: true)
                if section == .detail, let series = store.current, look.artworkBackdrop {
                    SeriesAtmosphere(url: series.bannerURL ?? series.artworkURL)
                }
            }
        }
        .overlay {
            if store.settings {
                GeometryReader { geo in
                    ZStack {
                        Color.black.opacity(0.20 * look.opacity).ignoresSafeArea()
                            .onTapGesture { store.settings = false }
                        SettingsView(onClose: { store.settings = false }, artworkURL: section == .detail ? (store.current?.bannerURL ?? store.current?.artworkURL) : nil)
                            .frame(width: min(820, geo.size.width - 32), height: min(680, geo.size.height - 32))
                            .shadow(color: .black.opacity(0.28), radius: 32, y: 12)
                    }.frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .overlay {
            if look.glass && !menuBarContent {
                LiquidRim(radius: CairoDesign.Radius.window, strength: 0.75).padding(1)
            }
        }
        .sheet(isPresented: $setupOpen) { SetupGuide() }
        .sheet(item: $store.playerItem) { NativePlayer(item: $0) }
        .sheet(isPresented: $cleanupOpen) { CleanupView() }
        .sheet(isPresented: $store.adding) { SeriesEditor() }
        .onAppear {
            if Store.isDesignDemo {
                NSApp.setActivationPolicy(.regular)
                NSApp.activate(ignoringOtherApps: true)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    NSApp.windows.first(where: { $0.canBecomeMain && $0.frame.width > 500 })?.makeKeyAndOrderFront(nil)
                }
                section = .detail
                if ProcessInfo.processInfo.arguments.contains("--demo-settings") { store.settings = true }
                return
            }
            if store.library.series.isEmpty && !UserDefaults.standard.bool(forKey: "setup.completed") { setupOpen = true }
        }
        .onChange(of: mode.destination) { _, destination in
            guard menuBarContent, let destination else { return }
            if let section = destination.section { self.section = section }
            if destination.settings { store.settings = true }
        }
        .onChange(of: store.releaseNavigation) { _, id in
            guard let id else { return }
            openSeries(id); store.releaseNavigation = nil
            Task { await store.refresh() }
        }
        .alert("Cairo", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) {
            Button("OK") { store.error = nil }
            Button("Connection settings") { store.error = nil; store.settings = true }
        } message: { Text(store.error ?? "") }
    }
    private var motionAnimation: Animation? {
        !reduceMotion ? look.pageAnimation : nil
    }
    private var pageTransition: AnyTransition {
        guard motionAnimation != nil else { return .identity }
        let distance: CGFloat = look.motionStyle == "Cinematic" ? 9 : 4
        return .opacity.combined(with: .offset(y: distance))
    }
    private var compactSidebar: some View {
        VStack(spacing: 8) {
            KairoMark(color: look.style.accent).frame(width: 34, height: 34)
                .padding(.top, 35).padding(.bottom, 20)
            ForEach([KairoSection.discover, .library, .schedule, .downloads], id: \.self) { item in
                Button {
                    withAnimation(look.sidebarAnimationIfAllowed(reduced: reduceMotion)) { section = item }
                } label: {
                    RailIcon(icon: item.icon, selected: section == item || (section == .detail && item == .library))
                }.buttonStyle(.plain).help(item.rawValue)
            }
            Spacer()
            Button { store.settings = true } label: { RailIcon(icon: "paintpalette", selected: false) }
                .buttonStyle(.plain).help("Appearance")
            Button { store.settings = true } label: { RailIcon(icon: "gearshape", selected: store.settings) }
                .buttonStyle(.plain).help("Settings")
        }.padding(.bottom, 18).frame(maxHeight: .infinity, alignment: .top)
            .background(look.style.foreground.opacity(0.018))
    }
    private var menuBarSwitch: some View {
        Button {
            withAnimation(motionAnimation) { mode.setExperimental(!mode.experimental, store: store, look: look) }
        } label: {
            HStack(spacing: 7) {
                Image(systemName: "menubar.rectangle")
                Text("Menu bar")
                Capsule().fill(mode.experimental ? look.style.accent : look.style.foreground.opacity(0.18))
                    .frame(width: 27, height: 16)
                    .overlay(alignment: mode.experimental ? .trailing : .leading) {
                        Circle().fill(.white).frame(width: 12, height: 12).padding(2)
                    }
            }.font(.system(size: 11, weight: .semibold))
            .padding(.horizontal, 9).padding(.vertical, 7)
            .background(look.style.foreground.opacity(0.045), in: Capsule())
        }.buttonStyle(.plain)
            .help("Toggle menu bar mode")
            .accessibilityLabel("Menu bar mode")
            .accessibilityValue(mode.experimental ? "On" : "Off")
    }
    private func openSeries(_ id: UUID) {
        store.selected = id; store.releases = []; section = .detail
    }
    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                KairoMark(color: look.style.accent).frame(width: 38, height: 38)
                CairoWordmark()
            }.padding(.horizontal, 20).padding(.top, 35).padding(.bottom, 27)
            Text("BROWSE").font(CairoDesign.TypeStyle.section).tracking(1.3)
                .foregroundStyle(.secondary).padding(.horizontal, 20).padding(.bottom, 10)
            ForEach([KairoSection.discover, .library, .schedule, .downloads], id: \.self) { item in
                Button { withAnimation(look.sidebarAnimationIfAllowed(reduced: reduceMotion)) { section = item } } label: {
                    SidebarLabel(item: item, selected: section == item || (section == .detail && item == .library),
                                 count: item == .downloads ? store.torrents.count : 0, namespace: sidebarPill)
                }.buttonStyle(.plain).padding(.horizontal, 10).padding(.bottom, 3)
            }
            if recentLibrary && !store.library.series.isEmpty {
                Rectangle().fill(look.style.foreground.opacity(0.08)).frame(height: 1).padding(.vertical, 18).padding(.horizontal, 18)
                Text("RECENT LIBRARY").font(CairoDesign.TypeStyle.section).tracking(1.3).foregroundStyle(.secondary)
                    .padding(.horizontal, 20).padding(.bottom, 10)
                ScrollView {
                    VStack(alignment: .leading, spacing: 7) {
                        ForEach(store.library.series.sorted { $0.title < $1.title }.prefix(12)) { series in
                            Button { openSeries(series.id) } label: {
                                HStack(spacing: 9) {
                                    LocalPoster(series: series).frame(width: 29, height: 41).clipShape(RoundedRectangle(cornerRadius: 5))
                                    VStack(alignment: .leading, spacing: 3) {
                                        TextGlowLabel(text: series.title, size: 12)
                                            .lineLimit(2)
                                        Text(series.watchStatus == "completed" ? "Completed" : "Ep \(series.nextEpisode) next")
                                            .font(.system(size: 10)).foregroundStyle(.secondary)
                                    }
                                    Spacer(minLength: 0)
                                }.padding(.horizontal, 8).padding(.vertical, 4)
                            }.buttonStyle(.plain)
                        }
                    }.padding(.horizontal, 12)
                }.scrollIndicators(.hidden)
            } else { Spacer() }
            Spacer(minLength: 8)
            VStack(alignment: .leading, spacing: 12) {
                Button { store.settings = true } label: { Label("Appearance", systemImage: "paintpalette") }
                Button { store.settings = true } label: { Label("Settings", systemImage: "gearshape") }
                Menu {
                    Button("Follow anime…") { store.adding = true }
                    Button("Setup guide…") { setupOpen = true }
                    Button("Episode cleanup…") { cleanupOpen = true }
                    Link("Support on Ko-fi", destination: URL(string: "https://ko-fi.com/sl33pyt0ast")!)
                } label: { Label("More", systemImage: "ellipsis.circle") }
                    .menuStyle(.borderlessButton)
            }.font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
                .buttonStyle(.plain).padding(20)
        }.frame(maxHeight: .infinity, alignment: .top)
            .background(look.style.foreground.opacity(0.012))
    }
}

struct KairoMark: View {
    let color: Color
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(color.opacity(0.13))
            KairoGlyph()
                .fill(LinearGradient(colors: [.white, color, color.opacity(0.72)], startPoint: .topLeading, endPoint: .bottomTrailing), style: FillStyle(eoFill: true))
                .padding(2)
                .shadow(color: color.opacity(0.65), radius: 5)
        }.accessibilityHidden(true)
    }
}


private struct SidebarLabel: View {
    @EnvironmentObject var look: Appearance
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let item: KairoSection
    let selected: Bool
    let count: Int
    let namespace: Namespace.ID
    @State private var hovered = false
    private var animation: Animation? {
        look.motionAllowed && look.animateSidebar && !reduceMotion ? look.sidebarAnimation : nil
    }
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: item.icon).frame(width: 18)
            Text(item.rawValue)
                .shadow(color: look.style.highlight.opacity(hovered && look.bloom ? 0.85 : 0), radius: 5)
            Spacer()
            if count > 0 { Text("\(count)").font(.caption.monospacedDigit()).foregroundStyle(.secondary) }
        }
        .font(.system(size: 13, weight: selected ? .semibold : .medium))
        .padding(.horizontal, 13).padding(.vertical, 11)
        .background {
            if selected {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(look.style.selectedSurface)
                    .overlay { RoundedRectangle(cornerRadius: CairoDesign.Radius.control, style: .continuous).strokeBorder(look.style.selectionEdge, lineWidth: 1) }
                    .matchedGeometryEffect(id: "sidebar selection", in: namespace)
            }
        }
        .contentShape(Rectangle())
        .animation(animation, value: selected)
        .animation(!reduceMotion && look.animateSidebar ? look.controlAnimation : nil, value: hovered)
        .onHover { hovered = $0 }
    }
}

private struct TextGlowLabel: View {
    @EnvironmentObject var look: Appearance
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var hovered = false
    let text: String
    let size: CGFloat
    var body: some View {
        Text(text).font(.system(size: size, weight: .medium))
            .shadow(color: look.style.highlight.opacity(hovered && look.bloom ? 0.8 : 0), radius: 5)
            .animation(!reduced ? look.controlAnimation : nil, value: hovered)
            .onHover { hovered = $0 }
    }
}


private struct RailIcon: View {
    @EnvironmentObject var look: Appearance
    @State private var hovering = false
    let icon: String
    let selected: Bool
    var body: some View {
        Image(systemName: icon)
            .font(.system(size: 17, weight: .medium))
            .foregroundStyle(look.style.foreground.opacity(selected || hovering ? 1 : 0.62))
            .shadow(color: look.style.highlight.opacity(hovering && look.bloom ? look.glowStrength * 0.6 : 0), radius: 5)
            .frame(width: 42, height: 38)
            .background(look.style.foreground.opacity(selected ? 0.19 : 0), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .contentShape(Rectangle())
            .animation(look.controlAnimation, value: hovering)
            .animation(look.sidebarAnimation, value: selected)
            .onHover { hovering = $0 }
    }
}
