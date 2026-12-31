import SwiftUI
import AppKit

struct AnimePageExtras: Decodable {
    struct Trailer: Decodable { let id: String?; let site: String? }
    struct Recommendations: Decodable {
        struct Node: Decodable { let mediaRecommendation: DiscoveryAnime? }
        let nodes: [Node]
    }
    struct Relation: Decodable {
        struct Edge: Decodable { let relationType: String?; let node: DiscoveryAnime }
        let edges: [Edge]
    }
    let id: Int
    let trailer: Trailer?
    let recommendations: Recommendations?
    let relations: Relation?
    let characters: CharacterConnection?
    struct CharacterConnection: Decodable {
        struct Node: Decodable {
            let name: Name
            let image: Picture?
        }
        struct Name: Decodable { let full: String? }
        struct Picture: Decodable { let large: String? }
        let nodes: [Node]
    }
    var trailerURL: URL? {
        guard let id = trailer?.id, !id.isEmpty,
              id.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }) else { return nil }
        switch trailer?.site?.lowercased() {
        case "youtube": return URL(string: "https://www.youtube.com/watch?v=\(id)")
        case "dailymotion": return URL(string: "https://www.dailymotion.com/video/\(id)")
        default: return nil
        }
    }
}

extension API {
    func pageExtras(malID: Int) async throws -> AnimePageExtras {
        let fields = "id idMal title { romaji english native } coverImage { extraLarge large } bannerImage genres status episodes averageScore description(asHtml:false) format season seasonYear duration nextAiringEpisode { episode airingAt }"
        let query = """
        query ($id:Int!) { Media(idMal:$id,type:ANIME) {
          id trailer { id site }
          recommendations(sort:RATING_DESC,perPage:12) { nodes { mediaRecommendation { \(fields) } } }
          relations { edges { relationType node { \(fields) } } }
          characters(sort:ROLE,perPage:12) { nodes { name { full } image { large } } }
        } }
        """
        var request = URLRequest(url: URL(string: "https://graphql.anilist.co")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["query": query, "variables": ["id": malID]])
        struct Response: Decodable {
            struct Payload: Decodable { let Media: AnimePageExtras? }
            let data: Payload?
        }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let page = try JSONDecoder().decode(Response.self, from: data).data?.Media else {
            throw AppError.message("Additional anime information is unavailable.")
        }
        return page
    }
}

struct RelatedAnimePage: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let item: DiscoveryAnime
    let openSeries: (UUID) -> Void
    var embedded = false
    var scrollMemory: ScrollMemory? = nil
    var openCatalog: ((DiscoveryAnime) -> Void)? = nil
    var openGenre: ((String) -> Void)? = nil
    @State private var previewID = UUID()
    private var series: Series {
        if let id = store.followedID(item), let existing = store.library.series.first(where: { $0.id == id }) { return existing }
        var result = Series(title: item.name, query: item.searchName)
        result.id = previewID
        result.malID = item.idMal.map(String.init) ?? ""
        result.artworkURL = item.coverImage.best
        result.bannerURL = item.bannerImage
        result.totalEpisodes = item.episodes
        return result
    }
    var body: some View {
        Group {
            if embedded {
                DetailView(series: series, catalog: item, openRelated: openSeries, openCatalog: openCatalog, openGenre: openGenre, scrollMemory: scrollMemory)
            } else {
                VStack(spacing: 0) {
                    HStack {
                        Text("Anime details").font(.headline)
                        Spacer()
                        if let id = store.followedID(item) {
                            Button("Open in library") { dismiss(); openSeries(id) }.buttonStyle(GlowButtonStyle())
                        } else {
                            Button("Add to library", systemImage: "plus") { store.followDiscovery(item) }
                                .buttonStyle(GlowButtonStyle(prominent: true)).disabled(item.idMal == nil)
                        }
                        Button("Done") { dismiss() }.buttonStyle(GlowButtonStyle())
                    }.padding(16)
                    DetailView(series: series, catalog: item, openRelated: openSeries, openCatalog: openCatalog, openGenre: openGenre, scrollMemory: scrollMemory)
                }
                .frame(minWidth: 760, idealWidth: 1000, minHeight: 550, idealHeight: 760)
                .background { LibraryBackdrop() }
            }
        }
    }
}
