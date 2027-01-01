import SwiftUI
import AppKit

@MainActor final class CairoDelegate: NSObject, NSApplicationDelegate {
    let store = Store()
    let look = Appearance(defaults: Store.isDesignDemo ? UserDefaults(suiteName: "CairoDesignDemo")! : .standard)
    let mode = WindowMode()
    private var demoWindow: NSWindow?
    static var inspectionWindow: Bool { Bundle.main.object(forInfoDictionaryKey: "CairoInspectionWindow") as? Bool == true }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if Store.isDesignDemo || Self.inspectionWindow {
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
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        NSApp.setActivationPolicy(.accessory)
        Task.detached(priority: .utility) { _ = StartupCleanup.run() }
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
        // A separately launched copy replaces the previous instance gracefully.
        // Finder reopening the same process continues to use the normal reopen handler.
        if !Store.isDesignDemo && !CairoDelegate.inspectionWindow,
           let identifier = Bundle.main.bundleIdentifier {
            let previous = NSRunningApplication.runningApplications(withBundleIdentifier: identifier)
                .filter { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
            for instance in previous where !instance.isTerminated { _ = instance.terminate() }
            let deadline = Date().addingTimeInterval(3)
            while previous.contains(where: { !$0.isTerminated }) && Date() < deadline {
                RunLoop.current.run(until: Date().addingTimeInterval(0.05))
            }
            if let remaining = previous.first(where: { !$0.isTerminated }) {
                remaining.activate(options: [])
                return
            }
        }
        let app = NSApplication.shared
        let delegate = CairoDelegate()
        app.delegate = delegate
        app.setActivationPolicy(Store.isDesignDemo || CairoDelegate.inspectionWindow ? .regular : .accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}

enum KairoSection: String, CaseIterable {
    case discover = "Anime", library = "Library", schedule = "Schedule", downloads = "Downloads", detail = "Series"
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

@MainActor private struct PageRoute: Identifiable {
    let id = UUID()
    let section: KairoSection
    var seriesID: UUID? = nil
    var catalog: DiscoveryAnime? = nil
    var scroll = ScrollMemory()
    var animeBrowse = AnimeBrowseState()
}

struct MainView: View {
    var menuBarContent = false
    @StateObject private var discovery = DiscoveryStore()
    @State private var pages = [PageRoute(section: .discover)]
    @State private var pageIndex = 0
    @State private var animateEntrance = false
    @State private var searchExpanded = false
    @State private var toastMenuOpen = false
    @State private var toastMenuRevealed = 0
    @State private var toastRevealTask: Task<Void, Never>?
    @State private var toastMenuSelection = ""
    @State private var toastHover = false
    @State private var toastMenuHover: String?
    @State private var menuResizeStart: NSSize?
    @State private var selectedSettingsPage: SettingsPage?
    @State private var globalQuery = ""
    @State private var animeMatches: [DiscoveryAnime] = []
    @State private var searching = false
    @State private var searchFailed = false
    @FocusState private var searchFocused: Bool
    private var section: KairoSection { pages[pageIndex].section }
    @AppStorage("window.dockLabels") private var dockLabels = false
    @AppStorage("window.dockVisible") private var dockVisible = true
    @AppStorage("window.recentLibrary") private var recentLibrary = true
    @State private var setupOpen = false
    @State private var cleanupOpen = false
    @State private var showStorage = false
    @State private var compactPlayer: Bool?
    @State private var playerHeight: CGFloat?
    @State private var availableHeight: CGFloat = 740
    private var maximumPlayerHeight: CGFloat { max(250, availableHeight - 300) }
    private var expandedHeight: CGFloat { min(maximumPlayerHeight, playerHeight ?? 420) }
    private var animePlayer: PlayerItem? { mode.playerDetached ? nil : store.playerItem }
    private var playerVisible: Bool { animePlayer != nil }
    private var playingTitleOpen: Bool {
        if let animePlayer { return pages[pageIndex].seriesID == animePlayer.seriesID }
        return false
    }
    private var compact: Bool { compactPlayer ?? !playingTitleOpen }
    @StateObject private var cache = CacheMonitor.shared
    @EnvironmentObject var store: Store
    @EnvironmentObject var look: Appearance
    @EnvironmentObject var mode: WindowMode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        VStack(spacing: 0) {
                if playerVisible {
                    GeometryReader { viewport in
                        playerPanel
                            .environment(\.compactPlayback, compact)
                            .environment(\.togglePlaybackSize, { compactPlayer = !compact })
                            .environment(\.returnToPlayingTitle, playingTitleOpen ? nil : returnToTitle)
                            .frame(width: viewport.size.width, height: viewport.size.height)
                    }
                    .frame(height: compact ? 200 : expandedHeight)
                    .padding(.horizontal, 14)
                    PlayerDivider(height: expandedHeight, maximum: maximumPlayerHeight, compact: compact) { height in
                        playerHeight = height
                        compactPlayer = false
                    }
                    .transition(.opacity)
                }
                dockPage
                if store.busy {
                    HStack {
                        ProgressView().controlSize(.small)
                        Text(store.message)
                        Spacer()
                    }.font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        .padding(10).background(look.style.foreground.opacity(0.035))
                }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { availableHeight = $0 }
        .animation(motionAnimation, value: playerVisible)
        .animation(motionAnimation, value: compact)
        .onChange(of: pageIndex) { _, _ in compactPlayer = nil }
        .onChange(of: store.settings) { _, requested in
            if requested { store.settings = false; openToastSettings() }
        }
        .onChange(of: animePlayer?.id) { _, id in
            compactPlayer = nil
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if !isDetailPage || playerVisible { toolbar.padding(.horizontal, 14).padding(.top, 8).padding(.bottom, 6) }
        }
        .overlay(alignment: .top) {
            if isDetailPage && !playerVisible { toolbar.padding(.horizontal, 14).padding(.top, 10) }
        }
        .overlay(alignment: .topLeading) {
            ZStack(alignment: .topLeading) {
                if toastMenuOpen {
                    Color.black.opacity(0.45).ignoresSafeArea()
                        .onTapGesture { closeToastMenu() }
                    toastQuickMenu
                        .padding(.leading, 14).padding(.top, 70)
                        .transition(.opacity.combined(with: .offset(y: -8)))
                }
                toastLauncherButton
                    .padding(.leading, 14).padding(.top, isDetailPage && !playerVisible ? 10 : 8)
            }
            .zIndex(30)
        }
        .overlay(alignment: .bottomTrailing) {
            if menuBarContent {
                Path { path in
                    for inset in [7.0, 14.0, 21.0] {
                        path.move(to: CGPoint(x: 29 - inset, y: 29))
                        path.addLine(to: CGPoint(x: 29, y: 29 - inset))
                    }
                }
                    .stroke(look.style.foreground.opacity(0.65), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                    .frame(width: 34, height: 34)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 1)
                        .onChanged { value in
                            let start = menuResizeStart ?? mode.menuSize
                            if menuResizeStart == nil { menuResizeStart = start }
                            mode.resizeMenu(to: NSSize(width: start.width + value.translation.width,
                                                        height: start.height + value.translation.height))
                        }
                        .onEnded { _ in menuResizeStart = nil; mode.saveMenuSize() })
                    .help("Drag to resize Cairo")
                    .accessibilityLabel("Resize Cairo window")
                    .padding(8)
                    .zIndex(31)
            }
        }
        .allowsHitTesting(!store.settings)
        .accessibilityHidden(store.settings)
        .foregroundStyle(look.style.foreground)
        .toggleStyle(MagneticSwitchStyle())
        .background {
            ZStack {
                LibraryBackdrop(animated: look.motionStyle == "Cinematic")
                // Keep the palette stable across routes. Artwork remains in the hero and settings.

            }
        }
        .overlay {
            if store.settings && Store.isDesignDemo {
                GeometryReader { geo in
                    ZStack {
                        Color.black.opacity(0.20 * look.opacity).ignoresSafeArea()
                            .onTapGesture { store.settings = false; showStorage = false }
                        SettingsView(onClose: { store.settings = false; showStorage = false }, artworkURL: section == .detail ? (store.current?.bannerURL ?? store.current?.artworkURL) : nil, startInStorage: showStorage)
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
        .task {
            guard !Store.isDesignDemo else { return }
            while !Task.isCancelled {
                await cache.refresh()
                do { try await Task.sleep(nanoseconds: 60_000_000_000) } catch { break }
            }
        }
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
            if destination.settings { openToastSettings() }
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
    private var isDetailPage: Bool { section == .detail }
    private var toolbar: some View {
        HStack(spacing: 8) {
            Color.clear.frame(width: 42, height: 42).accessibilityHidden(true)
            if pageIndex > 0 || pageIndex + 1 < pages.count {
                HStack(spacing: 4) {
                    if pageIndex > 0 {
                        Button { closeSearch(); moveHistory(-1) } label: { Image(systemName: "chevron.left") }
                            .buttonStyle(HistoryGlyphStyle()).keyboardShortcut(.leftArrow, modifiers: .command).help("Back")
                    }
                    if pageIndex + 1 < pages.count {
                        Button { closeSearch(); moveHistory(1) } label: { Image(systemName: "chevron.right") }
                            .buttonStyle(HistoryGlyphStyle()).keyboardShortcut(.rightArrow, modifiers: .command).help("Forward")
                    }
                }
            }
            Spacer(minLength: 4)
            if section == .discover {
                AnimeBrowseTopBar(state: pages[pageIndex].animeBrowse) {
                    Task { await discovery.load(api: store.api, followed: store.library.series, force: true) }
                }
            } else {
                searchControl
            }
            Menu {
                if menuBarContent {
                    Button("Close to menu bar") { mode.closeToMenu() }
                } else {
                    Button("Toggle full screen") { NSApp.keyWindow?.toggleFullScreen(nil) }
                }
                Button("Downloads") { navigate(.downloads) }
                Button("Follow anime…") { store.adding = true }
                Button("Appearance…") { openToastSettings(.style) }
                Button("Setup guide…") { setupOpen = true }
                Button("Episode cleanup…") { cleanupOpen = true }
                if cache.needsAttention {
                    Button("Review cache storage…") { openToastSettings(.storage) }
                }
                if recentLibrary && !continuing.isEmpty {
                    Menu("Continue watching") {
                        ForEach(continuing, id: \.series.id) { entry in
                            Button(entry.series.title + " · Episode " + String(entry.episode.number)) {
                                openSeries(entry.series.id)
                                store.playPreferred(entry.episode, series: entry.series)
                            }
                        }
                    }
                }
                Divider()
                Button("Settings…") { openToastSettings() }
            } label: { Image(systemName: "ellipsis.circle") }
                .menuStyle(.borderlessButton).fixedSize().help("More actions")
                .padding(8).modifier(FloatingToolbarSurface())
        }
        .overlay(alignment: .topTrailing) {
            if searchExpanded && !globalQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                searchResults
                    .padding(.top, 52)
                    .padding(.trailing, 48)
                    .zIndex(10)
            }
        }
        .task(id: searchExpanded ? globalQuery : "") {
            let query = globalQuery.trimmingCharacters(in: .whitespacesAndNewlines)
            guard searchExpanded, !query.isEmpty else { return }
            searching = true
            searchFailed = false
            animeMatches = []
            do {
                try await Task.sleep(nanoseconds: 300_000_000)
                async let anime = store.api.discovery(search: query)
                let a = try? await anime
                guard !Task.isCancelled else { return }
                animeMatches = a ?? []
                searchFailed = a == nil
                searching = false
            } catch { }
        }
        .onExitCommand { if searchExpanded { closeSearch() } }
    }
    private var toastLauncherButton: some View {
        Button { toggleToastMenu() } label: {
            KairoMark(color: look.style.accent).frame(width: 26, height: 26).padding(8)
                .shadow(color: toastMenuOpen || toastHover ? look.style.accent.opacity(0.8) : .clear, radius: 10)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .modifier(FloatingToolbarSurface())
        .frame(width: 50, height: 50)
        .contentShape(Circle())
        .overlay(Circle().strokeBorder(look.style.accent.opacity(toastMenuOpen || toastHover ? 0.9 : 0), lineWidth: 1)
            .shadow(color: look.style.accent.opacity(toastMenuOpen || toastHover ? 0.7 : 0), radius: 8))
        .onHover { hovered in withAnimation(.easeOut(duration: 0.12)) { toastHover = hovered } }
        .accessibilityLabel(toastMenuOpen ? "Close Cairo menu" : "Open Cairo menu")
        .accessibilityIdentifier("qa.launcher")
        .help("Cairo quick menu")
    }
    private var searchControl: some View {
        HStack(spacing: 6) {
            if searchExpanded {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("", text: $globalQuery, prompt: Text("Search anime").foregroundStyle(.white.opacity(0.75)))
                    .textFieldStyle(.plain)
                    .foregroundStyle(.white)
                    .environment(\.colorScheme, .dark)
                    .focused($searchFocused)
                    .frame(width: 180)
            }
            Button {
                if searchExpanded { closeSearch() }
                else {
                    searchExpanded = true
                    DispatchQueue.main.async { searchFocused = true }
                }
            } label: {
                Image(systemName: searchExpanded ? "xmark" : "magnifyingglass")
                    .frame(width: 22, height: 22)
            }
            .buttonStyle(.plain)
            .help(searchExpanded ? "Close search" : "Search anime")
            .accessibilityLabel(searchExpanded ? "Close search" : "Search")
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .modifier(FloatingToolbarSurface())
        .background { if searchExpanded { Capsule().fill(Color(white: 0.16)) } }
    }
    private func closeSearch() {
        searchExpanded = false
        searchFocused = false
        globalQuery = ""
        searching = false
    }
    private var searchResults: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                if searching {
                    ProgressView().controlSize(.small)
                } else if animeMatches.isEmpty {
                    Text(searchFailed ? "Search unavailable. Try again." : "No results found.")
                        .foregroundStyle(.secondary)
                }
                if !animeMatches.isEmpty {
                    Text("Anime").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    ForEach(Array(animeMatches.prefix(6))) { item in
                        Button { closeSearch(); openCatalog(item) } label: {
                            Text(item.name).frame(maxWidth: .infinity, alignment: .leading)
                        }.buttonStyle(QuietControlStyle())
                    }
                }
            }.padding(12)
        }
        .frame(width: 320, height: 260)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(look.style.accent.opacity(0.25), lineWidth: 0.8) }
        .shadow(color: .black.opacity(0.25), radius: 12, y: 5)
    }

    private var dockSelection: KairoSection {
        switch section {
        case .detail: pages[pageIndex].catalog == nil ? .library : .discover
        default: section
        }
    }

    private func returnToTitle() {
        closeSearch()
        if let item = animePlayer {
            openSeries(item.seriesID)
        }
    }

    @ViewBuilder private var playerPanel: some View {
        if let item = animePlayer {
            NativePlayer(item: item).id(item.id)
        }
    }

    private var toastQuickMenu: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 8) {
                ForEach(Array(quickDestinations.enumerated()), id: \.offset) { index, destination in
                    Button {
                        toastMenuSelection = destination.title
                        selectedSettingsPage = nil
                    } label: {
                        Group {
                            if destination.title == "Anime" { AnimeMenuGlyph().frame(width: 23, height: 23) }
                            else { Image(systemName: destination.icon).font(.system(size: 18, weight: .medium)) }
                        }
                            .frame(width: 42, height: 42)
                            .foregroundStyle(toastMenuSelection == destination.title ? look.style.accent : look.style.foreground)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .background(.regularMaterial, in: Circle())
                    .overlay(Circle().strokeBorder(toastMenuSelection == destination.title ? look.style.accent : look.style.foreground.opacity(0.2), lineWidth: 1))
                    .shadow(color: toastMenuSelection == destination.title ? look.style.accent.opacity(0.4) : .clear, radius: 8)
                    .offset(y: index < toastMenuRevealed ? 0 : -14)
                    .opacity(index < toastMenuRevealed ? 1 : 0)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.14).delay(Double(index) * 0.025), value: toastMenuRevealed)
                    .allowsHitTesting(toastMenuOpen)
                    .onHover { hovered in
                        toastMenuHover = hovered ? destination.title : nil
                    }
                    .help(destination.title)
                    .accessibilityLabel(destination.title)
                    .accessibilityIdentifier("qa.quick.\(destination.title)")
                }
                SupportCoffeeButton(compact: true)
                    .help("Buy me a coffee")
            }
            HStack(alignment: .top, spacing: 10) {
            if !toastMenuSelection.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(toastSubmenuItems, id: \.title) { item in
                    Button {
                        if toastMenuSelection != "Settings" {
                            toastMenuOpen = false
                        }
                        item.action()
                    } label: {
                        Label(item.title, systemImage: item.icon)
                            .font(.system(size: 13, weight: .medium))
                            .frame(width: 154, alignment: .leading)
                            .padding(.horizontal, 10).padding(.vertical, 9)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .contentShape(Rectangle())
                    .background(
                        toastMenuSelection == "Settings" && selectedSettingsPage?.rawValue == item.title
                            ? look.style.accent.opacity(0.16) : .clear,
                        in: RoundedRectangle(cornerRadius: 8)
                    )
                    .help(item.title)
                    .accessibilityIdentifier("qa.submenu.\(item.title)")
                }
            }
            .padding(7)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 13))
            .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(look.style.accent.opacity(0.35), lineWidth: 0.8))
            .padding(.top, CGFloat(quickDestinations.firstIndex(where: { $0.title == toastMenuSelection }) ?? 0) * 50)
            }
            if toastMenuSelection == "Settings", let selectedSettingsPage {
                VStack(alignment: .leading, spacing: 8) {
                    Button {
                        withAnimation(.easeOut(duration: 0.16)) { self.selectedSettingsPage = nil }
                    } label: {
                        Label("Settings", systemImage: "chevron.left")
                            .font(.system(size: 13, weight: .semibold))
                    }
                    .buttonStyle(.plain)
                    SettingsView(startPage: selectedSettingsPage, embeddedInToast: true,
                                 embeddedWidth: toastSettingsWidth,
                                 embeddedHeight: toastSettingsHeight)
                        .frame(width: toastSettingsWidth, height: toastSettingsHeight)
                }
                .padding(12)
                .background(look.style.base.opacity(0.96), in: RoundedRectangle(cornerRadius: 18))
                .transition(.opacity.combined(with: .offset(x: -10)))
            }
        }
        }
        .overlay(alignment: .topLeading) {
            if let hover = toastMenuHover, hover != toastMenuSelection,
               let index = quickDestinations.firstIndex(where: { $0.title == hover }) {
                Text(hover)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(look.style.foreground)
                    .padding(.horizontal, 12).frame(height: 42)
                    .background(.regularMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(look.style.accent.opacity(0.55), lineWidth: 0.8))
                    .offset(x: 62, y: CGFloat(index) * 50)
                    .allowsHitTesting(false)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Cairo quick menu")
    }
    private var toastSettingsWidth: CGFloat { max(380, min(620, mode.menuSize.width - 480)) }
    private var toastSettingsHeight: CGFloat { max(360, min(500, mode.menuSize.height - 155)) }
    private var toastSubmenuItems: [(title: String, icon: String, action: () -> Void)] {
        switch toastMenuSelection {
        case "Anime": return [
            ("Discover anime", "sparkle.magnifyingglass", { openHome() }),
            ("My anime", "square.grid.2x2", { navigate(.library) }),
            ("Schedule", "calendar", { navigate(.schedule) })]
        case "Library": return [("Open library", "square.grid.2x2", { navigate(.library) })]
        case "Schedule": return [("Open schedule", "calendar", { navigate(.schedule) })]
        case "Downloads": return [("View downloads", "arrow.down.circle", { navigate(.downloads) })]
        case "Settings": return SettingsPage.allCases.map { page in
            (page.rawValue, page.icon, {
                selectedSettingsPage = page
            })
        }
        default: return [("Open", "arrow.right", { openHome() })]
        }
    }
    private var quickDestinations: [(title: String, icon: String, action: () -> Void)] {
        var result: [(String, String, () -> Void)] = [
            ("Anime", "play.rectangle.on.rectangle", { openHome() }),
            ("Library", "square.grid.2x2", { navigate(.library) }),
            ("Schedule", "calendar", { navigate(.schedule) }),
            ("Downloads", "arrow.down.circle", { navigate(.downloads) }),
            ("Settings", "gearshape", { selectedSettingsPage = nil })
        ]
        if let id = store.playerItem?.seriesID {
            result.insert(("Now playing", "play.rectangle", { openSeries(id) }), at: 1)
        }
        return result
    }
    private func openToastSettings(_ page: SettingsPage? = nil) {
        toastRevealTask?.cancel()
        selectedSettingsPage = page
        toastMenuSelection = "Settings"
        toastMenuHover = nil
        toastMenuRevealed = quickDestinations.count
        withAnimation(motionAnimation) { toastMenuOpen = true }
    }
    private func toggleToastMenu() {
        if toastMenuOpen {
            closeToastMenu()
            return
        }
        toastRevealTask?.cancel()
        toastMenuRevealed = 0
        toastMenuSelection = ""
        toastMenuHover = nil
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.16)) { toastMenuOpen = true }
        toastMenuRevealed = quickDestinations.count
    }
    private func closeToastMenu() {
        toastRevealTask?.cancel()
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.14)) { toastMenuOpen = false }
        toastMenuHover = nil
    }
    private var dockPage: some View {
        GeometryReader { geometry in
            let narrow = geometry.size.width < 760
            let layout: DockLayout = playerVisible ? .bottom : look.dockLayout
            let rail = dockVisible && (layout == .rail || (layout == .adaptive && narrow))
            let top = dockVisible && layout == .top
            let alignment: Alignment = rail ? .leading : top ? .top : layout == .corner ? .bottomTrailing : .bottom
            ZStack {
                pageView(pages[pageIndex], active: true)
                    .modifier(PageArrival(animation: animateEntrance ? motionAnimation : nil))
                    .id(pages[pageIndex].id)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            .animation(nil, value: pages[pageIndex].id)
            .overlay(alignment: alignment) {
                if dockVisible {
                    CairoDock(layout: layout, narrow: narrow, showLabels: dockLabels, selected: dockSelection,
                              navigate: { target in target == .discover ? openHome() : navigate(target) }, settings: { store.settings = true })
                        .padding(12)
                }
            }
        }
    }

    private var motionAnimation: Animation? {
        !reduceMotion ? look.pageAnimation : nil
    }
    private var pageTransition: AnyTransition {
        guard motionAnimation != nil else { return .identity }
        let distance: CGFloat = look.motionStyle == "Cinematic" ? 9 : 4
        return .opacity.combined(with: .offset(y: distance))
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
            DiscoveryHome(discovery: discovery, browseState: page.animeBrowse, scrollMemory: page.scroll, openSeries: openSeries, openCatalog: openCatalog)

        case .library:
            AnimePosterLibrary(openSeries: openSeries)
        case .schedule:
            ScheduleBoard(discovery: discovery, openSeries: openSeries, openCatalog: openCatalog)
        case .downloads:
            DownloadsView()
        case .detail:
            if let item = page.catalog {
                RelatedAnimePage(item: item, openSeries: openSeries, embedded: true, scrollMemory: page.scroll, openCatalog: openCatalog, openGenre: openAnimeGenre)
            } else if let series = store.library.series.first(where: { $0.id == page.seriesID }) {
                DetailView(series: series, openRelated: openSeries, openCatalog: openCatalog, openGenre: openAnimeGenre, active: active, scrollMemory: page.scroll)
            } else {
                AnimePosterLibrary(openSeries: openSeries)
            }
        }
    }
    private func navigate(_ section: KairoSection, seriesID: UUID? = nil, catalog: DiscoveryAnime? = nil) {
        let current = pages[pageIndex]
        if current.section == section && current.seriesID == seriesID && current.catalog?.id == catalog?.id { return }
        var route = PageRoute(section: section, seriesID: seriesID, catalog: catalog)
        if section == .discover,
           let previous = pages.last(where: { $0.section == section }) {
            route.scroll = previous.scroll
            route.animeBrowse = previous.animeBrowse
        }
        if pageIndex + 1 < pages.count { pages.removeSubrange((pageIndex + 1)..<pages.count) }
        pages.append(route)
        animateEntrance = true
        pageIndex = pages.count - 1
        if let seriesID { store.selected = seriesID; store.releases = [] }
    }
    private func openHome() {
        closeSearch()
        toastMenuOpen = false
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            pages = [PageRoute(section: .discover)]
            pageIndex = 0
            animateEntrance = false
        }
    }
    private func moveHistory(_ delta: Int, fallback: KairoSection? = nil) {
        let next = pageIndex + delta
        guard pages.indices.contains(next) else {
            if let fallback { navigate(fallback) }
            return
        }
        // History changes are immediate. Avoid cross-fading two artwork-heavy pages.
        animateEntrance = false
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { pageIndex = next }
        if let id = pages[next].seriesID { store.selected = id; store.releases = [] }
    }
    private func openSeries(_ id: UUID) { navigate(.detail, seriesID: id) }
    private func openCatalog(_ item: DiscoveryAnime) {
        if let id = store.followedID(item) { openSeries(id) }
        else { navigate(.detail, catalog: item) }
    }
    private func openAnimeGenre(_ genre: String) {
        openHome()
        pages[0].animeBrowse.genres = [genre]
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

}

struct KairoMark: View {
    let color: Color
    var body: some View {
        KairoGlyph(mascot: .toast)
            .fill(color)
            .padding(1)
            .accessibilityHidden(true)
    }
}

struct QuietControlStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        QuietControl(configuration: configuration)
    }
    private struct QuietControl: View {
        let configuration: ButtonStyleConfiguration
        @EnvironmentObject private var look: Appearance
        @State private var hovered = false
        var body: some View {
            configuration.label
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(hovered ? look.style.foreground : look.style.foreground.opacity(0.66))
                .padding(.horizontal, 7).padding(.vertical, 6)
                .background(look.style.foreground.opacity(configuration.isPressed ? 0.12 : hovered ? 0.055 : 0), in: RoundedRectangle(cornerRadius: 7))
                .shadow(color: look.style.accent.opacity(hovered && look.bloom ? 0.32 : 0), radius: 7)
                .contentShape(Rectangle())
                .onHover { hovered = $0 }
        }
    }
}
