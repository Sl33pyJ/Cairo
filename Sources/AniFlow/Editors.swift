import SwiftUI
import AppKit
import ServiceManagement

struct SeriesEditor: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var look: Appearance
    var accent: Color { look.style.accent }
    @Environment(\.dismiss) var dismiss
    var existing: Series?
    @State private var draft = Series(title: "", query: "")
    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack { Image(systemName: "sparkles").foregroundStyle(accent); Text(existing == nil ? "Follow something good." : "Fine-tune your show.").font(.title2.bold()) }
            Form {
                TextField("Anime name", text: $draft.title)
                TextField("Release search name", text: $draft.query)
                Text("Use the release’s exact anime title. Include the season in the search name when needed.").font(.caption).foregroundStyle(.secondary)
                Stepper("Start from episode \(draft.nextEpisode)", value: $draft.nextEpisode, in: 1...9999)
                Stepper("Already watched: \(draft.watched)", value: $draft.watched, in: 0...9999)
                Picker("Quality", selection: $draft.quality) { Text("1080p").tag("1080p"); Text("720p").tag("720p"); Text("2160p").tag("2160p"); Text("Any").tag("") }
                TextField("Release group (optional)", text: $draft.group)
                Text("For example: SubsPlease. Enter without square brackets.").font(.caption).foregroundStyle(.secondary)
                TextField("MyAnimeList anime ID", text: $draft.malID)
                Picker("Your watch status", selection: Binding(get: { draft.watchStatus ?? "watching" }, set: { draft.watchStatus = $0 })) {
                    Text("Watching").tag("watching")
                    Text("Completed").tag("completed")
                    Text("On hold").tag("onHold")
                }
                Text("The number in myanimelist.net/anime/NUMBER/title. Check the season matches. Leave blank for local tracking.").font(.caption).foregroundStyle(.secondary)
                SettingToggle("Automatically download new episodes", isOn: $draft.automatic)
                Toggle("Check for new releases", isOn: Binding(get: { draft.notifyReleases != false }, set: { draft.notifyReleases = $0 }))
            }.formStyle(.grouped).scrollContentBackground(.hidden)
            HStack { Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction); Spacer(); Button(existing == nil ? "Follow anime" : "Save changes") {
                draft.title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
                draft.query = draft.query.trimmingCharacters(in: .whitespacesAndNewlines)
                if draft.query.isEmpty { draft.query = draft.title }
                draft.group = draft.group.trimmingCharacters(in: CharacterSet(charactersIn: "[] "))
                draft.malID = draft.malID.trimmingCharacters(in: .whitespacesAndNewlines)
                if draft.malID != existing?.malID { draft.airingStatus = nil; draft.airingCheckedAt = nil }
                if draft.watchStatus == "completed" || draft.watchStatus == "onHold" { draft.automatic = false }
                if existing == nil { store.add(draft) } else { store.update(draft) }
                dismiss()
            }.buttonStyle(GlowButtonStyle(prominent: true)).keyboardShortcut(.defaultAction).disabled(draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) }
        }.padding(26).frame(width: 560, height: 660).background { LibraryBackdrop() }.preferredColorScheme(look.style.scheme).tint(accent)
        .onAppear { if let existing { draft = existing } }
    }
}
enum SettingsPage: String, CaseIterable, Identifiable {
    case style = "Appearance", motion = "Motion", storage = "Storage", library = "Library", connections = "Advanced", activity = "Activity", window = "Window", about = "About"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .style: "circle.lefthalf.filled"
        case .motion: "waveform.path"
        case .storage: "internaldrive"
        case .library: "books.vertical"
        case .connections: "point.3.connected.trianglepath.dotted"
        case .activity: "bell.badge"
        case .window: "macwindow"
        case .about: "info.circle"
        }
    }
    var subtitle: String {
        switch self {
        case .style: "Color, surfaces and visual character."
        case .motion: "Transitions, feedback and energy use."
        case .storage: "Manage generated artwork and reduce memory use."
        case .library: "Folders, organization and playback."
        case .connections: "Optional integrations, transfers and credentials."
        case .activity: "Release checks and notifications."
        case .window: "Window, sidebar and menu bar behavior."
        case .about: "Version, updates and project information."
        }
    }
}
struct SettingsGroup<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content
    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title; self.content = content()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(title).font(.system(size: 15, weight: .semibold))
                Spacer()
                SettingInfo(title, SettingsHelp.sections[title])
            }
            content
        }.frame(maxWidth: .infinity, alignment: .leading)
            .padding(18).librarySurface(radius: CairoDesign.Radius.settings)
            .buttonStyle(GlowButtonStyle())
            .toggleStyle(SettingsSwitchStyle())
    }
}
struct SettingsView: View {
    @AppStorage("window.dockVisible") private var dockVisible = true
    var onClose: (() -> Void)? = nil
    var artworkURL: String? = nil
    var startInStorage = false
    var startPage: SettingsPage = .style
    var embeddedInToast = false
    var embeddedWidth: CGFloat? = nil
    var embeddedHeight: CGFloat? = nil
    @EnvironmentObject var mode: WindowMode
    @EnvironmentObject var store: Store
    @EnvironmentObject var look: Appearance
    var accent: Color { look.style.accent }
    @Environment(\.dismiss) var dismiss
    @State private var password = ""
    @State private var callback = ""
    @State private var initialPassword = ""
    @State private var status = ""
    @AppStorage("window.dockLabels") private var sidebarExpanded = false
    @AppStorage("window.recentLibrary") private var recentLibrary = true
    @AppStorage("comments.hideUnwatched") private var hideUnwatched = true
    @AppStorage("appearance.titleLogos") private var titleLogos = true
    @AppStorage("library.grid.density") private var density = "Comfortable"
    @AppStorage("library.grid.status") private var libraryStatus = "All"
    @AppStorage("library.grid.sort") private var librarySort = "Title"
    @ObservedObject private var updates = AppUpdates.shared
    @State private var githubToken = ""
    @State private var localCredentials = Vault.usesLocalStorage
    @State private var showTransfers = false
    @State private var page: SettingsPage = .style
    var body: some View {
        VStack(spacing: 0) {
            if !embeddedInToast { HStack(spacing: 12) {
                KairoMark(color: accent).frame(width: 36, height: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Settings").font(.system(size: 21, weight: .semibold)).tracking(-0.6)
                    Text("Cairo preferences").font(.system(size: 11)).foregroundStyle(look.style.muted)
                }
                Spacer()
                Button("Done") {
                    do {
                        if password != initialPassword { try Vault.set("qbit-password", password) }
                        store.save(); close()
                    } catch { status = error.localizedDescription }
                }.buttonStyle(GlowButtonStyle(prominent: true)).keyboardShortcut(.defaultAction)
            }.padding(20)
            Rectangle().fill(look.style.foreground.opacity(0.09)).frame(height: 1) }
            HStack(alignment: .top, spacing: 0) {
                if !embeddedInToast { VStack(alignment: .leading, spacing: 5) {
                    ForEach(SettingsPage.allCases) { item in
                        Button {
                            page = item
                        } label: {
                            SelectionRow(title: item.rawValue, icon: item.icon, selected: page == item)
                        }.buttonStyle(.plain)
                    }
                    Spacer()
                    Text("Changes save locally").font(.system(size: 10)).foregroundStyle(look.style.muted).padding(10)
                }.padding(12).frame(width: 175).frame(maxHeight: .infinity, alignment: .top) }
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Text(page.rawValue).font(CairoDesign.TypeStyle.title).tracking(-0.9)
                        Text(page.subtitle).font(.system(size: 13)).foregroundStyle(look.style.muted)
                        switch page {
                        case .style, .motion:
                            AppearancePanel(embeddedPage: page == .style ? "Style" : "Motion")
                            Button("Reset appearance") {
                                look.dockLayout = .bottom; look.theme = .cinema; look.glass = true; look.clearWindow = false; look.bloom = true; look.resetMotion()
                                look.grain = true; look.opacity = 0.86; look.cardSurfaces = true; look.glowStrength = 0.65
                            }.buttonStyle(GlowButtonStyle())
                        case .storage:
                            CacheSettings()
                        case .library:
                            SettingsGroup("Library view") {
                                SettingToggle("Title logos", isOn: $titleLogos)
                                SettingToggle("Hide unwatched episode comments", isOn: $hideUnwatched)
                                SettingPicker("Poster density", selection: $density) {
                                    ForEach(["Compact", "Comfortable", "Large"], id: \.self) { Text($0).tag($0) }
                                }.pickerStyle(.segmented)
                                SettingPicker("Status filter", selection: $libraryStatus) {
                                    ForEach(["All", "Watching", "Completed", "On hold", "Currently airing", "Upcoming", "Finished airing"], id: \.self) { Text($0).tag($0) }
                                }
                                SettingPicker("Sort order", selection: $librarySort) {
                                    ForEach(["Title", "Recently watched", "New releases"], id: \.self) { Text($0).tag($0) }
                                }
                            }
                    SettingsGroup("Download destination") {
                        Text(store.library.preferences.destination).font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
                        Button("Choose folder…") { store.chooseFolder() }
                        Text("Each anime gets its own folder. The drive must be mounted.").font(.caption).foregroundStyle(.secondary)
                    }
                    SettingsGroup("IINA playback tracking") {
                        Text("Cairo tracks files launched from the app. To track an independently opened IINA session, enable Advanced settings in IINA and set the mpv option input-ipc-server to the path copied below. Restart playback after changing the option. Link the video to its episode in Cairo first.")
                            .font(.caption).foregroundStyle(.secondary)
                        Button("Copy IINA socket path") { store.copyIINASocketPath(); status = "Socket path copied to clipboard." }
                    }
                    SettingsGroup("Library organization") {
                        Text("Sort existing episodes into show and season folders, with clean episode names. Files managed by qBittorrent are skipped to preserve its paths. An undo manifest is saved before moving files.").font(.caption).foregroundStyle(.secondary)
                        Button("Organize existing episodes") { Task { await store.organizeLibrary() } }.disabled(store.busy)
                    }

                        case .connections:
                    SettingsGroup("Credential storage") {
                        Toggle("Remember credentials on this Mac", isOn: Binding(
                            get: { localCredentials },
                            set: { enabled in
                                do {
                                    try Vault.setLocalStorage(enabled)
                                    localCredentials = enabled
                                    password = Vault.get("qbit-password"); initialPassword = password
                                    githubToken = Vault.get("github-release-read")
                                    status = enabled ? "Local credential storage enabled." : "Credentials moved back to Keychain."
                                } catch { status = error.localizedDescription }
                            }))
                        Text("Optional local storage encrypts credentials in a private folder with a key stored on this Mac. Other processes running as your user may access that key. Keychain offers stronger protection. Existing Keychain entries are retained.")
                            .font(.caption).foregroundStyle(look.style.muted)
                        Button("Unlock saved Keychain credentials") {
                            do {
                                try Vault.unlockKeychain()
                                password = Vault.get("qbit-password"); initialPassword = password
                                githubToken = Vault.get("github-release-read")
                                status = "Keychain credentials unlocked for this session."
                            } catch { status = error.localizedDescription }
                        }.disabled(localCredentials)
                        Text("Background checks never ask for your login password. Unlock once here if saved Keychain credentials are unavailable.")
                            .font(.caption).foregroundStyle(look.style.muted)
                    }
                    SettingsGroup("MyAnimeList · sync only after you mark watched") {
                        Text("Create a MAL API application with app type Other and redirect URL aniflow://oauth. Paste its client ID here, then connect. Credentials are stored in macOS Keychain.").font(.caption).foregroundStyle(.secondary)
                        Link("Open MAL API configuration", destination: URL(string: "https://myanimelist.net/apiconfig")!)
                        TextField("MAL client ID", text: $store.library.preferences.clientID)
                        HStack {
                            Button("Connect MyAnimeList") { store.authorizeMAL() }
                            Text(Vault.cached("mal-access").isEmpty ? "Not connected" : "Connected").font(.caption).foregroundStyle(.secondary)
                        }
                        Text("If the browser doesn’t return to AniFlow, paste the complete redirect URL below.").font(.caption).foregroundStyle(.secondary)
                        TextField("aniflow://oauth?code=…&state=…", text: $callback)
                        Button("Finish connection") { if let url = URL(string: callback) { Task { await store.callback(url) } } }.disabled(callback.isEmpty)
                    }

                    DisclosureGroup("Torrent and transfer options") {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Other torrent apps can open magnet links through the system default handler. Select the destination in that app and link completed files in Cairo.")
                                .font(.caption).foregroundStyle(.secondary)
                    SettingsGroup("Transfers") {
                        Text("Optional transfer tools for files you are authorized to use.").font(.caption).foregroundStyle(look.style.muted)
                        Button("View transfers…") { showTransfers = true }
                    }
                    SettingsGroup("qBittorrent") {
                        Text("In qBittorrent → Settings → Web UI, enable the Web User Interface. Use its address and credentials below.").font(.caption).foregroundStyle(.secondary)
                        HStack {
                            Button("Open qBittorrent") {
                                if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "org.qbittorrent.qBittorrent") { NSWorkspace.shared.open(app) }
                                else { status = "qBittorrent was not found in Applications." }
                            }
                            Button("Open Web UI") { if let url = URL(string: store.library.preferences.qbitURL) { NSWorkspace.shared.open(url) } }
                        }
                        TextField("Web UI URL", text: $store.library.preferences.qbitURL)
                        TextField("Username", text: $store.library.preferences.username)
                        SecureField("Web UI password", text: $password)
                        Button("Save credentials & test connection") {
                            do {
                                if password != initialPassword { try Vault.set("qbit-password", password); initialPassword = password }
                                store.save()
                                status = "Testing qBittorrent connection…"
                                Task {
                                    do {
                                        store.torrents = try await store.api.torrents(store.library.preferences)
                                        status = "Connected to qBittorrent · \(store.torrents.count) torrents"
                                        store.connectionIssue = nil
                                        if store.library.confirmQueuedManualDownloads(hashes: Set(store.torrents.map(\.hash))) { store.save() }
                                        store.message = status
                                    } catch { status = error.localizedDescription }
                                }
                            }
                            catch { status = error.localizedDescription }
                        }
                    }

                        }.padding(.top, 8)
                    }

                        case .about:
                            SettingsGroup("Cairo") {
                                Text("Cairo \(updates.version)").font(.title2.bold())
                                Text("Created by Sleepy Builds").foregroundStyle(look.style.muted)
                                HStack {
                                    Link("GitHub", destination: AppUpdates.repository)
                                    Link("Release notes", destination: AppUpdates.repository.appendingPathComponent("releases"))
                                    Link("Ko-fi", destination: URL(string: "https://ko-fi.com/sl33pyt0ast")!)
                                }
                            }
                            SettingsGroup("App updates") {
                                SettingToggle("Check automatically while Cairo is open", isOn: $updates.enabled)
                                SettingPicker("Check every", selection: $updates.intervalHours) {
                                    ForEach([1, 3, 6, 12, 24, 72, 168], id: \.self) { Text("\($0) hours").tag($0) }
                                }.disabled(!updates.enabled)
                                SettingToggle("Include preview releases", isOn: $updates.previews)
                                Button("Check for updates now") { Task { await updates.check() } }.disabled(updates.checking)
                                Text(updates.checking ? "Checking GitHub…" : updates.message).font(.caption).foregroundStyle(look.style.muted)
                                if let release = updates.available { Link("View release", destination: release.html_url) }
                                Text("Private releases require a fine-grained GitHub token with read-only Contents access to Cairo. The token stays in Keychain.").font(.caption).foregroundStyle(look.style.muted)
                                SecureField("GitHub read-only token", text: $githubToken)
                                Button("Save token") {
                                    do { try Vault.set("github-release-read", githubToken); status = "Token saved to Keychain." }
                                    catch { status = error.localizedDescription }
                                }
                            }
                        case .window:
                            SettingsGroup("Startup") {
                                Toggle("Launch Cairo at login", isOn: Binding(
                                    get: { updates.loginStatus == .enabled || updates.loginStatus == .requiresApproval },
                                    set: { value in
                                        do { try updates.setLogin(value) }
                                        catch { status = error.localizedDescription }
                                    }))
                                if updates.loginStatus == .requiresApproval {
                                    Text("Approve Cairo in System Settings → General → Login Items.").font(.caption)
                                    Button("Open Login Items settings") { SMAppService.openSystemSettingsLoginItems() }
                                }
                            }
                            SettingsGroup("Navigation") {
                                SettingToggle("Show navigation dock", isOn: $dockVisible)
                                SettingToggle("Show dock labels", isOn: $sidebarExpanded)
                                Text("The left rail and corner dock use icons with accessible labels.").font(.caption).foregroundStyle(.secondary)
                                SettingToggle("Show Continue Watching", isOn: $recentLibrary)
                            }
                    SettingsGroup("Window behavior") {
                        KeepRunningSetting()
                        MagneticControlsSetting()
                        Text("Cairo lives in the menu bar. Click its icon to open or close the panel. Right-click for Quit and settings.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                        case .activity:
                    SettingsGroup("Automation") {
                        Stepper("Check for releases every \(store.library.preferences.interval) minutes", value: $store.library.preferences.interval, in: 1...120)
                        Toggle("Notify me when an episode is available", isOn: Binding(get: { store.library.preferences.releaseNotifications == true }, set: { enabled in Task { await store.setReleaseNotifications(enabled) } }))
                        Button("Check for releases now") { Task { await store.checkReleases(force: true) } }.disabled(store.checkingReleases)
                        Text(store.checkingReleases ? "Checking releases…" : store.releaseCheckMessage).font(.caption).foregroundStyle(.secondary)
                        Text("Checks run while AniFlow is open and your Mac is awake. Notifications offer View releases or Not now. Downloads require your click unless auto-download is enabled for that show.").font(.caption).foregroundStyle(.secondary)
                    }
                        }
                        if !status.isEmpty {
                            Text(status).font(.caption).foregroundStyle(look.style.muted).textSelection(.enabled)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(22)
                    .id(page)
                }.scrollIndicators(.automatic)
            }
        }.frame(width: embeddedInToast ? (embeddedWidth ?? 620) : 780, height: embeddedInToast ? (embeddedHeight ?? 540) : 650).foregroundStyle(look.style.foreground)
            .background {
                if !embeddedInToast { SettingsGlass(artworkURL: artworkURL).clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous)) }
            }
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay { if !embeddedInToast { LiquidRim(radius: CairoDesign.Radius.window) } }
            .preferredColorScheme(look.style.scheme).tint(accent)
            .sheet(isPresented: $showTransfers) {
                VStack(alignment: .leading) {
                    HStack { Text("Transfers").font(.title2.bold()); Spacer(); Button("Done") { showTransfers = false } }
                    DownloadsView()
                }.padding(24).frame(width: 900, height: 560)
            }
            .onExitCommand { close() }
            .onAppear { page = startInStorage ? .storage : startPage }
            .onChange(of: startPage) { _, next in page = next }
            .task {
                let savedPassword = await Vault.getAsync("qbit-password")
                let savedToken = await Vault.getAsync("github-release-read")
                _ = await Vault.getAsync("mal-access")
                password = savedPassword; initialPassword = savedPassword; githubToken = savedToken
            }
    }
    private func close() {
        if let onClose { onClose() } else { dismiss() }
    }

}


private struct KeepRunningSetting: View {
    @AppStorage("window.keepRunning") private var keepRunning = true
    var body: some View {
        SettingToggle("Keep running when closing to menu bar", isOn: $keepRunning)
    }
}


private struct MagneticControlsSetting: View {
    @AppStorage("controls.magnetic") private var magnetic = true
    var body: some View {
        SettingToggle("Magnetic switches", isOn: $magnetic)
        Text("Switches snap with a spring and alignment feedback where supported.")
            .font(.caption).foregroundStyle(.secondary)
    }
}
