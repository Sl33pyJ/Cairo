import SwiftUI

struct SettingInfo: View {
    let title: String
    let explanation: String
    @EnvironmentObject private var look: Appearance
    @State private var open = false
    init(_ title: String, _ explanation: String? = nil) {
        self.title = title
        self.explanation = explanation ?? SettingHelp.text[title] ?? "Controls \(title.lowercased()) in Cairo. Changes are saved locally."
    }
    var body: some View {
        Button { open.toggle() } label: {
            Image(systemName: "info.circle")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(look.style.muted)
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("About " + title)
        .accessibilityLabel("About " + title)
        .popover(isPresented: $open, arrowEdge: .trailing) {
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(.headline)
                Text(explanation).font(.callout).fixedSize(horizontal: false, vertical: true)
            }.padding(16).frame(width: 260)
        }
    }
}

struct SettingToggle: View {
    let title: String
    @Binding var isOn: Bool
    init(_ title: String, isOn: Binding<Bool>) {
        self.title = title; self._isOn = isOn
    }
    var body: some View {
        HStack(spacing: 8) {
            Text(title)
            Spacer()
            SettingInfo(title)
            Toggle(title, isOn: $isOn)
                .labelsHidden()
                .toggleStyle(MagneticSwitchStyle(compact: true))
                .accessibilityLabel(title)
        }
    }
}

struct SettingPicker<Selection: Hashable, Content: View>: View {
    let title: String
    @Binding var selection: Selection
    @ViewBuilder var content: Content
    init(_ title: String, selection: Binding<Selection>, @ViewBuilder content: () -> Content) {
        self.title = title; self._selection = selection; self.content = content()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) { Text(title); Spacer(); SettingInfo(title) }
            Picker(title, selection: $selection) { content }.labelsHidden()
        }
    }
}

enum SettingHelp {
    static let text: [String: String] = [
        "Animation refresh target": "Set the maximum update rate for ambient lighting. Native controls use the system refresh rate.",
        "Motion style": "Choose the intensity and duration of supported interface animations.",
        "Transition speed": "Adjust how quickly supported interface transitions finish.",
        "Battery saving": "Pause decorative motion automatically in Low Power Mode, or choose when to save energy.",
        "Brightness": "Filter imported palettes by their light or dark appearance.",
        "Surface style": "Choose individual glass cards or a shared surface for settings and content.",
        "Backdrop resolution": "Choose the resolution used to prepare blurred artwork backgrounds.",
        "Transparency level": "Adjust how much of the background shows through translucent surfaces.",
        "Artwork visibility": "Adjust the strength of the blurred series artwork behind the interface.",
        "Glow intensity": "Adjust the brightness of hover highlights.",
        "Title logos": "Show available title artwork on banners. Cairo uses text when a logo is unavailable.",
        "Hide unwatched episode comments": "Hide episode discussions until you mark the episode watched or choose Reveal comments. General discussions can still contain spoilers.",
        "Poster density": "Set the size and spacing of posters in the library.",
        "Status filter": "Choose which watch statuses appear in the library.",
        "Sort order": "Choose how library entries are ordered.",
        "Check every": "Set how often Cairo checks for app updates while running.",
        "Check automatically while Cairo is open": "Check the configured release feed periodically while Cairo is running.",
        "Include preview releases": "Include prerelease builds in update checks.",
        "Show dock labels": "Show text alongside the navigation icons.",
        "Show Continue Watching": "Show recently started episodes in the browsing page.",
        "Keep running when closing to menu bar": "Keep Cairo available in the menu bar when its window is closed.",
        "Magnetic switches": "Enable draggable switches with alignment feedback.",
        "Automatically download new episodes": "Allow configured automatic transfers when new episodes are found.",
        "Theme library": "Choose a saved palette for the entire interface, including backgrounds, text and accents.",
        "Custom colors": "Override individual palette colors. Reset a color to return to the selected theme.",
        "Menu bar icon": "Choose the outline shown in the macOS menu bar.",
        "Show navigation dock": "Show the floating navigation controls inside Cairo.",
        "Dock layout": "Choose where the floating navigation controls appear.",
        "System glass blur": "Use macOS materials for translucent surfaces. Reduce Transparency in macOS takes precedence.",
        "Series artwork backdrop": "Use softly blurred series artwork behind the settings panel when a series is open.",
        "Fine grain": "Add a subtle texture to surfaces. Turn it off for a simpler appearance.",
        "Text glow on hover": "Highlight controls as the pointer moves over them.",
        "Enable animations": "Allow interface motion. macOS Reduce Motion and battery-saving settings can pause it.",
        "Scroll feedback": "Subtly fade items at the edges of horizontal shelves while scrolling.",
        "Page transitions": "Animate ordinary page changes. Back and forward restore the previous page immediately.",
        "Sidebar and selection": "Animate changes to navigation selections.",
        "Button and hover feedback": "Animate pointer and button feedback.",
        "Ambient glass lighting": "Allow animated background lighting in Cinematic motion style.",
        "Animate menu bar icon": "Animate the selected menu bar icon while the chosen activities are active.",
        "During downloads": "Animate while Cairo is busy or a connected transfer is active.",
        "During playback": "Animate while the embedded player is playing.",
        "Launch Cairo at login": "Start Cairo in the menu bar when you sign in.",
        "Remember credentials on this Mac": "Store credentials locally using the option described below. Keychain offers stronger protection."
    ]
}

enum SettingsHelp {
    static let sections: [String: String] = [
        "Library view": "Adjust how your saved titles are displayed and sorted.",
        "Download destination": "Choose the folder used for new anime downloads. The drive must be mounted.",
        "IINA playback tracking": "Configure optional tracking for files opened independently in IINA.",
        "Library organization": "Organize local episodes into series and season folders. An undo manifest is saved first.",
        "Credential storage": "Choose how Cairo stores connection credentials. Keychain offers stronger protection.",
        "Transfers": "View optional connected transfer activity.",
        "qBittorrent": "Connect the optional qBittorrent Web UI using its URL and credentials.",
        "Cairo": "Find project information and support links.",
        "App updates": "Control checks for new Cairo releases.",
        "Startup": "Choose whether Cairo starts when you sign in.",
        "Navigation": "Choose how navigation and the menu bar behave.",
        "Window behavior": "Control what happens when the Cairo window closes.",
        "Automation": "Configure release checks and notifications."
    ]
}
