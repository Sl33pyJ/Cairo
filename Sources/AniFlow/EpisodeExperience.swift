import SwiftUI
import AppKit
import CryptoKit

struct EpisodeInfo: Codable {
    var title: String?
    var synopsis: String?
    var aired: String?
    var duration: Int?
}
struct CatalogEpisode: Decodable, Identifiable {
    let mal_id: Int
    let title: String?
    let aired: String?
    var id: Int { mal_id }
}
struct AnimeDetails: Decodable {
    struct Named: Decodable { let name: String }
    struct Aired: Decodable { let from: String?; let to: String? }
    struct Trailer: Decodable { let url: String? }
    var title: String? = nil
    var title_english: String? = nil
    var title_japanese: String? = nil
    var synopsis: String? = nil
    var type: String? = nil
    var status: String? = nil
    var episodes: Int? = nil
    var duration: String? = nil
    var rating: String? = nil
    var score: Double? = nil
    var season: String? = nil
    var year: Int? = nil
    var aired: Aired? = nil
    var genres: [Named]? = nil
    var studios: [Named]? = nil
    var source: String? = nil
    var trailer: Trailer? = nil
}
// Public episode metadata is cached independently of the user's playback library.
enum EpisodeMetadataCache {
    private struct Entry: Codable { let saved: Date; let info: EpisodeInfo }
    private static func file(id: Int, number: Int) -> URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("app.aniflow.mac/EpisodeMetadata", isDirectory: true)
            .appendingPathComponent("\(id)-\(number).json")
    }
    static func read(id: Int, number: Int, now: Date = Date()) -> EpisodeInfo? {
        guard id > 0, number > 0,
              let data = try? Data(contentsOf: file(id: id, number: number)),
              let entry = try? JSONDecoder().decode(Entry.self, from: data),
              now.timeIntervalSince(entry.saved) >= 0,
              now.timeIntervalSince(entry.saved) < 30 * 86400 else { return nil }
        return entry.info
    }
    static func write(_ info: EpisodeInfo, id: Int, number: Int) {
        guard id > 0, number > 0 else { return }
        let url = file(id: id, number: number)
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(Entry(saved: Date(), info: info)).write(to: url, options: .atomic)
        } catch { /* Metadata caching is optional. */ }
    }
}

actor EpisodeRequestGate {
    static let shared = EpisodeRequestGate()
    private var next = Date.distantPast
    func wait() async throws {
        let now = Date()
        let slot = max(now, next)
        next = slot.addingTimeInterval(1.7)
        let delay = slot.timeIntervalSince(now)
        if delay > 0 { try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000)) }
    }
}
actor JikanAvailability {
    static let shared = JikanAvailability()
    private var retryAfter = Date.distantPast
    func canRequest() -> Bool { Date() >= retryAfter }
    func unavailable() { retryAfter = Date().addingTimeInterval(60) }
}
extension API {
    func jikanData(_ url: URL) async throws -> Data {
        guard await JikanAvailability.shared.canRequest() else { throw AppError.message("MAL metadata is temporarily unavailable.") }
        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        do {
            let (data, response) = try await session.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            if status == 429 || status >= 500 { await JikanAvailability.shared.unavailable() }
            guard (200..<300).contains(status) else { throw AppError.message("MAL metadata returned HTTP \(status).") }
            return data
        } catch {
            if error is URLError && !Task.isCancelled { await JikanAvailability.shared.unavailable() }
            throw error
        }
    }
}

extension Store {
    func infoKey(_ series: Series, _ number: Int) -> String { "\(series.malID):\(number)" }
    func loadAnimeDetails(_ series: Series) async {
        guard let id = Int(series.malID), id > 0, animeDetails[series.malID] == nil else { return }
        struct Response: Decodable { let data: AnimeDetails }
        do {
            let data = try await api.jikanData(URL(string: "https://api.jikan.moe/v4/anime/\(id)")!)
            var details = try JSONDecoder().decode(Response.self, from: data).data
            details.source = "MyAnimeList via Jikan"
            animeDetails[series.malID] = details
        } catch {
            guard !Task.isCancelled else { return }
            if var details = try? await fallbackAnimeDetails(malID: id) {
                details.source = "AniList"
                animeDetails[series.malID] = details
            }
        }
    }
    func fallbackAnimeDetails(malID: Int) async throws -> AnimeDetails {
        struct Response: Decodable {
            struct Payload: Decodable {
                struct Media: Decodable {
                    struct Title: Decodable { let english: String?; let native: String?; let romaji: String? }
                    struct DateParts: Decodable {
                        let year: Int?; let month: Int?; let day: Int?
                        var formatted: String? {
                            guard let year else { return nil }
                            return String(format: "%04d-%02d-%02d", year, month ?? 1, day ?? 1)
                        }
                    }
                    struct Studio: Decodable { let nodes: [AnimeDetails.Named]? }
                    let title: Title?
                    let description: String?
                    let format: String?
                    let status: String?
                    let episodes: Int?
                    let duration: Int?
                    let averageScore: Int?
                    let season: String?
                    let seasonYear: Int?
                    let genres: [String]?
                    let studios: Studio?
                    let startDate: DateParts?
                    let endDate: DateParts?
                }
                let Media: Media?
            }
            let data: Payload?
        }
        let query = "query ($id:Int!) { Media(idMal:$id,type:ANIME) { title { english native romaji } description(asHtml:false) format status episodes duration averageScore season seasonYear genres studios(isMain:true) { nodes { name } } startDate { year month day } endDate { year month day } } }"
        var request = URLRequest(url: URL(string: "https://graphql.anilist.co")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["query": query, "variables": ["id": malID]])
        let (data, response) = try await api.session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let media = try JSONDecoder().decode(Response.self, from: data).data?.Media else {
            throw AppError.message("Show information is unavailable.")
        }
        var details = AnimeDetails()
        details.title = media.title?.romaji
        details.title_english = media.title?.english
        details.title_japanese = media.title?.native
        details.synopsis = media.description?.replacingOccurrences(of: #"(?i)<br\s*/?>"#, with: "\n", options: .regularExpression)
            .replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: "&amp;", with: "&").replacingOccurrences(of: "&#39;", with: "'").replacingOccurrences(of: "&quot;", with: "\"")
        details.type = media.format
        details.status = media.status?.replacingOccurrences(of: "_", with: " ").capitalized
        details.episodes = media.episodes
        details.duration = media.duration.map { "\($0) min" }
        details.score = media.averageScore.map { Double($0) / 10 }
        details.season = media.season
        details.year = media.seasonYear
        details.genres = media.genres?.map { AnimeDetails.Named(name: $0) }
        details.studios = media.studios?.nodes
        details.aired = AnimeDetails.Aired(from: media.startDate?.formatted, to: media.endDate?.formatted)
        return details
    }
    func loadEpisodeTitles(_ series: Series) async {
        guard let id = Int(series.malID), id > 0 else { return }
        guard catalogEpisodes[series.malID] == nil, titleLoads.insert(series.malID).inserted else { return }
        defer { titleLoads.remove(series.malID) }
        struct Page: Decodable {
            struct Pagination: Decodable { let has_next_page: Bool }
            let pagination: Pagination
            let data: [CatalogEpisode]
        }
        var page = 1
        var entries: [CatalogEpisode] = []
        while page <= 20 && !Task.isCancelled {
            let url = URL(string: "https://api.jikan.moe/v4/anime/\(id)/episodes?page=\(page)")!
            do {
                let result = try JSONDecoder().decode(Page.self, from: await api.jikanData(url))
                entries.append(contentsOf: result.data)
                catalogEpisodes[series.malID] = entries
                for entry in result.data {
                    if let title = entry.title, !title.isEmpty { episodeTitles[infoKey(series, entry.mal_id)] = title }
                }
                guard result.pagination.has_next_page else { break }
                page += 1
                try await Task.sleep(nanoseconds: 1_600_000_000)
            } catch { break }
        }
    }
    func loadEpisodeInfo(_ series: Series, number: Int) async throws -> EpisodeInfo {
        let key = infoKey(series, number)
        if let info = episodeInfo[key] { return info }
        guard let id = Int(series.malID), id > 0, number > 0 else {
            throw AppError.message("Set the MyAnimeList ID to load episode details.")
        }
        if let cached = EpisodeMetadataCache.read(id: id, number: number) {
            episodeInfo[key] = cached
            return cached
        }
        if let existing = episodeLoads[key] { return try await existing.value }
        let task = Task { @MainActor in
            struct Response: Decodable { let data: EpisodeInfo }
            let url = URL(string: "https://api.jikan.moe/v4/anime/\(id)/episodes/\(number)")!
            try await EpisodeRequestGate.shared.wait()
            try Task.checkCancellation()
            return try JSONDecoder().decode(Response.self, from: await api.jikanData(url)).data
        }
        episodeLoads[key] = task
        defer { episodeLoads.removeValue(forKey: key) }
        let info = try await task.value
        episodeInfo[key] = info
        EpisodeMetadataCache.write(info, id: id, number: number)
        return info
    }

    func videoURL(_ episode: Episode) -> URL? {
        let paths = [episode.localPath, torrents.first(where: {
            $0.hash.lowercased() == episode.hash.lowercased() && $0.progress >= 1
        })?.content_path].compactMap { $0 }
        for path in paths {
            if let file = MediaLayout.playableFile(at: URL(fileURLWithPath: path)) { return file }
        }
        return nil
    }
    func play(_ episode: Episode) {
        guard let url = videoURL(episode) else { error = "This episode is not available as a local video yet."; return }
        let progress = episode.playback
        let resume = progress.flatMap { $0.fraction < 0.95 ? $0.position : nil }
        launchTrackedIINA(url, resume: resume)
    }
    func playAvailable(_ series: Series) {
        let urls = series.downloads.filter { !$0.watched }.sorted { $0.number < $1.number }.compactMap { videoURL($0) }
        guard !urls.isEmpty else { error = "No unwatched local episodes are ready."; return }
        guard urls.allSatisfy({ !$0.path.contains("\n") && !$0.path.contains("\r") }) else {
            error = "A video path contains a line break and cannot be added to the playlist."; return
        }
        do {
            let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("AniFlow/Playlists")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let playlist = folder.appendingPathComponent("\(series.id).m3u8")
            try ("#EXTM3U\n" + urls.map(\.path).joined(separator: "\n") + "\n").write(to: playlist, atomically: true, encoding: .utf8)
            launchTrackedIINA(playlist)
        } catch { self.error = "Could not create the IINA playlist. \(error.localizedDescription)" }
    }
}

// Generate a frame locally without decoding or exporting audio.
actor EpisodeThumbnailCache {
    static let shared = EpisodeThumbnailCache()
    func imageURL(for video: URL) -> URL? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: video.path),
              let size = attributes[.size] as? NSNumber,
              let modified = attributes[.modificationDate] as? Date else { return nil }
        let key = "frame1280|\(video.path)|\(size)|\(modified.timeIntervalSince1970)"
        let hash = SHA256.hash(data: Data(key.utf8)).map { String(format: "%02x", $0) }.joined()
        let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("app.aniflow.mac/EpisodeFrames")
        let output = folder.appendingPathComponent(hash + ".jpg")
        if FileManager.default.fileExists(atPath: output.path) { return output }
        guard let executable = ["/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg"].first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else { return nil }
        do { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) } catch { return nil }
        for offset in ["60", "0"] {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = ["-nostdin", "-loglevel", "error", "-protocol_whitelist", "file,pipe", "-ss", offset, "-i", video.path, "-map", "0:v:0", "-frames:v", "1", "-vf", "scale=1280:-2", "-an", "-y", output.path]
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            do { try process.run(); process.waitUntilExit() } catch { return nil }
            if process.terminationStatus == 0, FileManager.default.fileExists(atPath: output.path),
               (try? Data(contentsOf: output).isEmpty) == false { return output }
            try? FileManager.default.removeItem(at: output)
        }
        return nil
    }
}

struct EpisodeThumbnail: View {
    let series: Series
    let video: URL?
    var width: CGFloat = 100
    var height: CGFloat = 58
    @State private var image: NSImage?
    var body: some View {
        Group {
            if let image { Image(nsImage: image).resizable().scaledToFill() }
            else { LocalPoster(series: series) }
        }.frame(width: width, height: height).clipped().clipShape(RoundedRectangle(cornerRadius: 8))
            .task(id: video) {
                image = nil
                if let video, let url = await EpisodeThumbnailCache.shared.imageURL(for: video), !Task.isCancelled {
                    image = NSImage(contentsOf: url)
                }
            }.accessibilityHidden(true)
    }
}

struct EpisodeInfoView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let series: Series
    let episode: Episode
    @State private var failure: String?
    @State private var loading = false
    private var info: EpisodeInfo? { store.episodeInfo[store.infoKey(series, episode.number)] }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            EpisodeThumbnail(series: series, video: store.videoURL(episode), width: 280, height: 158)
            Text("\(series.title) · Episode \(episode.number)").font(.caption).foregroundStyle(.secondary)
            Text(info?.title ?? "Episode \(episode.number)").font(.title2.bold())
            if loading { ProgressView().controlSize(.small) }
            if let synopsis = info?.synopsis, !synopsis.isEmpty {
                ScrollView { Text(synopsis).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
            } else if let failure {
                Text(failure).foregroundStyle(.secondary)
            } else if !loading {
                Text("No episode description is available from MAL.").foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            HStack {
                Button("Play in IINA") { store.play(episode) }.disabled(store.videoURL(episode) == nil)
                Spacer()
                Button("Close") { dismiss() }
            }
        }.padding(24).frame(width: 520, height: 510).background { LibraryBackdrop() }
            .task {
                loading = true
                do { _ = try await store.loadEpisodeInfo(series, number: episode.number) }
                catch { failure = "Episode details unavailable. \(error.localizedDescription)" }
                loading = false
            }
    }
}
