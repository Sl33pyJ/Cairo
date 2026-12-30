import SwiftUI
import AppKit

extension Store {
    func communityID(for series: Series) async throws -> Int {
        guard let mal = Int(series.malID), mal > 0 else { throw AppError.message("Set a MAL ID to open community comments.") }
        struct Response: Decodable {
            struct DataValue: Decodable {
                struct Media: Decodable { let id: Int }
                let Media: Media?
            }
            let data: DataValue?
        }
        var request = URLRequest(url: URL(string: "https://graphql.anilist.co")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "query": "query ($id: Int!) { Media(idMal: $id, type: ANIME) { id } }",
            "variables": ["id": mal]
        ])
        let (data, response) = try await api.session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let id = try JSONDecoder().decode(Response.self, from: data).data?.Media?.id else {
            throw AppError.message("No AniList match was found for this MAL ID.")
        }
        return id
    }
}

struct CommunityComments: View {
    @EnvironmentObject var store: Store
    let series: Series
    let episode: Int
    @AppStorage("comments.hideUnwatched") private var hideUnwatched = true
    @State private var revealedEpisode: Int?
    @State private var animeThread = false
    private var isWatched: Bool {
        if let record = series.downloads.first(where: { $0.number == episode }) { return record.watched }
        return series.watchStatus == "completed" || series.watched >= episode
    }
    @State private var anilistID: Int?
    @State private var failure: String?
    @State private var retry = UUID()
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("ANILIST COMMUNITY").font(.system(size: 10, weight: .bold)).tracking(1.5).foregroundStyle(.secondary)
                    Text("Comments").font(.title2.bold())
                }
                Spacer()
                Picker("Discussion", selection: $animeThread) {
                    Text("Anime").tag(true)
                    Text("Episode \(episode)").tag(false)
                }.pickerStyle(.segmented).labelsHidden().frame(width: 220)
            }
            if hideUnwatched && !animeThread && !isWatched && revealedEpisode != episode {
                HStack {
                    Label("Comments hidden until you watch episode \(episode).", systemImage: "eye.slash")
                    Spacer()
                    Button("Reveal comments") { revealedEpisode = episode }
                        .buttonStyle(GlowButtonStyle(compact: true))
                }.font(.callout)
            } else if let anilistID {
                AniListDiscussion(anilistID: anilistID, episode: animeThread ? nil : episode)
                    .id("\(anilistID)-\(animeThread ? 0 : episode)-\(retry)")
            } else if let failure {
                Text(failure).font(.callout).foregroundStyle(.secondary)
                Button("Retry") { retry = UUID() }
            } else {
                ProgressView("Opening community discussion…").controlSize(.small).padding()
            }
            HStack {
                Text("Discussion source · AniList").font(.caption).foregroundStyle(.secondary)
                Spacer()
                if hideUnwatched && !animeThread && !isWatched && revealedEpisode == episode {
                    Button("Hide comments") { revealedEpisode = nil }.font(.caption)
                }
                Button("Reload comments") { retry = UUID() }.font(.caption)
            }
        }.padding(16).frame(maxWidth: .infinity, alignment: .leading).librarySurface(radius: 12)
            .onChange(of: episode) { _, _ in revealedEpisode = nil }
            .task(id: "\(series.malID)-\(retry)") {
                failure = nil
                do {
                    if anilistID == nil { anilistID = try await store.communityID(for: series) }
                }
                catch { if !Task.isCancelled { failure = error.localizedDescription } }
            }
    }
}
