import SwiftUI
import AppKit

@MainActor final class Store: ObservableObject {
    @Published var library = Library()
    @Published var selected: UUID?
    @Published var releases: [Release] = []
    @Published var torrents: [Torrent] = []
    @Published var transferError: String?
    @Published var modifyingTransfers = false
    @Published var removeWhenComplete = Set(UserDefaults.standard.stringArray(forKey: "transfers.removeWhenComplete") ?? []) {
        didSet { UserDefaults.standard.set(removeWhenComplete.sorted(), forKey: "transfers.removeWhenComplete") }
    }
    @Published var releaseCheckMessage = "Release checks have not run yet."
    @Published var checkingReleases = false
    @Published var releaseNavigation: UUID?
    @Published var refreshingCatalog = false
    @Published var catalogMessage = "Airing status has not been refreshed."
    @Published var episodeInfo: [String: EpisodeInfo] = [:]
    @Published var episodeTitles: [String: String] = [:]
    @Published var catalogEpisodes: [String: [CatalogEpisode]] = [:]
    @Published var animeDetails: [String: AnimeDetails] = [:]
    var titleLoads: Set<String> = []
    var episodeLoads: [String: Task<EpisodeInfo, Error>] = [:]
    @Published var busy = false
    @Published var message = "Welcome. Add an anime to start following releases."
    @Published var error: String?
    @Published var lastCheck: Date?
    @Published var connectionIssue: String?
    @Published var preparingPlayback = false
    let playback = PlaybackSession()
    var inlineQueue: [PlayerItem] = []
    @Published var playerItem: PlayerItem?
    @Published var settings = false
    @Published var adding = false
    @Published var filter = ""
    let api = API()
    private var timer: Timer?
    private var playbackTimer: Timer?
    private var checking = false
    private var refreshingTransfers = false
    private var watchInFlight: Set<String> = []
    private var verifier = ""
    private var oauthState = ""
    private var lastAutoCheck = Date.distantPast
    private var lastReleaseCheck = Date.distantPast
    private var lastCatalogAttempt = Date.distantPast
    private let file: URL
    nonisolated static var isDesignDemo: Bool { ProcessInfo.processInfo.arguments.contains("--design-demo") }
    init() {
        if Self.isDesignDemo {
            file = FileManager.default.temporaryDirectory.appendingPathComponent("cairo-design-demo.json")
            let art = ProcessInfo.processInfo.environment["CAIRO_DEMO_ART"].map { URL(fileURLWithPath: $0).absoluteString }
            var series = Series(title: "Afterlight Station", query: "Afterlight Station")
            series.artworkURL = art; series.bannerURL = art; series.totalEpisodes = 12
            if ProcessInfo.processInfo.arguments.contains("--demo-showcase") {
                series.malID = "999999"
                series.watchStatus = "watching"
                let names = ["The Last Train", "A Signal in the Rain", "City of Glass", "Night Platform", "The Observatory", "Distant Lights"]
                let video = ProcessInfo.processInfo.environment["CAIRO_DEMO_VIDEO"]
                for (index, name) in names.enumerated() {
                    let number = index + 1
                    let info = EpisodeInfo(title: name, synopsis: "A station keeper follows a mysterious signal through the sleeping city, uncovering a new clue along the way.", aired: nil, duration: 24)
                    episodeInfo["999999:\(number)"] = info
                    episodeTitles["999999:\(number)"] = name
                    if let video { series.downloads.append(Episode(number: number, title: name, hash: "local:demo-\(number)", localPath: video)) }
                }
                var details = AnimeDetails()
                details.title = series.title
                details.synopsis = "In a city where the last train never arrives, a young station keeper discovers a signal that could connect two distant worlds."
                details.type = "TV"
                details.status = "Currently Airing"
                details.episodes = 12
                details.duration = "24 min"
                details.season = "Winter"
                details.year = 2027
                details.genres = ["Adventure", "Mystery", "Sci-Fi"].map { AnimeDetails.Named(name: $0) }
                details.studios = [AnimeDetails.Named(name: "Fictional Studio")]
                details.score = 8.4
                animeDetails[series.malID] = details
            }
            library.series = [series]; selected = series.id
            return
        }
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("AniFlow")
        file = folder.appendingPathComponent("library.json")
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: file.path) { library = try JSONDecoder().decode(Library.self, from: Data(contentsOf: file)) }
        } catch { self.error = "Could not load your library: \(error.localizedDescription)" }
        selected = library.series.first?.id
        if !library.series.isEmpty { message = "\(library.series.count) shows loaded · watched progress saved locally." }
        ReleaseNotifications.shared.configure()
        ReleaseNotifications.shared.openSeries = { [weak self] id in self?.releaseNavigation = id }
        playbackTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in Task { @MainActor in await self?.pollPlayback() } }
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in Task { @MainActor in await self?.pollTransferStatus(); await self?.checkReleases(); await self?.tick(); await self?.refreshCatalogStatuses() } }
        Task { await refreshCatalogStatuses() }
        Task {
            if library.preferences.releaseNotifications == nil {
                await setReleaseNotifications(true)
            }
            await checkReleases()
        }
    }
    func refreshCatalogStatuses(force: Bool = false) async {
        guard !refreshingCatalog, force || Date().timeIntervalSince(lastCatalogAttempt) >= 6 * 3600 else { return }
        refreshingCatalog = true
        lastCatalogAttempt = Date()
        defer { refreshingCatalog = false }
        let pending = library.series.filter {
            Int($0.malID) != nil && (force || Date().timeIntervalSince($0.airingCheckedAt ?? .distantPast) >= 24 * 3600)
        }
        var updated = 0, failed = 0
        for series in pending {
            do {
                let status: String
                do { status = try await api.catalogStatus(series.malID) }
                catch {
                    guard let id = Int(series.malID) else { throw error }
                    var details = try await fallbackAnimeDetails(malID: id)
                    details.source = "AniList"
                    animeDetails[series.malID] = details
                    switch details.status?.lowercased() {
                    case "releasing": status = "airing"
                    case "finished": status = "finished"
                    case "not yet released": status = "upcoming"
                    default: status = "unknown"
                    }
                }
                if let i = library.series.firstIndex(where: { $0.id == series.id && $0.malID == series.malID }) {
                    library.series[i].airingStatus = status
                    library.series[i].airingCheckedAt = Date()
                    save(); updated += 1
                }
            } catch { failed += 1 }
            if Task.isCancelled { break }
            try? await Task.sleep(nanoseconds: 1_600_000_000)
        }
        catalogMessage = "Updated \(updated) airing statuses" + (failed > 0 ? " · \(failed) unavailable" : "") + "."
    }
    var current: Series? { library.series.first { $0.id == selected } }
    func save() {
        guard !Self.isDesignDemo else { return }
        do { try JSONEncoder().encode(library).write(to: file, options: .atomic) }
        catch { self.error = "Could not save your library: \(error.localizedDescription)" }
    }
    func update(_ series: Series) {
        guard let i = library.series.firstIndex(where: { $0.id == series.id }) else { return }
        library.series[i] = series; releases = []; save()
    }
    func add(_ series: Series) { library.series.append(series); selected = series.id; releases = []; save() }
    func refresh() async {
        guard !busy, !checking, let series = current else { return }
        busy = true; defer { busy = false }
        releases = []
        do {
            let found = try await api.feed(series)
            if current?.id == series.id, current?.nextEpisode == series.nextEpisode { releases = found }
            message = found.isEmpty ? "No matching release yet. We’ll keep looking." : "\(found.count) matching releases for episode \(series.nextEpisode)."
            lastCheck = Date()
        } catch { self.error = error.localizedDescription }
    }
    func openTransfer(_ release: Release, series: Series) {
        guard let url = URL(string: release.link), ["magnet", "https", "http"].contains(url.scheme?.lowercased() ?? "") else {
            error = "This release has no usable transfer link."; return
        }
        guard NSWorkspace.shared.open(url) else {
            error = "No application is registered for this transfer link."; return
        }
        if library.recordManualHandoff(release, seriesID: series.id, episode: series.nextEpisode) { save() }
        message = "Choose the destination in your torrent app, then link the completed video in Cairo."
    }
    func download(_ release: Release, series: Series) async {
        guard !busy, !checking else { return }; busy = true; defer { busy = false }
        do { try await queue(release, series: series); releases = []; message = "Episode \(series.nextEpisode) sent to qBittorrent." }
        catch { self.error = error.localizedDescription }
    }
    private func queue(_ release: Release, series: Series) async throws {
        guard let current = library.series.first(where: { $0.id == series.id }), current.nextEpisode == series.nextEpisode else { throw AppError.message("This episode is already queued. Refresh its status.") }
        var replacingMissingTransfer = false
        if let existing = current.downloads.first(where: { $0.number == series.nextEpisode }), existing.manualHandoff != true {
            if videoURL(existing) != nil { throw AppError.message("This episode is already available locally.") }
            let active = try await api.torrents(library.preferences)
            torrents = active
            if active.contains(where: { $0.hash.caseInsensitiveCompare(existing.hash) == .orderedSame }) {
                throw AppError.message("This episode is already in qBittorrent. Check its transfer status in Downloads.")
            }
            replacingMissingTransfer = true
        }
        try await api.add(release, series: current, prefs: library.preferences)
        if replacingMissingTransfer {
            _ = library.replaceMissingDownload(release, seriesID: series.id, episode: series.nextEpisode)
        } else {
            _ = library.confirmAcceptedDownload(release, seriesID: series.id, episode: series.nextEpisode)
        }
        save()
        await refreshTorrents(silent: true)
    }
    func pollTransferStatus() async {
        guard !removeWhenComplete.isEmpty || library.series.contains(where: { $0.downloads.contains(where: { !$0.hash.hasPrefix("local:") && $0.localPath == nil }) }) else { return }
        await refreshTorrents(silent: true)
    }
    func refreshTorrents(silent: Bool = false) async {
        guard !refreshingTransfers, !modifyingTransfers else { return }
        refreshingTransfers = true; defer { refreshingTransfers = false }
        do {
            torrents = try await api.torrents(library.preferences)
            if library.confirmQueuedManualDownloads(hashes: Set(torrents.map(\.hash))) { save() }
            for series in library.series {
                for episode in series.downloads where episode.localPath == nil && !episode.hash.hasPrefix("local:") {
                    guard let torrent = torrents.first(where: { $0.hash.lowercased() == episode.hash.lowercased() }), torrent.progress >= 1 else { continue }
                    if let path = try await api.organizeCompletedEpisode(episode, series: series, torrent: torrent, prefs: library.preferences),
                       let i = library.series.firstIndex(where: { $0.id == series.id }), let e = library.series[i].downloads.firstIndex(where: { $0.number == episode.number }) {
                        library.series[i].downloads[e].localPath = path
                        library.series[i].localFolder = URL(fileURLWithPath: path).deletingLastPathComponent().path
                        save()
                    }
                }
            }
            let present = Set(torrents.map(\.hash))
            if !removeWhenComplete.isSubset(of: present) { removeWhenComplete.formIntersection(present) }
            let ready = torrents.filter { torrent in
                removeWhenComplete.contains(torrent.hash) && torrent.progress >= 1
                    && !torrent.state.hasPrefix("checking") && torrent.state != "moving"
                    && !library.series.contains { series in
                        series.downloads.contains { $0.hash.lowercased() == torrent.hash.lowercased() && $0.localPath == nil }
                    }
            }
            if !ready.isEmpty {
                try await api.changeTransfers(.remove, hashes: ready.map(\.hash), prefs: library.preferences)
                let removed = Set(ready.map(\.hash))
                removeWhenComplete.subtract(removed)
                torrents.removeAll { removed.contains($0.hash) }
            }
            connectionIssue = nil
            transferError = nil
            if !silent { message = "qBittorrent connected · \(torrents.count) torrents" }
        } catch {
            transferError = error.localizedDescription
            if silent { message = error.localizedDescription } else { self.error = error.localizedDescription }
        }
    }
    func tick(force: Bool = false) async {
        guard !busy, !checking else { return }
        let followed = library.series.filter(\.automatic)
        guard !followed.isEmpty, force || Date().timeIntervalSince(lastAutoCheck) >= Double(max(1, library.preferences.interval) * 60) else { return }
        checking = true; defer { checking = false }
        lastAutoCheck = Date()
        do { try await api.login(library.preferences) }
        catch {
            connectionIssue = error.localizedDescription
            message = "Automatic downloads are waiting for connection setup. Manual downloads are ready."
            return
        }
        connectionIssue = nil
        for series in followed {
            do {
                if let release = try await api.feed(series).first { try await queue(release, series: series); message = "Auto-download: \(series.title), episode \(series.nextEpisode)" }
            } catch { message = "\(series.title): \(error.localizedDescription)" }
        }
        lastCheck = Date()
        do {
            torrents = try await api.torrents(library.preferences)
            if library.confirmQueuedManualDownloads(hashes: Set(torrents.map(\.hash))) { save() }
        } catch { message = error.localizedDescription }
    }
    func setReleaseNotifications(_ enabled: Bool) async {
        guard enabled else { library.preferences.releaseNotifications = false; save(); return }
        do {
            let allowed = try await ReleaseNotifications.shared.authorize()
            library.preferences.releaseNotifications = allowed
            save()
            if !allowed { releaseCheckMessage = "Notifications are disabled in macOS System Settings." }
            if allowed { await checkReleases(force: true) }
        } catch { releaseCheckMessage = error.localizedDescription }
    }
    func checkReleases(force: Bool = false) async {
        guard !checkingReleases, force || Date().timeIntervalSince(lastReleaseCheck) >= Double(max(1, library.preferences.interval) * 60) else { return }
        let followed = library.series.filter { $0.notifyReleases != false && $0.watchStatus != "completed" && $0.watchStatus != "onHold" }
        checkingReleases = true
        lastReleaseCheck = Date()
        defer { checkingReleases = false }
        var failures = 0
        var available = 0
        for series in followed {
            do {
                let found = try await api.feed(series)
                guard let i = library.series.firstIndex(where: { $0.id == series.id }),
                      library.series[i].nextEpisode == series.nextEpisode else { continue }
                library.series[i].availableEpisode = found.isEmpty ? nil : series.nextEpisode
                if !found.isEmpty {
                    available += 1
                    if library.preferences.releaseNotifications == true && library.series[i].lastNotifiedEpisode != series.nextEpisode {
                        try await ReleaseNotifications.shared.send(series: series)
                        library.series[i].lastNotifiedEpisode = series.nextEpisode
                    }
                }
                save()
            } catch { failures += 1 }
            if Task.isCancelled { break }
            try? await Task.sleep(nanoseconds: 1_500_000_000)
        }
        releaseCheckMessage = "Checked \(followed.count) shows · \(available) available" + (failures > 0 ? " · \(failures) checks failed" : "") + " · " + Date().formatted(date: .omitted, time: .shortened)
    }
    func markWatched(_ episode: Episode, series: Series) async {
        let key = "\(series.id)-\(episode.number)"
        guard !watchInFlight.contains(key) else { return }
        watchInFlight.insert(key); defer { watchInFlight.remove(key) }
        guard library.confirmWatched(seriesID: series.id, episode: episode.number),
              let i = library.series.firstIndex(where: { $0.id == series.id }) else { return }
        // Persist the user's confirmation before attempting network sync; failed sync remains retryable.
        save()
        do {
            try await api.markMAL(library.series[i], episode: episode.number, prefs: library.preferences)
            if let index = library.series.firstIndex(where: { $0.id == series.id }), let epIndex = library.series[index].downloads.firstIndex(where: { $0.number == episode.number }) {
                library.series[index].downloads[epIndex].malSynced = true; save()
            }
            message = "Episode \(episode.number) marked watched on MyAnimeList."
        } catch { self.error = "Saved as watched locally. MAL sync pending: \(error.localizedDescription)" }
    }
    func authorizeMAL() {
        guard !library.preferences.clientID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { error = "Enter your MAL API client ID first."; return }
        verifier = UUID().uuidString.replacingOccurrences(of: "-", with: "") + UUID().uuidString.replacingOccurrences(of: "-", with: "")
        oauthState = UUID().uuidString
        var url = URLComponents(string: "https://myanimelist.net/v1/oauth2/authorize")!
        url.queryItems = ["response_type": "code", "client_id": library.preferences.clientID, "redirect_uri": library.preferences.redirectURI, "code_challenge": verifier, "code_challenge_method": "plain", "state": oauthState].map { URLQueryItem(name: $0.key, value: $0.value) }
        save(); NSWorkspace.shared.open(url.url!)
    }
    func callback(_ url: URL) async {
        let parts = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let fields = Dictionary((parts?.queryItems ?? []).map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { first, _ in first })
        guard url.scheme == "aniflow", url.host == "oauth", !oauthState.isEmpty, fields["state"] == oauthState, let code = fields["code"], !verifier.isEmpty else { error = "MAL login could not be verified. Start Connect again."; return }
        let savedVerifier = verifier; verifier = ""; oauthState = ""
        do { try await api.malToken(["client_id": library.preferences.clientID, "code": code, "code_verifier": savedVerifier, "grant_type": "authorization_code", "redirect_uri": library.preferences.redirectURI]); message = "MyAnimeList connected."; settings = false }
        catch { self.error = error.localizedDescription }
    }
    func organizeLibrary() async {
        guard !busy, !checking else { return }
        busy = true; defer { busy = false }
        do {
            let live = try await api.torrents(library.preferences)
            let plan = try LibraryOrganizer.plan(library: library, protectedPaths: live.compactMap(\.content_path))
            let backups = file.deletingLastPathComponent().appendingPathComponent("OrganizationBackups")
            library = try LibraryOrganizer.apply(plan, library: library, libraryFile: file, backupRoot: backups)
            message = "Organized \(plan.moves.count) files · \(plan.skipped.count) skipped · undo manifest saved."
        } catch { self.error = error.localizedDescription }
    }
    func chooseFolder() {
        let panel = NSOpenPanel(); panel.canChooseDirectories = true; panel.canChooseFiles = false
        if panel.runModal() == .OK, let url = panel.url { library.preferences.destination = url.path; save() }
    }
}
