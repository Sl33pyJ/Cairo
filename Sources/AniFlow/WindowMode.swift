import SwiftUI
import AppKit
import QuartzCore
import Combine

// A retained hosting controller keeps navigation and settings alive between presentations.
@MainActor final class WindowMode: NSObject, ObservableObject, NSWindowDelegate {
    @Published private(set) var experimental = true
    @Published private(set) var playerDetached = false
    struct Destination: Equatable {
        let id = UUID()
        let section: KairoSection?
        let settings: Bool
    }
    @Published var destination: Destination?
    private var iconSubscription: AnyCancellable?
    private var activitySubscriptions = Set<AnyCancellable>()
    private var iconTimer: Timer?
    private var iconFrame = 0
    private var activityDefaultsObserver: NSObjectProtocol?
    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    @Published private var preferredMenuSize = NSSize(width: 1280, height: 860)
    private var detachedWindow: NSWindow?
    private var localMonitor: Any?
    private var globalMonitor: Any?
    private weak var window: NSWindow?
    private var store: Store?
    private var look: Appearance?
    var openMain: (() -> Void)?

    func register(_ window: NSWindow) { self.window = window }
    func configure(store: Store, look: Appearance) {
        guard !Store.isDesignDemo, statusItem == nil else { return }
        self.store = store
        self.look = look
        let host = NSHostingController(rootView:
            MainView(menuBarContent: true)
                .environmentObject(store).environmentObject(look).environmentObject(self)
                .environment(\.inMenuPanel, true)
                .preferredColorScheme(look.style.scheme).tint(look.style.accent)
                .frame(minWidth: 920, idealWidth: 1280, minHeight: 650, idealHeight: 860)
        )
        let panel = NSPopover()
        panel.behavior = .applicationDefined
        panel.animates = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        panel.contentSize = NSSize(width: 1280, height: 860)
        panel.contentViewController = host
        popover = panel
        if let width = UserDefaults.standard.object(forKey: "window.menuWidth") as? Double,
           let height = UserDefaults.standard.object(forKey: "window.menuHeight") as? Double {
            preferredMenuSize = NSSize(width: width, height: height)
        }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            button.image = KairoGlyph.statusImage(look.menuMascot)
            button.target = self
            button.action = #selector(statusClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.toolTip = "Cairo"
        }
        statusItem = item
        iconSubscription = look.$menuMascot.sink { [weak self] mascot in
            self?.statusItem?.button?.image = KairoGlyph.statusImage(mascot)
        }
        let refresh: () -> Void = { [weak self] in
            Task { @MainActor in self?.updateIconActivity() }
        }
        look.objectWillChange.sink { _ in refresh() }.store(in: &activitySubscriptions)
        store.$torrents.sink { _ in refresh() }.store(in: &activitySubscriptions)
        store.$busy.sink { _ in refresh() }.store(in: &activitySubscriptions)
        store.playback.$isPlaying.sink { _ in refresh() }.store(in: &activitySubscriptions)
        activityDefaultsObserver = NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { _ in refresh() }
        let events: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown, .keyDown]
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: events) { [weak self] event in
            guard let self, self.popover?.isShown == true else { return event }
            if event.type == .keyDown {
                if event.keyCode == 53 { self.closeToMenu(); return nil }
                return event
            }
            let panelWindow = self.popover?.contentViewController?.view.window
            let statusWindow = self.statusItem?.button?.window
            if event.window !== panelWindow && event.window !== statusWindow &&
                event.window?.sheetParent !== panelWindow && event.window?.parent !== panelWindow {
                self.closeToMenu()
            }
            return event
        }
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
            Task { @MainActor in
                if self?.popover?.isShown == true { self?.closeToMenu() }
            }
        }
    }
    private func updateIconActivity() {
        guard let store, let look else { return }
        let defaults = UserDefaults.standard
        let enabled = defaults.bool(forKey: "menuMotion.enabled")
        let downloads = defaults.object(forKey: "menuMotion.downloads") as? Bool ?? true
        let playback = defaults.object(forKey: "menuMotion.playback") as? Bool ?? true
        let transferring = store.torrents.contains { torrent in
            let state = torrent.state.lowercased()
            return torrent.progress < 1 && (state.contains("downloading") || state.contains("metadl") || state.contains("forceddl"))
        }
        let active = enabled && look.motionAllowed && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion &&
            ((downloads && (store.busy || transferring)) || (playback && store.playback.isPlaying))
        if active, iconTimer == nil {
            iconFrame = 0
            iconTimer = Timer.scheduledTimer(withTimeInterval: 0.18, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.advanceIcon() }
            }
        } else if !active {
            iconTimer?.invalidate(); iconTimer = nil
            statusItem?.button?.image = KairoGlyph.statusImage(look.menuMascot)
        }
    }
    private func advanceIcon() {
        guard let look else { return }
        iconFrame = (iconFrame + 1) % 28
        // A short movement followed by a quiet interval keeps the menu bar unobtrusive.
        let frame = iconFrame < 8 ? iconFrame : 0
        statusItem?.button?.image = KairoGlyph.statusImage(look.menuMascot, frame: frame)
    }
    deinit {
        iconTimer?.invalidate()
        if let activityDefaultsObserver { NotificationCenter.default.removeObserver(activityDefaultsObserver) }
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
    }
    @objc private func statusClicked(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || (event?.clickCount ?? 0) > 1 {
            showContextMenu(sender)
        } else if popover?.isShown == true {
            closeToMenu()
        } else {
            show()
        }
    }
    private func showContextMenu(_ button: NSStatusBarButton) {
        let menu = NSMenu()
        func add(_ title: String, _ action: Selector, symbol: String, value: String? = nil) {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            item.representedObject = value
            item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            menu.addItem(item)
        }
        add("Show Cairo", #selector(showFromMenu), symbol: "macwindow")
        menu.addItem(.separator())
        for section in [KairoSection.discover, .library, .schedule] {
            add(section.rawValue, #selector(navigateFromMenu(_:)), symbol: section.icon, value: section.rawValue)
        }
        menu.addItem(.separator())
        add("Settings…", #selector(settingsFromMenu), symbol: "gearshape")
        add("Quit Cairo", #selector(quitFromMenu), symbol: "xmark.circle")
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.minY), in: button)
    }
    @objc private func showFromMenu() { show() }
    @objc private func navigateFromMenu(_ sender: NSMenuItem) {
        guard let value = sender.representedObject as? String, let section = KairoSection(rawValue: value) else { return }
        destination = Destination(section: section, settings: false)
        show()
    }
    @objc private func settingsFromMenu() {
        destination = Destination(section: nil, settings: true)
        show()
    }
    @objc private func quitFromMenu() { NSApp.terminate(nil) }
    func show() {
        if Store.isDesignDemo { openMain?(); window?.makeKeyAndOrderFront(nil); return }
        guard let button = statusItem?.button, let popover else { return }
        NSApp.activate(ignoringOtherApps: true)
        if !popover.isShown {
            if let screen = button.window?.screen {
                let visible = screen.visibleFrame
                popover.contentSize = NSSize(width: min(max(920, preferredMenuSize.width), visible.width - 30),
                                             height: min(max(650, preferredMenuSize.height), visible.height - 30))
            }
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
    }
    var menuSize: NSSize { popover?.contentSize ?? preferredMenuSize }
    func resizeMenu(to size: NSSize) {
        guard let popover, popover.isShown else { return }
        let visible = statusItem?.button?.window?.screen?.visibleFrame ?? NSScreen.main?.visibleFrame
        let limitWidth = max(920, (visible?.width ?? 1600) - 30)
        let limitHeight = max(650, (visible?.height ?? 1000) - 30)
        let next = NSSize(width: min(max(920, size.width), limitWidth),
                          height: min(max(650, size.height), limitHeight))
        popover.contentSize = next
        preferredMenuSize = next
    }
    func saveMenuSize() {
        UserDefaults.standard.set(preferredMenuSize.width, forKey: "window.menuWidth")
        UserDefaults.standard.set(preferredMenuSize.height, forKey: "window.menuHeight")
    }
    func closeToMenu() {
        popover?.performClose(nil)
        if !Store.isDesignDemo && !(UserDefaults.standard.object(forKey: "window.keepRunning") as? Bool ?? true) {
            NSApp.terminate(nil)
        }
    }
    func setExperimental(_ enabled: Bool, store: Store, look: Appearance) {
        if enabled { show() }
    }
    func detachPlayer() {
        guard detachedWindow == nil, let store, let look, let item = store.playerItem else { return }
        let content = NativePlayer(item: item)
            .environmentObject(store).environmentObject(look).environmentObject(self)
            .preferredColorScheme(look.style.scheme).tint(look.style.accent)
            .padding(12)
        let panel = NSWindow(contentViewController: NSHostingController(rootView: content))
        panel.title = "Cairo Player"
        panel.styleMask = [.titled, .closable, .resizable, .miniaturizable]
        panel.setContentSize(NSSize(width: 960, height: 620))
        panel.isReleasedWhenClosed = false
        panel.delegate = self
        detachedWindow = panel
        playerDetached = true
        closePopoverWithoutQuitting()
        panel.center()
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }
    private func closePopoverWithoutQuitting() { popover?.performClose(nil) }
    func closeDetached() { detachedWindow?.close() }
    func windowWillClose(_ notification: Notification) {
        if let closing = notification.object as? NSWindow, closing === detachedWindow {
            detachedWindow = nil
            playerDetached = false
            store?.playerItem = nil
        }
    }
}

struct WindowReader: NSViewRepresentable {
    let found: (NSWindow) -> Void
    final class Reader: NSView {
        var found: ((NSWindow) -> Void)?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window { DispatchQueue.main.async { [weak self, weak window] in if let window { self?.found?(window) } } }
        }
    }
    func makeNSView(context: Context) -> Reader { let view = Reader(); view.found = found; return view }
    func updateNSView(_ view: Reader, context: Context) { view.found = found }
}

struct MainWindowRoot: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var look: Appearance
    @EnvironmentObject var mode: WindowMode
    @Environment(\.openWindow) private var openWindow
    var body: some View {
        MainView()
            .background(WindowReader { window in
                mode.register(window)
                if Store.isDesignDemo, let output = ProcessInfo.processInfo.environment["CAIRO_DEMO_CAPTURE"] {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
                        guard let view = window.contentView,
                              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
                        view.cacheDisplay(in: view.bounds, to: rep)
                        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: output))
                        store.settings = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                            guard let view = window.contentView,
                                  let settings = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
                            view.cacheDisplay(in: view.bounds, to: settings)
                            let path = URL(fileURLWithPath: output).deletingLastPathComponent().appendingPathComponent("Settings.png")
                            try? settings.representation(using: .png, properties: [:])?.write(to: path)
                        }
                    }
                }
            })
            .onAppear {
                mode.openMain = { openWindow(id: "main") }
                mode.configure(store: store, look: look)
            }
    }
}
