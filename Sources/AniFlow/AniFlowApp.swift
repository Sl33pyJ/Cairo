import SwiftUI
import AppKit

@MainActor final class CairoDelegate: NSObject, NSApplicationDelegate {
    let store = Store()
    let look = Appearance(defaults: Store.isDesignDemo ? UserDefaults(suiteName: "CairoDesignDemo")! : .standard)
    let mode = WindowMode()
    private var demoWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if Store.isDesignDemo {
            NSApp.setActivationPolicy(.regular)
            let root = MainWindowRoot().environmentObject(store).environmentObject(look).environmentObject(mode)
                .preferredColorScheme(look.style.scheme).tint(look.style.accent)
            let window = NSWindow(contentViewController: NSHostingController(rootView: root))
            window.styleMask = [.titled, .closable, .resizable, .fullSizeContentView]
            window.titlebarAppearsTransparent = true
            window.setContentSize(NSSize(width: 1100, height: 740))
            window.isReleasedWhenClosed = false
            demoWindow = window
            window.center()
            window.makeKeyAndOrderFront(nil)
            return
        }
        NSApp.setActivationPolicy(.accessory)
        mode.configure(store: store, look: look)
        AppUpdates.shared.start()
    }
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls { Task { await store.callback(url) } }
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        mode.show()
        return false
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

@main struct AniFlowApp {
    @MainActor static func main() {
        let app = NSApplication.shared
        let delegate = CairoDelegate()
        app.delegate = delegate
        app.setActivationPolicy(Store.isDesignDemo ? .regular : .accessory)
        withExtendedLifetime(delegate) { app.run() }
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

private struct PageRoute: Identifiable {
    let id = UUID()
    let section: KairoSection
    var seriesID: UUID? = nil
    var catalog: DiscoveryAnime? = nil
}

struct MainView: View {
    var menuBarContent = false
    @StateObject private var discovery = DiscoveryStore()
    @State private var pages = [PageRoute(section: .discover)]
    @State private var pageIndex = 0
    private var section: KairoSection { pages[pageIndex].section }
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
                    Button { moveHistory(-1) } label: { Image(systemName: "chevron.left") }
                        .buttonStyle(GlowButtonStyle(compact: true)).disabled(pageIndex == 0).keyboardShortcut(.leftArrow, modifiers: .command).help("Back")
                    Button { moveHistory(1) } label: { Image(systemName: "chevron.right") }
                        .buttonStyle(GlowButtonStyle(compact: true)).disabled(pageIndex + 1 >= pages.count).keyboardShortcut(.rightArrow, modifiers: .command).help("Forward")
                    if !menuBarContent { menuBarSwitch }
                    Text(section == .detail ? "Library / Series" : section.rawValue)
                        .font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
                    Spacer()
                    if menuBarContent {
                        Button { mode.closeToMenu() } label: { Image(systemName: "chevron.up") }
                            .buttonStyle(GlowButtonStyle(compact: true)).help("Close to menu bar")
                    }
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
                    ForEach(Array(pages.enumerated()), id: \.element.id) { index, page in
                        pageView(page, active: index == pageIndex)
                            .offset(y: index == pageIndex ? 0 : 7)
                            .animation(look.motionAllowed && !reduceMotion ? .spring(response: 0.34, dampingFraction: 0.88) : nil, value: pageIndex)
                            .opacity(index == pageIndex ? 1 : 0)
                            .allowsHitTesting(index == pageIndex)
                            .accessibilityHidden(index != pageIndex)
                    }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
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
        .toggleStyle(MagneticSwitchStyle())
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
        .sheet(isPresented: $cleanupOpen) { CleanupView() }
        .sheet(isPresented: $store.adding) { SeriesEditor() }
        .onAppear {
            if Store.isDesignDemo {
                NSApp.setActivationPolicy(.regular)
                NSApp.activate(ignoringOtherApps: true)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    NSApp.windows.first(where: { $0.canBecomeMain && $0.frame.width > 500 })?.makeKeyAndOrderFront(nil)
                }
                if let id = store.selected { openSeries(id) }
                if ProcessInfo.processInfo.arguments.contains("--demo-settings") { store.settings = true }
                return
            }
            if store.library.series.isEmpty && !UserDefaults.standard.bool(forKey: "setup.completed") { setupOpen = true }
        }
        .onChange(of: mode.destination) { _, destination in
            guard let destination else { return }
            if let section = destination.section { navigate(section) }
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
                    navigate(item)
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
    @ViewBuilder private func pageView(_ page: PageRoute, active: Bool) -> some View {
        switch page.section {
        case .discover:
            DiscoveryHome(discovery: discovery, openSeries: openSeries, openCatalog: openCatalog)
        case .library:
            PosterLibrary { openSeries($0) }
        case .schedule:
            ScheduleBoard(discovery: discovery, openSeries: openSeries, openCatalog: openCatalog)
        case .downloads:
            DownloadsView()
        case .detail:
            if let item = page.catalog {
                RelatedAnimePage(item: item, openSeries: openSeries, embedded: true, openCatalog: openCatalog)
            } else if let series = store.library.series.first(where: { $0.id == page.seriesID }) {
                DetailView(series: series, openRelated: openSeries, openCatalog: openCatalog, active: active)
            } else {
                PosterLibrary { openSeries($0) }
            }
        }
    }
    private func navigate(_ section: KairoSection, seriesID: UUID? = nil, catalog: DiscoveryAnime? = nil) {
        let current = pages[pageIndex]
        if current.section == section && current.seriesID == seriesID && current.catalog?.id == catalog?.id { return }
        if pageIndex + 1 < pages.count { pages.removeSubrange((pageIndex + 1)..<pages.count) }
        pages.append(PageRoute(section: section, seriesID: seriesID, catalog: catalog))
        pageIndex = pages.count - 1
        if let seriesID { store.selected = seriesID; store.releases = [] }
    }
    private func moveHistory(_ delta: Int) {
        let next = pageIndex + delta
        guard pages.indices.contains(next) else { return }
        pageIndex = next
        if let id = pages[next].seriesID { store.selected = id; store.releases = [] }
    }
    private func openSeries(_ id: UUID) { navigate(.detail, seriesID: id) }
    private func openCatalog(_ item: DiscoveryAnime) {
        if let id = store.followedID(item) { openSeries(id) }
        else { navigate(.detail, catalog: item) }
    }
    private var continuing: [(series: Series, episode: Episode)] {
        store.library.series.compactMap { series -> (series: Series, episode: Episode)? in
            let episodes = series.downloads.filter {
                guard !$0.watched, let progress = $0.playback else { return false }
                return progress.position > 0 && progress.fraction < 0.95 && store.videoURL($0) != nil
            }
            guard let episode = episodes.max(by: { ($0.playback?.updated ?? .distantPast) < ($1.playback?.updated ?? .distantPast) }) else { return nil }
            return (series, episode)
        }.sorted { ($0.episode.playback?.updated ?? .distantPast) > ($1.episode.playback?.updated ?? .distantPast) }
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
                Button { navigate(item) } label: {
                    SidebarLabel(item: item, selected: section == item || (section == .detail && item == .library),
                                 count: item == .downloads ? store.torrents.count : 0, namespace: sidebarPill)
                }.buttonStyle(.plain).padding(.horizontal, 10).padding(.bottom, 3)
            }
            if recentLibrary && !continuing.isEmpty {
                Rectangle().fill(look.style.foreground.opacity(0.08)).frame(height: 1).padding(.vertical, 18).padding(.horizontal, 18)
                Text("CONTINUE WATCHING").font(CairoDesign.TypeStyle.section).tracking(1.3).foregroundStyle(.secondary)
                    .padding(.horizontal, 20).padding(.bottom, 10)
                ScrollView {
                    VStack(alignment: .leading, spacing: 7) {
                        ForEach(continuing, id: \.series.id) { entry in
                            Button {
                                openSeries(entry.series.id)
                                store.playPreferred(entry.episode, series: entry.series)
                            } label: {
                                HStack(spacing: 9) {
                                    LocalPoster(series: entry.series).frame(width: 29, height: 41).clipShape(RoundedRectangle(cornerRadius: 5))
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(entry.series.title).font(.system(size: 12, weight: .medium)).lineLimit(2)
                                        Text("Episode \(entry.episode.number)").font(.system(size: 10)).foregroundStyle(.secondary)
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
