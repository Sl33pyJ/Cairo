import SwiftUI
import AppKit

// The ordinary window remains alive while hidden, preserving its navigation and sheets.
@MainActor final class WindowMode: ObservableObject {
    @Published private(set) var experimental = !Store.isDesignDemo && UserDefaults.standard.bool(forKey: "window.experimentalMenu")
    private weak var window: NSWindow?
    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    var openMain: (() -> Void)?
    struct Destination: Equatable {
        let id = UUID()
        let section: KairoSection?
        let settings: Bool
    }
    @Published var destination: Destination?

    func register(_ window: NSWindow) {
        self.window = window
        if Store.isDesignDemo { window.center(); return }
        if !experimental && !UserDefaults.standard.bool(forKey: "window.fitted") {
            if let screen = window.screen ?? NSScreen.main {
                window.setFrame(screen.visibleFrame, display: true)
                UserDefaults.standard.set(true, forKey: "window.fitted")
            }
        }
        if experimental {
            DispatchQueue.main.async { [weak self] in self?.window?.orderOut(nil) }
        }
    }
    func configure(store: Store, look: Appearance) {
        currentStore = store; currentLook = look
        if experimental { installStatus(store: store, look: look) }
    }
    func setExperimental(_ enabled: Bool, store: Store, look: Appearance) {
        guard enabled != experimental else { return }
        currentStore = store; currentLook = look
        experimental = enabled
        UserDefaults.standard.set(enabled, forKey: "window.experimentalMenu")
        if enabled {
            installStatus(store: store, look: look)
            window?.orderOut(nil)
        } else {
            popover?.performClose(nil)
            popover = nil
            if let statusItem { NSStatusBar.system.removeStatusItem(statusItem) }
            statusItem = nil
            NSApp.setActivationPolicy(.regular)
            show()
        }
    }
    private func installStatus(store: Store, look: Appearance) {
        guard statusItem == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = KairoGlyph.statusImage()
        item.button?.target = self
        item.button?.action = #selector(statusClicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        item.button?.toolTip = "Cairo"
        let panel = NSPopover()
        panel.behavior = .transient
        panel.animates = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        panel.contentSize = NSSize(width: 1050, height: 680)
        panel.contentViewController = NSHostingController(rootView:
            MainView(menuBarContent: true).environmentObject(store).environmentObject(look).environmentObject(self)
                .preferredColorScheme(look.style.scheme).tint(look.style.accent)
                .frame(width: 1050, height: 680)
        )
        statusItem = item; popover = panel
        NSApp.setActivationPolicy(.accessory)
    }
    @objc private func statusClicked() {
        guard NSApp.currentEvent?.type == .rightMouseUp, let button = statusItem?.button else {
            togglePopover(); return
        }
        let menu = NSMenu()
        func add(_ title: String, action: Selector, value: String? = nil, symbol: String? = nil) {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self; item.representedObject = value
            if let symbol { item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
            menu.addItem(item)
        }
        add("Open Cairo", action: #selector(openFromMenu), symbol: "macwindow")
        menu.addItem(.separator())
        for section in [KairoSection.discover, .library, .schedule, .downloads] {
            add(section.rawValue, action: #selector(navigateFromMenu(_:)), value: section.rawValue, symbol: section.icon)
        }
        menu.addItem(.separator())
        add("Settings…", action: #selector(settingsFromMenu), symbol: "gearshape")
        add("Use normal window", action: #selector(restoreWindow), symbol: "rectangle.on.rectangle")
        menu.addItem(.separator())
        add("Quit Cairo", action: #selector(quitFromMenu), symbol: "xmark.circle")
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.minY), in: button)
    }
    @objc private func openFromMenu() { if popover?.isShown != true { togglePopover() } }
    @objc private func navigateFromMenu(_ sender: NSMenuItem) {
        guard let value = sender.representedObject as? String, let section = KairoSection(rawValue: value) else { return }
        openFromMenu()
        destination = Destination(section: section, settings: false)
    }
    @objc private func settingsFromMenu() {
        openFromMenu()
        destination = Destination(section: nil, settings: true)
    }
    @objc private func quitFromMenu() { NSApp.terminate(nil) }
    private var currentStore: Store?
    private var currentLook: Appearance?
    @objc private func restoreWindow() {
        if let store = currentStore, let look = currentLook { setExperimental(false, store: store, look: look) }
    }
    @objc private func togglePopover() {
        guard let popover, let button = statusItem?.button else { return }
        if popover.isShown { popover.performClose(nil) }
        else { NSApp.activate(ignoringOtherApps: true); popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY) }
    }
    func show() {
        if experimental {
            if popover?.isShown != true { togglePopover() }
        } else {
            NSApp.activate(ignoringOtherApps: true)
            if let window, window.isVisible { window.makeKeyAndOrderFront(nil) }
            else if let window, !window.isMiniaturized { window.makeKeyAndOrderFront(nil) }
            else { openMain?() }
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
