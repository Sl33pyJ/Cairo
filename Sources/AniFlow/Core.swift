import Foundation
import Security

struct Series: Codable, Identifiable, Equatable {
    var id = UUID()
    var title: String
    var query: String
    var nextEpisode: Int = 1
    var watched: Int = 0
    var group: String = ""
    var quality: String = "1080p"
    var malID: String = ""
    var automatic = false
    var downloads: [Episode] = []
    var watchStatus: String?
    var totalEpisodes: Int?
    var localFolder: String?
    var notifyReleases: Bool?
    var availableEpisode: Int?
    var lastNotifiedEpisode: Int?
    var airingStatus: String?
    var airingCheckedAt: Date?
    var artworkURL: String? = nil
    var bannerURL: String? = nil
}
struct Episode: Codable, Identifiable, Equatable {
    var id: Int { number }
    var number: Int
    var title: String
    var hash: String
    var watched = false
    var malSynced = false
    var localPath: String?
    var manualHandoff: Bool?
    var playback: PlaybackProgress? = nil
}
struct Preferences: Codable {
    var destination = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Movies/Anime").path
    var qbitURL = "http://localhost:8080"
    var username = "admin"
    var clientID = ""
    var redirectURI = "aniflow://oauth"
    var interval = 15
    var releaseNotifications: Bool?
}
struct Library: Codable { var series: [Series] = []; var preferences = Preferences() }
struct Release: Identifiable, Equatable {
    var id: String { hash }
    var title: String
    var link: String
    var hash: String
    var seeders: Int
    var leechers: Int? = nil
    var size: String? = nil
}
struct Torrent: Decodable, Identifiable {
    var id: String { hash }
    var hash: String
    var name: String
    var progress: Double
    var dlspeed: Int
    var state: String
    var content_path: String?
    var save_path: String?
    var total_size: Int64?
    var amount_left: Int64?
    var upspeed: Int?
    var num_seeds: Int?
    var num_leechs: Int?
}
enum AppError: LocalizedError {
    case message(String)
    var errorDescription: String? { if case .message(let value) = self { return value }; return nil }
}
enum EpisodeMatcher {
    static func matches(_ title: String, episode: Int, group: String, quality: String) -> Bool {
        guard episode > 0 else { return false }
        if !group.isEmpty && !title.localizedCaseInsensitiveContains("[\(group)]") { return false }
        if !quality.isEmpty && !title.localizedCaseInsensitiveContains(quality) { return false }
        // Explicit single-episode patterns only. Batches, ranges, and ambiguous titles are skipped.
        if title.range(of: #"(?i)\b(batch|complete)\b|\d\s*[-–~]\s*\d"#, options: .regularExpression) != nil { return false }
        let patterns = [#"(?i)\s-\s0*(\d{1,4})(?:v\d+)?(?=\s|\[|\(|$)"#, #"(?i)\bS\d{1,2}E0*(\d{1,4})(?:v\d+)?\b"#, #"(?i)\b(?:EP|Episode)\s*0*(\d{1,4})\b"#]
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern), let match = regex.firstMatch(in: title, range: NSRange(title.startIndex..., in: title)), let range = Range(match.range(at: 1), in: title) else { continue }
            return Int(title[range]) == episode
        }
        return false
    }
    static func folder(_ title: String) -> String {
        let value = title.components(separatedBy: CharacterSet(charactersIn: "/:\\").union(.controlCharacters)).joined(separator: "_").trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty || value == "." || value == ".." ? "Anime" : value
    }
}
final class FeedParser: NSObject, XMLParserDelegate {
    private var current = "", values: [String: String] = [:], inItem = false
    var releases: [Release] = []
    func parse(_ data: Data) throws -> [Release] {
        releases = []; current = ""; values = [:]; inItem = false
        let parser = XMLParser(data: data); parser.delegate = self
        parser.shouldResolveExternalEntities = false
        guard parser.parse() else { throw AppError.message("The release feed could not be read.") }
        return releases
    }
    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String]) {
        current = elementName
        if elementName == "item" { inItem = true; values = [:] }
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) { if inItem { values[current, default: ""] += string } }
    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) { if let string = String(data: CDATABlock, encoding: .utf8), inItem { values[current, default: ""] += string } }
    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        guard elementName == "item" else { return }; inItem = false
        let hash = values["nyaa:infoHash", default: ""].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard hash.count == 40, hash.allSatisfy({ $0.isHexDigit }), let title = values["title"] else { return }
        let leechers = values["nyaa:leechers"].flatMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) }.flatMap { $0 >= 0 ? $0 : nil }
        let size = values["nyaa:size"]?.trimmingCharacters(in: .whitespacesAndNewlines)
        let feedLink = values["link", default: ""].trimmingCharacters(in: .whitespacesAndNewlines)
        let url = URL(string: feedLink)
        let isTorrentLink = url?.scheme == "https" && url?.host == "nyaa.si" && (url?.path.hasPrefix("/download/") ?? false) && (url?.path.hasSuffix(".torrent") ?? false)
        let link = isTorrentLink ? feedLink : "magnet:?xt=urn:btih:\(hash)"
        releases.append(Release(title: title.trimmingCharacters(in: .whitespacesAndNewlines), link: link, hash: hash, seeders: max(0, Int(values["nyaa:seeders", default: "0"].trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0), leechers: leechers, size: size?.isEmpty == false ? size : nil))
    }
}
enum Vault {
    static func get(_ key: String) -> String {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "app.aniflow", kSecAttrAccount as String: key, kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return "" }
        return String(data: data, encoding: .utf8) ?? ""
    }
    static func set(_ key: String, _ value: String) throws {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "app.aniflow", kSecAttrAccount as String: key]
        let attributes: [String: Any] = [kSecValueData as String: Data(value.utf8)]
        let update = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if update == errSecItemNotFound {
            var item = query; item.merge(attributes) { _, new in new }
            item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else { throw AppError.message("Could not save credentials to Keychain.") }; return
        }
        guard update == errSecSuccess else { throw AppError.message("Could not update Keychain credentials.") }
    }
}
func formBody(_ fields: [String: String]) -> Data {
    var parts = URLComponents(); parts.queryItems = fields.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
    return Data((parts.percentEncodedQuery ?? "").replacingOccurrences(of: "+", with: "%2B").utf8)
}
@MainActor final class API {
    let session: URLSession
    init() { let config = URLSessionConfiguration.ephemeral; config.timeoutIntervalForRequest = 25; session = URLSession(configuration: config) }
    func request(_ url: URL, method: String = "GET", fields: [String: String]? = nil, headers: [String: String] = [:]) async throws -> Data {
        var req = URLRequest(url: url); req.httpMethod = method
        for (key, value) in headers { req.setValue(value, forHTTPHeaderField: key) }
        if let fields { req.httpBody = formBody(fields); req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type") }
        let data: Data
        let response: URLResponse
        do { (data, response) = try await session.data(for: req) }
        catch { throw AppError.message(ConnectionDiagnostics.message(for: error, url: url)) }
        guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else {
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            throw AppError.message("Request failed (HTTP \(code)). Check the connection and credentials.")
        }
        return data
    }
    func qURL(_ prefs: Preferences, _ path: String) throws -> URL {
        guard let base = URL(string: prefs.qbitURL), ["http", "https"].contains(base.scheme ?? ""), let host = base.host else { throw AppError.message("Enter a valid qBittorrent Web UI URL.") }
        guard base.scheme == "https" || ["localhost", "127.0.0.1", "::1"].contains(host) else { throw AppError.message("Use HTTPS for a remote qBittorrent connection.") }
        return base.appendingPathComponent("api/v2/\(path)")
    }
    func login(_ prefs: Preferences) async throws {
        let data = try await request(qURL(prefs, "auth/login"), method: "POST", fields: ["username": prefs.username, "password": Vault.get("qbit-password")], headers: ["Referer": prefs.qbitURL])
        guard data.isEmpty || String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) == "Ok." else { throw AppError.message("qBittorrent rejected the login. Check your Web UI username and password.") }
    }
    func torrents(_ prefs: Preferences) async throws -> [Torrent] {
        try await login(prefs)
        return try JSONDecoder().decode([Torrent].self, from: await request(qURL(prefs, "torrents/info")))
    }
    func add(_ release: Release, series: Series, prefs: Preferences) async throws {
        let root = URL(fileURLWithPath: prefs.destination)
        var directory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: root.path, isDirectory: &directory), directory.boolValue else { throw AppError.message("Download folder is unavailable. Mount the drive or choose a folder in Settings.") }
        try await login(prefs)
        let data = try await request(qURL(prefs, "torrents/add"), method: "POST", fields: ["urls": release.link, "savepath": MediaLayout.forSeries(series, root: root).folder.path, "autoTMM": "false", "stopped": "false"], headers: ["Referer": prefs.qbitURL])
        let body = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if body == "Ok." { return }
        struct AddResult: Decodable {
            let success_count: Int
            let pending_count: Int
            let failure_count: Int
        }
        if let result = try? JSONDecoder().decode(AddResult.self, from: data),
           result.success_count > 0 || result.pending_count > 0 { return }
        throw AppError.message("qBittorrent did not accept this release. Check its transfer list before retrying.")
    }
    func feed(_ series: Series) async throws -> [Release] {
        var url = URLComponents(string: "https://nyaa.si/")!
        url.queryItems = [URLQueryItem(name: "page", value: "rss"), URLQueryItem(name: "c", value: "1_2"), URLQueryItem(name: "f", value: "0"), URLQueryItem(name: "q", value: "\(series.query) \(String(format: "%02d", series.nextEpisode)) \(series.quality)")]
        return try FeedParser().parse(await request(url.url!)).filter { EpisodeMatcher.matches($0.title, episode: series.nextEpisode, group: series.group, quality: series.quality) }.sorted { $0.seeders > $1.seeders }
    }
    func malToken(_ fields: [String: String]) async throws {
        let data = try await request(URL(string: "https://myanimelist.net/v1/oauth2/token")!, method: "POST", fields: fields)
        struct Token: Decodable { let access_token: String; let refresh_token: String }
        let token = try JSONDecoder().decode(Token.self, from: data)
        try Vault.set("mal-access", token.access_token); try Vault.set("mal-refresh", token.refresh_token)
    }
    func markMAL(_ series: Series, episode: Int, prefs: Preferences, retry: Bool = true) async throws {
        guard let id = Int(series.malID), id > 0, !Vault.get("mal-access").isEmpty else { throw AppError.message("Connect MyAnimeList in Settings and set this anime’s MAL ID first.") }
        let url = URL(string: "https://api.myanimelist.net/v2/anime/\(id)/my_list_status")!
        do {
            // Read first so an existing higher watched count is never reduced.
            let detail = try await request(URL(string: "https://api.myanimelist.net/v2/anime/\(id)?fields=my_list_status")!, headers: ["Authorization": "Bearer \(Vault.get("mal-access"))"])
            let json = try JSONSerialization.jsonObject(with: detail) as? [String: Any]
            let existing = (json?["my_list_status"] as? [String: Any])?["num_episodes_watched"] as? Int ?? 0
            _ = try await request(url, method: "PUT", fields: ["num_watched_episodes": String(max(existing, episode))], headers: ["Authorization": "Bearer \(Vault.get("mal-access"))"])
        } catch {
            if retry, error.localizedDescription.contains("401"), !Vault.get("mal-refresh").isEmpty {
                try await malToken(["client_id": prefs.clientID, "grant_type": "refresh_token", "refresh_token": Vault.get("mal-refresh")])
                try await markMAL(series, episode: episode, prefs: prefs, retry: false)
            } else { throw error }
        }
    }
}

// Transport errors are classified before presentation so each connection has a useful next step.
enum ConnectionDiagnostics {
    static func message(for error: Error, url: URL) -> String {
        let host = url.host ?? "server"
        let endpoint = host + (url.port.map { ":\($0)" } ?? "")
        let qbit = url.path.hasPrefix("/api/v2/")
        let service = qbit ? "qBittorrent Web UI" : host == "nyaa.si" ? "Nyaa" : host
        guard let transport = error as? URLError else { return "\(service): \(error.localizedDescription)" }
        switch transport.code {
        case .cannotConnectToHost, .cannotFindHost:
            if qbit { return "qBittorrent Web UI is unreachable at \(endpoint). Open qBittorrent, enable Settings → Web UI, and check its port. Then use Test connection in AniFlow settings." }
            return "\(service) is unreachable. Check your network connection and try again."
        case .timedOut: return "\(service) timed out. Try again when the service is available."
        case .notConnectedToInternet, .networkConnectionLost: return "The connection to \(service) was lost. Check your network and try again."
        case .secureConnectionFailed, .serverCertificateUntrusted: return "\(service) could not establish a secure connection. Check the URL and the server’s certificate."
        default: return "\(service): \(error.localizedDescription)"
        }
    }
}

extension Library {
    @discardableResult mutating func recordManualHandoff(_ release: Release, seriesID: UUID, episode: Int) -> Bool {
        guard let i = series.firstIndex(where: { $0.id == seriesID }), episode > series[i].watched,
              !series[i].downloads.contains(where: { $0.number == episode }) else { return false }
        series[i].downloads.append(Episode(number: episode, title: release.title, hash: release.hash, manualHandoff: true))
        return true
    }
    @discardableResult mutating func confirmWatched(seriesID: UUID, episode: Int) -> Bool {
        guard let i = series.firstIndex(where: { $0.id == seriesID }), let e = series[i].downloads.firstIndex(where: { $0.number == episode }) else { return false }
        series[i].downloads[e].watched = true
        series[i].downloads[e].manualHandoff = false
        series[i].watched = max(series[i].watched, episode)
        series[i].nextEpisode = max(series[i].nextEpisode, episode + 1)
        if let total = series[i].totalEpisodes, total > 0, series[i].watched >= total {
            series[i].watchStatus = "completed"; series[i].automatic = false
        }
        return true
    }
    @discardableResult mutating func confirmQueuedManualDownloads(hashes: Set<String>) -> Bool {
        let known = Set(hashes.map { $0.lowercased() })
        var changed = false
        for i in series.indices {
            for e in series[i].downloads.indices where series[i].downloads[e].manualHandoff == true && known.contains(series[i].downloads[e].hash.lowercased()) {
                series[i].downloads[e].manualHandoff = false
                series[i].nextEpisode = max(series[i].nextEpisode, series[i].downloads[e].number + 1)
                changed = true
            }
        }
        return changed
    }
}

extension Library {
    @discardableResult mutating func confirmAcceptedDownload(_ release: Release, seriesID: UUID, episode: Int) -> Bool {
        guard let i = series.firstIndex(where: { $0.id == seriesID }) else { return false }
        if let e = series[i].downloads.firstIndex(where: { $0.number == episode }) {
            guard series[i].downloads[e].manualHandoff == true else { return false }
            series[i].downloads[e].hash = release.hash
            series[i].downloads[e].title = release.title
            series[i].downloads[e].manualHandoff = false
        } else {
            series[i].downloads.append(Episode(number: episode, title: release.title, hash: release.hash))
        }
        series[i].nextEpisode = max(series[i].nextEpisode, episode + 1)
        if (series[i].availableEpisode ?? 0) <= episode { series[i].availableEpisode = nil }
        return true
    }
}

struct TorrentFile: Decodable { let index: Int; let name: String }
extension API {
    func organizeCompletedEpisode(_ episode: Episode, series: Series, torrent: Torrent, prefs: Preferences) async throws -> String? {
        guard torrent.progress >= 1, torrent.state != "moving" else { return nil }
        var components = URLComponents(url: try qURL(prefs, "torrents/files"), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "hash", value: torrent.hash)]
        let files = try JSONDecoder().decode([TorrentFile].self, from: await request(components.url!))
        let videos = files.filter { MediaLayout.videoExtensions.contains(URL(fileURLWithPath: $0.name).pathExtension.lowercased()) && !$0.name.localizedCaseInsensitiveContains("sample") }
        guard videos.count == 1, let video = videos.first else { return nil }
        let layout = MediaLayout.forSeries(series, root: URL(fileURLWithPath: prefs.destination))
        let name = layout.filename(episode: episode.number, original: video.name)
        let destination = layout.folder.appendingPathComponent(name)
        let current = torrent.save_path.map { URL(fileURLWithPath: $0).standardizedFileURL.path }
        if video.name != name {
            if FileManager.default.fileExists(atPath: destination.path), torrent.content_path != destination.path { throw AppError.message("A file named \(name) already exists. It was left unchanged.") }
            _ = try await request(qURL(prefs, "torrents/renameFile"), method: "POST", fields: ["hash": torrent.hash, "oldPath": video.name, "newPath": name], headers: ["Referer": prefs.qbitURL])
        }
        if current != layout.folder.standardizedFileURL.path {
            _ = try await request(qURL(prefs, "torrents/setLocation"), method: "POST", fields: ["hashes": torrent.hash, "location": layout.folder.path], headers: ["Referer": prefs.qbitURL])
            return nil // Relocation is asynchronous; confirm the final file on the next status refresh.
        }
        return FileManager.default.fileExists(atPath: destination.path) ? destination.path : nil
    }
}
