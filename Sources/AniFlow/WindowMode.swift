import SwiftUI
import AppKit
import QuartzCore

// The ordinary window remains alive while hidden, preserving its navigation and sheets.
@MainActor final class WindowMode: ObservableObject {
    @Published private(set) var experimental = !Store.isDesignDemo && (UserDefaults.standard.object(forKey: "window.showMenuIcon") as? Bool ?? true)
    private weak var window: NSWindow?
    private var statusItem: NSStatusItem?
    private var normalFrame: NSRect?
    private var animating = false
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
        if !UserDefaults.standard.bool(forKey: "window.fitted"), let screen = window.screen ?? NSScreen.main {
            window.setFrame(screen.visibleFrame, display: true)
            UserDefaults.standard.set(true, forKey: "window.fitted")
        }
    }
    func configure(store: Store, look: Appearance) {
        currentStore = store
        if experimental { installStatus() }
    }
    func setExperimental(_ enabled: Bool, store: Store, look: Appearance) {
        guard enabled != experimental else { return }
        currentStore = store
        experimental = enabled
        UserDefaults.standard.set(enabled, forKey: "window.showMenuIcon")
        if enabled { installStatus() }
        else {
            if let statusItem { NSStatusBar.system.removeStatusItem(statusItem) }
            statusItem = nil
            show()
        }
    }
    private var currentStore: Store?
    private func installStatus() {
        guard statusItem == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = KairoGlyph.statusImage()
        item.button?.target = self
        item.button?.action = #selector(statusClicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        item.button?.toolTip = "Cairo"
        statusItem = item
    }
    @objc private func statusClicked() {
        if NSApp.currentEvent?.type == .rightMouseUp, let button = statusItem?.button {
            let menu = NSMenu()
            func add(_ title: String, action: Selector, value: String? = nil, symbol: String? = nil) {
                let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
                item.target = self; item.representedObject = value
                if let symbol { item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
                menu.addItem(item)
            }
            add("Show Cairo", action: #selector(showFromMenu), symbol: "macwindow")
            menu.addItem(.separator())
            for section in [KairoSection.discover, .library, .schedule, .downloads] {
                add(section.rawValue, action: #selector(navigateFromMenu(_:)), value: section.rawValue, symbol: section.icon)
            }
            menu.addItem(.separator())
            add("Settings…", action: #selector(settingsFromMenu), symbol: "gearshape")
            add("Quit Cairo", action: #selector(quitFromMenu), symbol: "xmark.circle")
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.minY), in: button)
            return
        }
        guard !animating else { return }
        if let window, window.isVisible {
            hideWindow(window)
        } else { show() }
    }
    private var animateWindow: Bool {
        !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion && (currentStore != nil)
    }
    private func hideWindow(_ window: NSWindow) {
        guard animateWindow, !window.styleMask.contains(.fullScreen) else { window.orderOut(nil); return }
        animating = true
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.16
            window.animator().alphaValue = 0
        } completionHandler: {
            Task { @MainActor in
                window.orderOut(nil); window.alphaValue = 1; self.animating = false
            }
        }
    }
    @objc private func showFromMenu() { show() }
    @objc private func navigateFromMenu(_ sender: NSMenuItem) {
        guard let value = sender.representedObject as? String, let section = KairoSection(rawValue: value) else { return }
        destination = Destination(section: section, settings: false); show()
    }
    @objc private func settingsFromMenu() {
        destination = Destination(section: nil, settings: true); show()
    }
    @objc private func quitFromMenu() { NSApp.terminate(nil) }
    func show() {
        NSApp.activate(ignoringOtherApps: true)
        guard let window else { openMain?(); return }
        guard !animating else { return }
        if window.isVisible || !animateWindow || window.styleMask.contains(.fullScreen) {
            window.makeKeyAndOrderFront(nil); return
        }
        let target = window.frame
        normalFrame = target
        var start = target
        start.origin.y += target.height * 0.10
        window.setFrame(start, display: false)
        window.alphaValue = 0
        window.makeKeyAndOrderFront(nil)
        animating = true
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.30
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            window.animator().setFrame(target, display: true)
            window.animator().alphaValue = 1
        } completionHandler: {
            Task { @MainActor in self.animating = false }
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
