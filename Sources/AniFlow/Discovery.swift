import SwiftUI
import AppKit

struct DiscoveryAnime: Decodable, Identifiable {
    struct Titles: Decodable { let romaji: String?; let english: String?; let native: String? }
    struct Cover: Decodable { let large: String?; let extraLarge: String?; var best: String? { extraLarge ?? large } }
    struct Airing: Decodable { let episode: Int; let airingAt: Int }
    let id: Int
    let idMal: Int?
    let title: Titles
    let coverImage: Cover
    let bannerImage: String?
    let genres: [String]?
    let status: String?
    let episodes: Int?
    let averageScore: Int?
    let nextAiringEpisode: Airing?
    let description: String?
    let format: String?
    let season: String?
    let seasonYear: Int?
    let duration: Int?
    var name: String { title.english ?? title.romaji ?? "Untitled anime" }
    var searchName: String { title.romaji ?? name }
    var synopsis: String { Self.plainText(description ?? "") }
    static func plainText(_ html: String) -> String {
        let stripped = html.replacingOccurrences(of: #"(?i)<br\s*/?>"#, with: "\n", options: .regularExpression)
            .replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)
        return stripped.replacingOccurrences(of: "&amp;", with: "&").replacingOccurrences(of: "&quot;", with: String(UnicodeScalar(34)))
            .replacingOccurrences(of: "&#039;", with: "'").replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">").trimmingCharacters(in: .whitespacesAndNewlines)
    }
    var formatLabel: String { (format ?? "Anime").replacingOccurrences(of: "_", with: " ").capitalized }
}

extension API {
    struct DiscoveryPage {
        let media: [DiscoveryAnime]
        let hasNextPage: Bool
    }
    func discovery(search: String = "", genre: String = "", sort: String = "TRENDING_DESC", airing: Bool = false, ids: [Int]? = nil, genres: [String] = [], format: String = "") async throws -> [DiscoveryAnime] {
        try await discoveryPage(search: search, genre: genre, sort: sort, airing: airing, ids: ids, genres: genres, format: format).media
    }
    func discoveryPage(search: String = "", genre: String = "", sort: String = "TRENDING_DESC", airing: Bool = false, ids: [Int]? = nil, genres: [String] = [], format: String = "", page: Int = 1) async throws -> DiscoveryPage {
        let fields = "id idMal title { romaji english native } coverImage { extraLarge large } bannerImage genres status episodes averageScore description(asHtml: false) format season seasonYear duration nextAiringEpisode { episode airingAt }"
        var args = ["type: ANIME", "isAdult: false", "sort: \(sort)"]
        var variables: [String: Any] = [:]
        var declarations: [String] = []
        if !search.isEmpty { args.append("search: $search"); declarations.append("$search: String"); variables["search"] = search }
        if !genre.isEmpty { args.append("genre: $genre"); declarations.append("$genre: String"); variables["genre"] = genre }
        if !genres.isEmpty { args.append("genre_in: $genres"); declarations.append("$genres: [String]"); variables["genres"] = genres }
        if !format.isEmpty { args.append("format: \(format)") }
        if airing { args.append("status: RELEASING") }
        if let ids { args.append("idMal_in: $ids"); declarations.append("$ids: [Int]"); variables["ids"] = ids }
        let decl = declarations.isEmpty ? "" : "(" + declarations.joined(separator: ",") + ")"
        let query = "query\(decl) { Page(page: \(page), perPage: 24) { pageInfo { hasNextPage } media(\(args.joined(separator: ","))) { \(fields) } } }"
        var req = URLRequest(url: URL(string: "https://graphql.anilist.co")!)
        req.httpMethod = "POST"; req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.timeoutInterval = 15
        req.httpBody = try JSONSerialization.data(withJSONObject: ["query": query, "variables": variables])
        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { throw AppError.message("AniList discovery is unavailable. Try again later.") }
        struct Response: Decodable {
            struct Payload: Decodable {
                struct Page: Decodable {
                    struct Info: Decodable { let hasNextPage: Bool }
                    let pageInfo: Info
                    let media: [DiscoveryAnime]
                }
                let Page: Page
            }
            let data: Payload?
        }
        guard let result = try JSONDecoder().decode(Response.self, from: data).data else { throw AppError.message("AniList returned no discovery data.") }
        return DiscoveryPage(media: result.Page.media, hasNextPage: result.Page.pageInfo.hasNextPage)
    }

    func discoveryPrefixPage(search: String, page: Int = 1) async throws -> DiscoveryPage {
        let query = "query($search: String!) { animePage(page: \(page), perPage: 50, filter: { search: $search }) { pageInfo { hasNextPage } items { id idMal title { romaji english native } coverImage { extraLarge large } bannerImage genres { name } status episodes averageScore description format season seasonYear duration nextAiringEpisode { episode airingAt } } } }"
        let variables = try JSONSerialization.data(withJSONObject: ["search": search])
        var components = URLComponents(string: "https://taizen.moe/api/graphql")!
        components.queryItems = [URLQueryItem(name: "query", value: query),
                                 URLQueryItem(name: "variables", value: String(decoding: variables, as: UTF8.self))]
        var request = URLRequest(url: components.url!, timeoutInterval: 12)
        request.setValue("Cairo/0.3.13", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              var root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let payload = root["data"] as? [String: Any],
              let page = payload["animePage"] as? [String: Any],
              let info = page["pageInfo"] as? [String: Any],
              let entries = page["items"] as? [[String: Any]] else {
            throw AppError.message("Prefix search is temporarily unavailable.")
        }
        let prefix = search.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
        let matching = entries.compactMap { entry -> [String: Any]? in
            guard let title = entry["title"] as? [String: Any] else { return nil }
            let names = [title["english"], title["romaji"], title["native"]].compactMap { $0 as? String }
            guard names.contains(where: { $0.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current).hasPrefix(prefix) }) else { return nil }
            var value = entry
            value["genres"] = ((entry["genres"] as? [[String: Any]]) ?? []).compactMap { $0["name"] as? String }
            return value
        }
        root = ["items": matching]
        let normalized = try JSONSerialization.data(withJSONObject: root)
        struct Payload: Decodable { let items: [DiscoveryAnime] }
        return DiscoveryPage(media: try JSONDecoder().decode(Payload.self, from: normalized).items,
                             hasNextPage: info["hasNextPage"] as? Bool ?? false)
    }
}

@MainActor final class DiscoveryStore: ObservableObject {
    @Published var trending: [DiscoveryAnime] = []
    @Published var airing: [DiscoveryAnime] = []
    @Published var popular: [DiscoveryAnime] = []
    @Published var recent: [DiscoveryAnime] = []
    @Published var schedule: [DiscoveryAnime] = []
    @Published var scheduleIssue: String?
    @Published var results: [DiscoveryAnime] = []
    @Published var hasMore = false
    @Published var loadingMore = false
    @Published var searchIssue: String?
    @Published var prefixResultsFromTaizen = false
    func localMatches(_ query: String, genres: Set<String>, format: String, airingOnly: Bool) -> [DiscoveryAnime] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
        var seen = Set<Int>()
        return (trending + airing + popular + recent + schedule).filter { item in
            guard seen.insert(item.id).inserted else { return false }
            let names = [item.title.english, item.title.romaji, item.title.native].compactMap { $0 }
            return (term.isEmpty || names.contains { $0.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current).hasPrefix(term) })
                && (genres.isEmpty || genres.isSubset(of: Set(item.genres ?? [])))
                && (format.isEmpty || item.format == format)
                && (!airingOnly || item.status == "RELEASING")
        }
    }
    private var searchPage = 1
    private var searchGeneration = UUID()
    @Published var loading = false
    @Published var issue: String?
    private var loaded = false
    func load(api: API, followed: [Series], force: Bool = false) async {
        guard !loading, !loaded || force else { return }
        loading = true; defer { loading = false }
        var failures: [String] = []
        do { trending = try await api.discovery(airing: true) }
        catch { failures.append("Trending") }
        guard !Task.isCancelled else { return }
        do { airing = try await api.discovery(sort: "POPULARITY_DESC", airing: true) }
        catch { failures.append("Popular airing") }
        guard !Task.isCancelled else { return }
        do { popular = try await api.discovery(sort: "SCORE_DESC") }
        catch { failures.append("Top rated") }
        guard !Task.isCancelled else { return }
        do { recent = try await api.discovery(sort: "UPDATED_AT_DESC", airing: true) }
        catch { failures.append("Recently updated") }
        guard !Task.isCancelled else { return }
        await loadSchedule(api: api, followed: followed)
        issue = failures.isEmpty ? nil : "Could not refresh \(failures.joined(separator: ", ")). Use Refresh to retry."
        loaded = failures.count < 4
    }
    func loadSchedule(api: API, followed: [Series]) async {
        let ids = followed.filter { $0.watchStatus != "completed" && $0.watchStatus != "onHold" }.compactMap { Int($0.malID) }
        var entries: [DiscoveryAnime] = []
        var failures = 0
        for start in stride(from: 0, to: ids.count, by: 24) {
            do {
                entries += try await api.discovery(ids: Array(ids[start..<min(start + 24, ids.count)]))
            } catch {
                if Task.isCancelled { return }
                failures += 1
            }
        }
        guard !Task.isCancelled else { return }
        if failures == 0 {
            schedule = entries.sorted { ($0.nextAiringEpisode?.airingAt ?? Int.max) < ($1.nextAiringEpisode?.airingAt ?? Int.max) }
            scheduleIssue = nil
        } else {
            // Preserve previously fetched entries when a batch is unavailable.
            let successful = Set(entries.compactMap(\.idMal))
            schedule.removeAll { $0.idMal.map(successful.contains) ?? false }
            schedule += entries
            scheduleIssue = "Some airing information could not be refreshed. Try again."
        }
    }
    func search(api: API, text: String, genres: [String], format: String, sort: String, airing: Bool) async {
        let generation = UUID()
        searchGeneration = generation
        searchPage = 1; hasMore = false; loadingMore = false; searchIssue = nil
        let prefixSearch = (1...2).contains(text.trimmingCharacters(in: .whitespacesAndNewlines).count) && genres.isEmpty && format.isEmpty && !airing
        do {
            let found: API.DiscoveryPage
            var usedTaizen = false
            if prefixSearch {
                do {
                    found = try await api.discoveryPrefixPage(search: text)
                    usedTaizen = true
                } catch {
                    found = try await api.discoveryPage(search: text, sort: sort, airing: airing, genres: genres, format: format)
                }
            } else {
                found = try await api.discoveryPage(search: text, sort: sort, airing: airing, genres: genres, format: format)
            }
            guard !Task.isCancelled, searchGeneration == generation else { return }
            prefixResultsFromTaizen = usedTaizen
            let local = prefixSearch ? localMatches(text, genres: Set(genres), format: format, airingOnly: airing) : []
            let existing = Set(local.map(\.id))
            results = local + found.media.filter { !existing.contains($0.id) }
            hasMore = found.hasNextPage
        } catch {
            if !Task.isCancelled && searchGeneration == generation {
                prefixResultsFromTaizen = false
                results = []; searchIssue = error.localizedDescription
            }
        }
    }
    func more(api: API, text: String, genres: [String], format: String, sort: String, airing: Bool) async {
        guard hasMore, !loadingMore else { return }
        let generation = searchGeneration
        loadingMore = true; searchIssue = nil
        defer { if searchGeneration == generation { loadingMore = false } }
        do {
            let found = try await (prefixResultsFromTaizen
                ? api.discoveryPrefixPage(search: text, page: searchPage + 1)
                : api.discoveryPage(search: text, sort: sort, airing: airing, genres: genres, format: format, page: searchPage + 1))
            guard !Task.isCancelled, searchGeneration == generation else { return }
            let existing = Set(results.map(\.id))
            results += found.media.filter { !existing.contains($0.id) }
            searchPage += 1; hasMore = found.hasNextPage
        } catch {
            if !Task.isCancelled && searchGeneration == generation { searchIssue = error.localizedDescription }
        }
    }
}

extension Store {
    func followedID(_ item: DiscoveryAnime) -> UUID? {
        guard let id = item.idMal else { return nil }
        return library.series.first { $0.malID == String(id) }?.id
    }
    func followDiscovery(_ item: DiscoveryAnime) {
        guard let mal = item.idMal, followedID(item) == nil else { return }
        var series = Series(title: item.name, query: item.searchName)
        series.malID = String(mal); series.watchStatus = "watching"; series.automatic = false
        series.totalEpisodes = item.episodes; series.artworkURL = item.coverImage.best; series.bannerURL = item.bannerImage
        series.airingStatus = item.status == "RELEASING" ? "airing" : item.status == "FINISHED" ? "finished" : "upcoming"
        library.series.append(series); save()
        message = "\(item.name) added to your watching list."
    }
}

struct RemoteArtwork: View {
    let url: String?
    var maxPixels = 1024
    @State private var image: NSImage?
    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().scaledToFill()
            } else {
                ZStack {
                    LinearGradient(colors: [Color(hex: 0x333333), Color(hex: 0x191919)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    Image(systemName: "film").foregroundStyle(.white.opacity(0.35))
                }
            }
        }
        .clipped()
        .task(id: url) {
            image = nil
            guard let url = url.flatMap(URL.init(string:)) else { return }
            if Store.isDesignDemo && url.isFileURL {
                image = NSImage(contentsOf: url)
                return
            }
            let result = await ArtworkStore.shared.image(for: url, maxPixels: maxPixels)
            if !Task.isCancelled { image = result }
        }
    }
}

struct PosterCard: View {
    @EnvironmentObject var look: Appearance
    let title: String
    let artwork: String?
    let subtitle: String
    var width: CGFloat = 154
    var badge: String? = nil
    var followed: Bool = false
    var onOpen: () -> Void
    var onFollow: (() -> Void)? = nil
    @State private var hovering = false
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topTrailing) {
                Button(action: onOpen) {
                    RemoteArtwork(url: artwork)
                        .frame(width: width, height: width * 1.43)
                        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous)).overlay { ArtworkOutline(radius: 13) }
                        .overlay { LiquidRim(radius: 13, strength: hovering ? 0.75 : 0.25) }
                        .shadow(color: .black.opacity(0.20), radius: 8, y: 4)
                }.buttonStyle(ArtworkButtonStyle()).accessibilityLabel("Open \(title)")
                if let onFollow {
                    Button(action: onFollow) {
                        Image(systemName: followed ? "checkmark" : "plus")
                            .font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
                            .frame(width: 29, height: 29).background(.black.opacity(0.65), in: Circle())
                    }.buttonStyle(.plain).padding(8).help(followed ? "Already in library" : "Add to watching")
                }
                if let badge {
                    VStack { Spacer(); HStack { Text(badge).font(.system(size: 10, weight: .semibold)).padding(6).background(.black.opacity(0.7), in: Capsule()); Spacer() } }
                        .foregroundStyle(.white).padding(8).allowsHitTesting(false)
                }
            }.onHover { hovering = $0 }
            Button(action: onOpen) {
                Text(title).font(.system(size: 13, weight: .semibold)).lineLimit(2)
                    .multilineTextAlignment(.leading).frame(maxWidth: .infinity, minHeight: 34, alignment: .topLeading)
            }.buttonStyle(.plain)
            if !subtitle.isEmpty { Text(subtitle).font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary).lineLimit(1) }
        }.frame(width: width, alignment: .leading)
            .contextMenu {
                Button("Copy title") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(title, forType: .string)
                }
            }
    }
}

@MainActor final class AnimeBrowseState: ObservableObject {
    @Published var search = ""
    @Published var genres: Set<String> = []
    @Published var format = ""
    @Published var sort = "POPULARITY_DESC"
    @Published var airingOnly = false
    @Published var featureIndex = 0
}

struct DiscoveryHome: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var look: Appearance
    @ObservedObject var discovery: DiscoveryStore
    @ObservedObject var browseState: AnimeBrowseState
    var scrollMemory: ScrollMemory? = nil
    let openSeries: (UUID) -> Void
    var openCatalog: ((DiscoveryAnime) -> Void)? = nil
    @State private var preview: DiscoveryAnime?
    @State private var searchingNow = false
    @State private var showingGenres = false
    @State private var showingFilters = false
    @FocusState private var browseFocused: Bool
    private var search: String { browseState.search }
    private var genres: Set<String> { browseState.genres }
    private var format: String { browseState.format }
    private var sort: String { browseState.sort }
    private var airingOnly: Bool { browseState.airingOnly }
    private let genreOptions = ["Action", "Adventure", "Comedy", "Drama", "Fantasy", "Horror", "Mystery", "Romance", "Sci-Fi", "Slice of Life", "Sports", "Supernatural", "Thriller", "Music", "Mecha", "Psychological"]
    private let sorts = [("Popular", "POPULARITY_DESC"), ("Trending", "TRENDING_DESC"), ("Top rated", "SCORE_DESC"), ("Newest", "START_DATE_DESC")]
    private var searching: Bool { !search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !genres.isEmpty || !format.isEmpty || airingOnly }
    private var feature: DiscoveryAnime? {
        guard !discovery.trending.isEmpty else { return nil }
        return discovery.trending[browseState.featureIndex % discovery.trending.count]
    }
    private var searchTaskKey: String {
        let filters = genres.sorted().joined(separator: ",")
        return [search, filters, format, sort, String(airingOnly)].joined(separator: "|")
    }
    var body: some View {
        scrollContent
        .task { if !Store.isDesignDemo { await discovery.load(api: store.api, followed: store.library.series) } }
        .task(id: searchTaskKey) {
            guard searching else { searchingNow = false; return }
            searchingNow = true
            discovery.results = discovery.localMatches(search, genres: genres, format: format, airingOnly: airingOnly)
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled else { return }
            await discovery.search(api: store.api, text: search, genres: genres.sorted(), format: format, sort: sort, airing: airingOnly)
            if !Task.isCancelled { searchingNow = false }
        }
        .onChange(of: store.library.series.count) { _, _ in
            Task { await discovery.loadSchedule(api: store.api, followed: store.library.series) }
        }
        .sheet(item: $preview) { item in
            ExploreTitleView(item: item, openSeries: { id in preview = nil; openSeries(id) })
        }
    }
    private func showCatalog(_ item: DiscoveryAnime) {
        if let openCatalog { openCatalog(item) } else { preview = item }
    }
    private var scrollContent: some View {
        VStack(spacing: 0) {
            ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                if let issue = discovery.issue {
                    Label(issue, systemImage: "wifi.exclamationmark").font(.caption).foregroundStyle(.secondary)
                }
                if searching { searchResults } else { homeShelves }
                if discovery.loading && discovery.trending.isEmpty {
                    ProgressView("Loading discovery…").frame(maxWidth: .infinity).padding(30)
                }
                if searching && discovery.prefixResultsFromTaizen {
                    Link("Search results from Taizen", destination: URL(string: "https://taizen.moe")!)
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    Text("Catalog and artwork · AniList").font(.caption).foregroundStyle(.secondary)
                }
            }.padding(.horizontal, 22).padding(.top, 12).padding(.bottom, 84)
                .frame(maxWidth: 1500).frame(maxWidth: .infinity)
                .background { ScrollPositionReader(memory: scrollMemory) }
            }
        }
    }
    private var discoveryHeading: some View {
                HStack(alignment: .center) {
                    HStack(spacing: 9) {
                        Text("DISCOVER").font(.system(size: 10, weight: .bold)).tracking(1.2).foregroundStyle(look.style.accent)
                        Text("Explore anime").font(.system(size: 20, weight: .semibold)).tracking(-0.5)
                    }
                    Spacer()
                    Button { Task { await discovery.load(api: store.api, followed: store.library.series, force: true) } } label: {
                        Image(systemName: "arrow.clockwise")
                    }.buttonStyle(GlowButtonStyle(compact: true)).help("Refresh discovery")
                }
    }
    @ViewBuilder private var searchResults: some View {
                    HStack {
                        Text("Browse results").font(.system(size: 22, weight: .semibold))
                        Spacer()
                        if searchingNow { ProgressView().controlSize(.small) }
                        Menu { ForEach(sorts, id: \.1) { entry in Button(entry.0) { browseState.sort = entry.1 } } }
                        label: { Label(sorts.first { $0.1 == sort }?.0 ?? "Sort", systemImage: "arrow.up.arrow.down") }
                            .menuStyle(.borderlessButton).fixedSize()
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 190), spacing: 20)], alignment: .leading, spacing: 22) {
                        ForEach(discovery.results) { item in card(item, width: 150) }
                    }
                    if let issue = discovery.searchIssue {
                        Label(issue, systemImage: "wifi.exclamationmark").font(.caption).foregroundStyle(.secondary)
                        Button("Retry search") {
                            Task {
                                await discovery.search(api: store.api, text: search, genres: genres.sorted(), format: format, sort: sort, airing: airingOnly)
                            }
                        }.buttonStyle(GlowButtonStyle())
                    }
                    if !searchingNow && discovery.results.isEmpty && discovery.searchIssue == nil {
                        Text("No matching titles. Try a different filter.").foregroundStyle(.secondary)
                    }
                    if discovery.hasMore && !searchingNow {
                        HStack {
                            Spacer()
                            Button {
                                Task { await discovery.more(api: store.api, text: search, genres: genres.sorted(), format: format, sort: sort, airing: airingOnly) }
                            } label: {
                                if discovery.loadingMore { ProgressView().controlSize(.small) }
                                else { Label("Load more", systemImage: "arrow.down") }
                            }.buttonStyle(GlowButtonStyle()).disabled(discovery.loadingMore)
                            Spacer()
                        }
                    }
    }
    @ViewBuilder private var homeShelves: some View {
                    if let feature { hero(feature) }
                    if !continueItems.isEmpty { continueWatching }
                    if !discovery.schedule.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            sectionHeading("Coming up in your library", subtitle: "NEXT AIRINGS")
                            ForEach(discovery.schedule.prefix(3)) { item in
                                if let next = item.nextAiringEpisode {
                                    Button { showCatalog(item) } label: {
                                        HStack {
                                            Image(systemName: "calendar").foregroundStyle(look.style.accent)
                                            Text(item.name).font(.system(size: 13, weight: .semibold))
                                            Spacer()
                                            Text("Episode \(next.episode)").font(.caption.weight(.semibold))
                                            Text(Date(timeIntervalSince1970: Double(next.airingAt)), style: .relative).font(.caption).foregroundStyle(.secondary)
                                        }.padding(14).librarySurface(radius: 12)
                                    }.buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    shelf("Trending now", subtitle: "POPULAR THIS WEEK", items: discovery.trending)
                    shelf("Popular airing", subtitle: "CURRENT SERIES", items: discovery.airing)
                    shelf("Top rated", subtitle: "COMMUNITY SCORES", items: discovery.popular)
                    shelf("Recently updated", subtitle: "CATALOG UPDATES", items: discovery.recent)
    }
    private var controls: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("", text: $browseState.search,
                      prompt: Text("Search anime").foregroundStyle(look.style.foreground.opacity(0.65)))
                .textFieldStyle(.plain)
                .foregroundStyle(look.style.foreground)
                .focused($browseFocused)
                .frame(maxWidth: .infinity, minHeight: 28)
            if !search.isEmpty { Button { browseState.search = "" } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.plain) }
            Rectangle().fill(look.style.foreground.opacity(0.15)).frame(width: 1, height: 24)
            Button { showingGenres.toggle(); showingFilters = false } label: {
                Label(genres.isEmpty ? "Genres" : "Genres · \(genres.count)", systemImage: "line.3.horizontal.decrease")
                    .frame(minWidth: 100)
            }
            .buttonStyle(.plain).contentShape(Rectangle())
            .popover(isPresented: $showingGenres, arrowEdge: .bottom) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Genres").font(.headline).padding(.bottom, 4)
                        ForEach(genreOptions, id: \.self) { genre in
                            Button {
                                if genres.contains(genre) { browseState.genres.remove(genre) }
                                else { browseState.genres.insert(genre) }
                            } label: {
                                HStack { Text(genre); Spacer(); if genres.contains(genre) { Image(systemName: "checkmark") } }
                                    .frame(maxWidth: .infinity, alignment: .leading).padding(6)
                            }.buttonStyle(.plain).contentShape(Rectangle())
                        }
                        if !genres.isEmpty { Button("Clear genres") { browseState.genres = [] }.padding(6) }
                    }.padding(12)
                }.frame(width: 210, height: 350)
            }
            Button { showingFilters.toggle(); showingGenres = false } label: {
                Label(format.isEmpty ? "Filters" : format, systemImage: "slider.horizontal.3")
                    .frame(minWidth: 100)
            }
            .buttonStyle(.plain).contentShape(Rectangle())
            .popover(isPresented: $showingFilters, arrowEdge: .bottom) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Filters").font(.headline)
                    Picker("Format", selection: $browseState.format) {
                        Text("All formats").tag("")
                        ForEach([("TV series", "TV"), ("Movie", "MOVIE"), ("OVA", "OVA"), ("ONA", "ONA"), ("Special", "SPECIAL")], id: \.1) { entry in
                            Text(entry.0).tag(entry.1)
                        }
                    }
                    Toggle("Currently airing only", isOn: $browseState.airingOnly)
                }.padding(14).frame(width: 240)
            }
        }.font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 12).padding(.vertical, 7).librarySurface(radius: 12)
    }
    private func hero(_ item: DiscoveryAnime) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .bottomLeading) {
                RemoteArtwork(url: item.bannerImage ?? item.coverImage.best, maxPixels: 2560)
                    .frame(width: geo.size.width, height: geo.size.height).clipped()
                LinearGradient(colors: [.black.opacity(0.18), .black.opacity(0.80)], startPoint: .top, endPoint: .bottom)
                LinearGradient(colors: [.black.opacity(0.58), .clear], startPoint: .leading, endPoint: .trailing)
                VStack(alignment: .leading, spacing: 9) {
                    Text("FEATURED SERIES").font(.system(size: 10, weight: .bold)).tracking(2.2).foregroundStyle(.white.opacity(0.8))
                    TitleArtwork(title: item.title.native ?? item.name, id: .anime(item))
                    if let native = item.title.native, native != item.name {
                        Text(item.name).font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.82)).textSelection(.enabled)
                    }
                    Text((item.genres ?? []).prefix(4).joined(separator: "  ·  ")).font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.8))
                    HStack(spacing: 9) {
                        Button { showCatalog(item) } label: { Label("View details", systemImage: "info.circle") }
                            .buttonStyle(GlowButtonStyle(prominent: true))
                        Button { if let id = store.followedID(item) { openSeries(id) } else { store.followDiscovery(item) } } label: {
                            Label(store.followedID(item) == nil ? "Add to library" : "In library", systemImage: store.followedID(item) == nil ? "plus" : "checkmark")
                        }.buttonStyle(GlowButtonStyle()).disabled(item.idMal == nil)
                    }.padding(.top, 3)
                }.padding(24)
                if discovery.trending.count > 1 {
                    VStack { FeaturedNavigation(previous: {
                        browseState.featureIndex = (browseState.featureIndex % discovery.trending.count + discovery.trending.count - 1) % discovery.trending.count
                    }, next: { browseState.featureIndex = (browseState.featureIndex + 1) % discovery.trending.count }); Spacer() }
                }
            }.clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous)).overlay { ArtworkOutline(radius: 20) }
                .overlay { LiquidRim(radius: 20, strength: 0.65) }
                .modifier(ArtworkHalo(radius: 20))
        }.frame(height: 295).padding(.vertical, 16)
    }
    private func sectionHeading(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(subtitle).font(CairoDesign.TypeStyle.section).tracking(1.3).foregroundStyle(look.style.accent)
            Text(title).font(.system(size: 21, weight: .semibold)).tracking(-0.5)
        }
    }
    private func card(_ item: DiscoveryAnime, width: CGFloat = 154) -> some View {
        PosterCard(title: item.name, artwork: item.coverImage.best,
                   subtitle: [item.averageScore.map { "★ \($0)%" }, item.formatLabel].compactMap { $0 }.joined(separator: "  ·  "),
                   width: width, badge: item.status == "RELEASING" ? "Airing" : nil,
                   followed: store.followedID(item) != nil, onOpen: { showCatalog(item) },
                   onFollow: item.idMal == nil ? nil : {
                       if let id = store.followedID(item) { openSeries(id) } else { store.followDiscovery(item) }
                   })
    }
    @ViewBuilder private func shelf(_ title: String, subtitle: String, items: [DiscoveryAnime]) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 15) {
                sectionHeading(title, subtitle: subtitle)
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: 16) {
                        ForEach(items) { item in card(item).modifier(ShelfScrollFeedback()) }
                    }.modifier(ShelfGlowSpace())
                }.scrollIndicators(.hidden).padding(.horizontal, -20)
            }
        }
    }
    private struct ContinueItem: Identifiable {
        let series: Series; let episode: Episode; let progress: PlaybackProgress
        var id: String { "\(series.id)-\(episode.number)" }
    }
    private var continueItems: [ContinueItem] {
        store.library.series.flatMap { series in
            series.downloads.compactMap { ep -> ContinueItem? in
                guard !ep.watched, let p = ep.playback, p.position > 0, p.fraction < 0.95, store.videoURL(ep) != nil else { return nil }
                return ContinueItem(series: series, episode: ep, progress: p)
            }
        }.sorted { $0.progress.updated > $1.progress.updated }
    }
    private var continueWatching: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeading("Continue watching", subtitle: "PICK UP WHERE YOU LEFT OFF")
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 16) {
                    ForEach(continueItems) { item in
                        VStack(alignment: .leading, spacing: 7) {
                            Button {
                                openSeries(item.series.id)
                                store.playPreferred(item.episode, series: item.series)
                            } label: {
                                ZStack {
                                    EpisodeThumbnail(series: item.series, video: store.videoURL(item.episode), width: 230, height: 130)
                                    Image(systemName: "play.circle.fill").font(.system(size: 34)).foregroundStyle(.white)
                                }.clipShape(RoundedRectangle(cornerRadius: 12)).overlay { ArtworkOutline(radius: 12) }
                            }.buttonStyle(.plain)
                                .accessibilityLabel("Play \(item.series.title), episode \(item.episode.number)")
                            ProgressView(value: item.progress.fraction)
                            Button { openSeries(item.series.id) } label: { Text(item.series.title).font(.callout.weight(.semibold)).lineLimit(1) }.buttonStyle(.plain)
                            Text("Episode \(item.episode.number) · \(Int(item.progress.fraction * 100))%").font(.caption).foregroundStyle(.secondary)
                        }.frame(width: 230, alignment: .leading)
                    }
                }
            }.scrollIndicators(.hidden)
        }
    }
}

struct ExploreTitleView: View {
    let item: DiscoveryAnime
    let openSeries: (UUID) -> Void
    var body: some View {
        RelatedAnimePage(item: item, openSeries: openSeries)
    }
}
