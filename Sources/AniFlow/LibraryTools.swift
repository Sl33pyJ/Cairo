import SwiftUI
import AppKit

extension Series {
    var airingLabel: String {
        switch airingStatus {
        case "airing": return "Currently airing"
        case "finished": return "Finished airing"
        case "upcoming": return "Upcoming"
        default: return "Airing status unknown"
        }
    }
}

extension API {
    func catalogStatus(_ id: String) async throws -> String {
        guard let number = Int(id), number > 0 else { throw AppError.message("A MAL ID is required.") }
        struct Response: Decodable {
            struct Anime: Decodable { let status: String }
            let data: Anime
        }
        let url = URL(string: "https://api.jikan.moe/v4/anime/\(number)")!
        let response = try JSONDecoder().decode(Response.self, from: await jikanData(url))
        switch response.data.status.lowercased() {
        case "currently airing": return "airing"
        case "finished airing": return "finished"
        case "not yet aired": return "upcoming"
        default: return "unknown"
        }
    }
}

struct CleanupItem: Identifiable {
    var id: String { "\(seriesID)-\(episode)" }
    let seriesID: UUID
    let title: String
    let episode: Int
    let path: String
}

extension Store {
    var cleanupCandidates: [CleanupItem] {
        let root = URL(fileURLWithPath: library.preferences.destination).resolvingSymlinksInPath().standardizedFileURL.path
        return library.series.flatMap { series in
            series.downloads.compactMap { episode -> CleanupItem? in
                guard episode.watched, series.watched >= episode.number + 2, let path = episode.localPath else { return nil }
                let url = URL(fileURLWithPath: path)
                let resolved = url.resolvingSymlinksInPath().standardizedFileURL.path
                guard resolved.hasPrefix(root + "/"), resolved == url.standardizedFileURL.path,
                      ["mkv", "mp4", "avi", "mov", "webm", "m4v"].contains(url.pathExtension.lowercased()),
                      (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { return nil }
                return CleanupItem(seriesID: series.id, title: series.title, episode: episode.number, path: resolved)
            }
        }
    }

    func trashEpisodes(_ items: [CleanupItem]) async {
        guard !busy else { return }
        busy = true; defer { busy = false }
        do {
            let live = try await api.torrents(library.preferences)
            var moved = 0, skipped = 0
            for item in items {
                guard cleanupCandidates.contains(where: { $0.id == item.id && $0.path == item.path }) else { skipped += 1; continue }
                let owners = live.filter { torrent in
                    guard let path = torrent.content_path else { return false }
                    let content = URL(fileURLWithPath: path).resolvingSymlinksInPath().standardizedFileURL.path
                    return item.path == content || item.path.hasPrefix(content + "/")
                }
                // Only detach a completed torrent whose entire content is this single file.
                if owners.count > 1 { skipped += 1; continue }
                if let owner = owners.first {
                    guard owner.progress >= 1,
                          owner.content_path.map({ URL(fileURLWithPath: $0).resolvingSymlinksInPath().standardizedFileURL.path }) == item.path else { skipped += 1; continue }
                    var components = URLComponents(url: try api.qURL(library.preferences, "torrents/files"), resolvingAgainstBaseURL: false)!
                    components.queryItems = [URLQueryItem(name: "hash", value: owner.hash)]
                    struct File: Decodable { let name: String }
                    let files = try JSONDecoder().decode([File].self, from: await api.request(components.url!))
                    guard files.count == 1, let save = owner.save_path,
                          URL(fileURLWithPath: save).appendingPathComponent(files[0].name).resolvingSymlinksInPath().standardizedFileURL.path == item.path else { skipped += 1; continue }
                    _ = try await api.request(api.qURL(library.preferences, "torrents/delete"), method: "POST",
                                              fields: ["hashes": owner.hash, "deleteFiles": "false"], headers: ["Referer": library.preferences.qbitURL])
                }
                do {
                    _ = try FileManager.default.trashItem(at: URL(fileURLWithPath: item.path), resultingItemURL: nil)
                    if let s = library.series.firstIndex(where: { $0.id == item.seriesID }),
                       let e = library.series[s].downloads.firstIndex(where: { $0.number == item.episode }) {
                        library.series[s].downloads[e].localPath = nil
                        library.series[s].downloads[e].hash = "local:trashed:\(UUID().uuidString)"
                    }
                    moved += 1
                    save()
                } catch { skipped += 1 }
            }
            await refreshTorrents(silent: true)
            message = "Moved \(moved) episodes to Trash · \(skipped) skipped."
        } catch { self.error = "Cleanup stopped. \(error.localizedDescription)" }
    }
}

struct CleanupView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var selected: Set<String> = []
    @State private var confirming = false
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Episode cleanup").font(.title2.bold())
            Text("Episodes become eligible after you mark two later episodes watched. Select files to move to Trash. Single file torrents will be removed from qBittorrent, stopping their seeding.")
                .foregroundStyle(.secondary).font(.callout)
            if store.cleanupCandidates.isEmpty {
                Text("No eligible local episodes.").foregroundStyle(.secondary).padding()
                Spacer()
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(store.cleanupCandidates) { item in
                            Toggle(isOn: Binding(get: { selected.contains(item.id) }, set: { value in
                                if value { selected.insert(item.id) } else { selected.remove(item.id) }
                            })) {
                                VStack(alignment: .leading) {
                                    Text("\(item.title) · Episode \(item.episode)")
                                    Text(item.path).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                                }
                            }
                        }
                    }.padding(8)
                }
            }
            HStack {
                Button("Select all") { selected = Set(store.cleanupCandidates.map(\.id)) }
                Spacer()
                Button("Close") { dismiss() }
                Button("Move selected to Trash") { confirming = true }
                    .disabled(selected.isEmpty || store.busy)
            }
        }.padding(24).frame(width: 650, height: 480)
            .background { LibraryBackdrop() }
            .confirmationDialog("Move selected episodes to Trash?", isPresented: $confirming) {
                Button("Move to Trash", role: .destructive) {
                    let items = store.cleanupCandidates.filter { selected.contains($0.id) }
                    Task { await store.trashEpisodes(items); selected = [] }
                }
            } message: { Text("Watched progress stays saved. Matching single file torrents stop seeding.") }
    }
}
