import SwiftUI
import WebKit
import AppKit

private struct EpisodePreview: View {
    let series: Series
    let video: URL?
    @State private var frame: NSImage?
    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color(hex: 0x171719)
                if let frame {
                    Image(nsImage: frame).resizable().scaledToFill()
                } else {
                    LocalPoster(series: series).frame(width: geo.size.width, height: geo.size.height)
                        .blur(radius: 35).opacity(0.55)
                }
                LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .center, endPoint: .bottom)
            }.frame(width: geo.size.width, height: geo.size.height).clipped()
        }.task(id: video) {
            frame = nil
            if let video, let url = await EpisodeThumbnailCache.shared.imageURL(for: video), !Task.isCancelled {
                frame = NSImage(contentsOf: url)
            }
        }
    }
}

private enum EpisodeLayout: String, CaseIterable {
    case cards, list, compact
    var icon: String {
        switch self {
        case .cards: "square.grid.2x2"
        case .list: "list.bullet"
        case .compact: "square.grid.3x3"
        }
    }
}

struct DetailView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var look: Appearance
    @EnvironmentObject var mode: WindowMode
    let series: Series
    var catalog: DiscoveryAnime? = nil
    var openRelated: ((UUID) -> Void)? = nil
    var openCatalog: ((DiscoveryAnime) -> Void)? = nil
    var openGenre: ((String) -> Void)? = nil
    var active = true
    var scrollMemory: ScrollMemory? = nil
    @State private var extras: AnimePageExtras?
    @State private var extrasIssue: String?
    @State private var extrasRetry = UUID()
    @State private var related: DiscoveryAnime?
    @State private var selection: Int?
    @State private var query = ""
    @State private var localOnly = false
    @State private var showAllEpisodes = false
    @State private var showReleases = false
    @State private var editing = false
    @State private var deleting = false
    @State private var detailError: String?
    @State private var episodeInfoRetry = UUID()
    @State private var episodePage = 0
    @State private var episodeLayout: EpisodeLayout = .cards
    @State private var trailerOpen = false
    @State private var showAddForDownload = false
    @AppStorage("player.lightsOff") private var lightsOff = false
    private var inlineItem: PlayerItem? {
        guard active, !mode.playerDetached, store.playerItem?.seriesID == series.id else { return nil }
        return store.playerItem
    }
    private var resumeEpisode: Episode? {
        let playable = series.downloads.filter { store.videoURL($0) != nil }
        if let partial = playable.filter({ ($0.playback?.position ?? 0) > 0 && ($0.playback?.fraction ?? 1) < 0.95 })
            .max(by: { ($0.playback?.updated ?? .distantPast) < ($1.playback?.updated ?? .distantPast) }) { return partial }
        return playable.filter { !$0.watched }.min(by: { $0.number < $1.number })
            ?? playable.max(by: { $0.number < $1.number })
    }
    private var contentBrightness: Double { lightsOff && store.playerItem?.seriesID == series.id ? 0.22 : 1 }
    private var accent: Color { look.style.accent }
    private var number: Int {
        selection ?? series.downloads.filter { !$0.watched }.sorted { $0.number < $1.number }.first?.number ??
            (series.watchStatus == "completed" ? series.downloads.map(\.number).max() : nil) ?? series.nextEpisode
    }
    private func episode(_ n: Int) -> Episode {
        series.downloads.first { $0.number == n } ?? Episode(number: n, title: "", hash: "")
    }
    private var info: EpisodeInfo? { store.episodeInfo[store.infoKey(series, number)] }
    private var details: AnimeDetails? { store.animeDetails[series.malID] }
    private var nativeTitle: String? {
        let value = catalog?.title.native ?? details?.title_japanese
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
        return value
    }
    private func title(_ n: Int) -> String {
        store.episodeInfo[store.infoKey(series, n)]?.title ?? store.episodeTitles[store.infoKey(series, n)] ?? "Episode \(n)"
    }
    private var numbers: [Int] {
        let catalog = (store.catalogEpisodes[series.malID] ?? []).map(\.mal_id)
        let count = min(max(series.totalEpisodes ?? 0, 0), 5000)
        let listed = count > 0 ? Array(1...count) : []
        let all = Set(catalog + listed + series.downloads.map(\.number) + (self.catalog == nil ? [series.nextEpisode] : []))
        return all.filter { n in
            (showAllEpisodes || localOnly || !query.isEmpty || n == number) &&
            (!localOnly || store.videoURL(episode(n)) != nil) &&
            (query.isEmpty || title(n).localizedCaseInsensitiveContains(query) || String(n) == query)
        }.sorted()
    }
    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    MediaHeroMarker()
                    if inlineItem != nil {
                        HStack(spacing: 18) {
                            Button("Overview", systemImage: "text.alignleft") { reader.scrollTo("overview", anchor: .top) }
                            Button("Episodes", systemImage: "list.bullet") { reader.scrollTo("episodes", anchor: .top) }
                            Button("Comments", systemImage: "bubble.left.and.bubble.right") { reader.scrollTo("comments", anchor: .top) }
                        }
                        .buttonStyle(GlowButtonStyle(compact: true))
                    }
                    seriesPanel.id("overview").opacity(contentBrightness)
                    extrasPanel.opacity(contentBrightness)
                    if !series.malID.isEmpty || !series.downloads.isEmpty {
                        episodePanel.opacity(contentBrightness).id("episodes")
                        episodeGrid.opacity(contentBrightness)
                    }
                    CommunityComments(series: series, episode: number)
                        .opacity(contentBrightness).id("comments")
                    if catalog == nil { releasePanel }
                }.padding(.horizontal, 22).padding(.bottom, 84)
                    .textSelection(.enabled)
                    .background { ScrollPositionReader(memory: scrollMemory) }
            }
            .mediaDetailHeader(
                title: nativeTitle ?? series.title,
                artworkID: .anime(mal: Int(series.malID), aniList: catalog?.id),
                subtitle: [nativeTitle == nil ? nil : series.title,
                           catalog?.formatLabel ?? details?.type,
                           catalog?.seasonYear.map(String.init) ?? details?.year.map(String.init)]
                    .compactMap { $0 }.joined(separator: " · "),
                playing: inlineItem != nil
            ) {
                if let banner = series.bannerURL { RemoteArtwork(url: banner, maxPixels: 1200) }
                else { LocalPoster(series: series) }
            }
            .onChange(of: inlineItem?.id, initial: true) { _, _ in
                if let item = inlineItem { selection = item.episode.number }
            }
            .onChange(of: store.releases.count) { _, count in
                if count > 0 { showReleases = true; reader.scrollTo("releases", anchor: .top) }
            }
            .confirmationDialog("Add this anime to your library before downloading?", isPresented: $showAddForDownload, titleVisibility: .visible) {
                Button("Add to library and find episode") {
                    guard let catalog else { return }
                    store.followDiscovery(catalog)
                    if let id = store.followedID(catalog) { openRelated?(id) }
                    Task { await store.refresh() }
                }
            } message: {
                Text("Cairo saves episode transfers and local playback under a library title.")
            }
        }
        .task(id: series.malID) {
            guard !Store.isDesignDemo else { return }
            async let metadata: Void = store.loadAnimeDetails(series)
            await store.loadEpisodeTitles(series)
            await metadata
            if series.bannerURL == nil, let id = Int(series.malID),
               let item = try? await store.api.discovery(ids: [id]).first,
               let banner = item.bannerImage,
               let index = store.library.series.firstIndex(where: { $0.id == series.id }) {
                store.library.series[index].bannerURL = banner
                store.save()
            }
        }
        .task(id: "\(series.malID)-\(extrasRetry)") {
            guard !Store.isDesignDemo, let id = Int(series.malID), id > 0 else { return }
            extras = nil; extrasIssue = nil
            do {
                let result = try await store.api.pageExtras(malID: id)
                if !Task.isCancelled { extras = result }
            } catch {
                if !Task.isCancelled { extrasIssue = error.localizedDescription }
            }
        }
        .task(id: series.id) {
            guard !Store.isDesignDemo, catalog == nil else { return }
            // Fetch descriptions for downloaded episodes gradually, respecting the shared API gate.
            for episode in series.downloads.sorted(by: { $0.number < $1.number }) {
                guard !Task.isCancelled else { return }
                if store.videoURL(episode) != nil {
                    _ = try? await store.loadEpisodeInfo(series, number: episode.number)
                }
            }
        }
        .sheet(item: $related) { item in
            RelatedAnimePage(item: item, openSeries: { id in
                related = nil
                openRelated?(id)
            }, openGenre: openGenre)
        }
        .task(id: "\(series.malID)-\(number)-\(episodeInfoRetry)") {
            guard !Store.isDesignDemo else { return }
            detailError = nil
            do { _ = try await store.loadEpisodeInfo(series, number: number) }
            catch { if !Task.isCancelled { detailError = error.localizedDescription } }
        }
        .task(id: "prewarm-\(series.id)-\(number)") {
            guard active, !Store.isDesignDemo, let video = store.videoURL(episode(number)) else { return }
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled, !store.preparingPlayback else { return }
            await InlineMediaPreparation.shared.prewarm(video)
        }
        .sheet(isPresented: $editing) { SeriesEditor(existing: series) }
        .confirmationDialog("Stop following \(series.title)?", isPresented: $deleting, titleVisibility: .visible) {
            Button("Stop following", role: .destructive) {
                store.library.series.removeAll { $0.id == series.id }
                store.selected = store.library.series.first?.id; store.releases = []; store.save()
            }
        }
    }
    private var preview: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottomLeading) {
                if let banner = series.bannerURL {
                    RemoteArtwork(url: banner, maxPixels: 2560).frame(width: geo.size.width, height: geo.size.height).clipped()
                } else {
                    LocalPoster(series: series).frame(width: geo.size.width, height: geo.size.height)
                        .clipped().blur(radius: 18)
                }
                LinearGradient(colors: [.black.opacity(0.08), .black.opacity(0.35), .black.opacity(0.88)],
                               startPoint: .topTrailing, endPoint: .bottomLeading)
                VStack(alignment: .leading, spacing: 8) {
                    Text("SERIES COLLECTION").font(.system(size: 10, weight: .semibold)).tracking(1.8)
                        .foregroundStyle(.white.opacity(0.72))
                    Text(series.title).font(.system(size: 32, weight: .semibold)).tracking(-1)
                        .lineLimit(2)
                    if catalog == nil {
                        Text("Episode \(number)  ·  \(title(number))")
                            .font(.system(size: 14, weight: .medium)).foregroundStyle(.white.opacity(0.78))
                    } else {
                        Text([catalog?.formatLabel, catalog?.seasonYear.map(String.init)].compactMap { $0 }.joined(separator: "  ·  "))
                            .font(.system(size: 14, weight: .medium)).foregroundStyle(.white.opacity(0.78))
                    }
                }.padding(26)
            }.foregroundStyle(.white).frame(width: geo.size.width, height: geo.size.height)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous)).overlay { ArtworkOutline(radius: 18) }
                .overlay { LiquidRim(radius: 18, strength: 0.65) }
        }.frame(height: 340)
    }
    private var episodePanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("\(number). \(title(number))").font(.title2.bold())
                Button("Browse episodes", systemImage: "list.bullet") { showAllEpisodes = true }
                    .buttonStyle(GlowButtonStyle(compact: true))
                Spacer()
                if store.videoURL(episode(number)) != nil {
                    Button("Play episode", systemImage: "play.fill") {
                        store.playPreferred(episode(number), series: series)
                    }.buttonStyle(GlowButtonStyle(prominent: true))
                    Menu {
                        Button("Play in Cairo") { store.play(episode(number)) }
                    } label: { Image(systemName: "ellipsis.circle") }
                        .menuStyle(.borderlessButton).fixedSize()
                }
                if catalog == nil {
                    Button("Link local file") { store.linkLocalEpisode(series: series, number: number) }
                        .buttonStyle(GlowButtonStyle(compact: true))
                }
                if let record = series.downloads.first(where: { $0.number == number }) {
                    if let progress = record.playback, !record.watched { Label("\(Int(progress.fraction * 100))% saved", systemImage: "clock").font(.caption).foregroundStyle(accent) }
                    if record.watched { Label("Watched", systemImage: "checkmark.circle.fill").foregroundStyle(.green).font(.caption) }
                    else { Button("Mark watched") { Task { await store.markWatched(record, series: series) } }.buttonStyle(GlowButtonStyle(compact: true)) }
                }
            }
            if let transfer = store.torrents.first(where: { $0.hash.caseInsensitiveCompare(episode(number).hash) == .orderedSame }) {
                HStack {
                    ProgressView(value: min(1, max(0, transfer.progress))).tint(accent)
                    TransferControls(items: [transfer])
                }
            }
            if let aired = info?.aired { Label(String(aired.prefix(10)), systemImage: "calendar").font(.caption).foregroundStyle(.secondary) }
            if let synopsis = info?.synopsis, !synopsis.isEmpty {
                Text(synopsis).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
            } else if let detailError {
                HStack {
                    Text(detailError).font(.caption).foregroundStyle(.secondary)
                    Button("Retry episode details") { episodeInfoRetry = UUID() }
                        .buttonStyle(GlowButtonStyle(compact: true))
                }
            } else {
                Text("No description available for this episode.").font(.caption).foregroundStyle(.secondary)
            }
        }.padding(18).frame(maxWidth: .infinity, alignment: .leading).librarySurface(radius: 12)
    }
    private var pageCount: Int { max(1, (numbers.count + 19) / 20) }
    private var visibleNumbers: [Int] {
        let start = min(episodePage, pageCount - 1) * 20
        return Array(numbers.dropFirst(start).prefix(20))
    }
    private var episodeGrid: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                CairoSectionTitle(title: "Episodes")
                Text("\(numbers.count)").font(.caption).foregroundStyle(.secondary)
                Button(showAllEpisodes ? "Show current" : "Show all", systemImage: showAllEpisodes ? "line.3.horizontal.decrease" : "square.grid.2x2") {
                    showAllEpisodes.toggle(); episodePage = 0
                }.buttonStyle(GlowButtonStyle(compact: true))
                Spacer()
                Picker("Episode range", selection: $episodePage) {
                    ForEach(0..<(numbers.isEmpty ? 0 : pageCount), id: \.self) { page in
                        let start = page * 20
                        Text("\(numbers[start])–\(numbers[min(start + 19, numbers.count - 1)])")
                            .tag(page)
                    }
                }.labelsHidden().frame(width: 105).disabled(numbers.isEmpty)
                TextField("Filter episodes", text: $query).textFieldStyle(.roundedBorder).frame(maxWidth: 160)
                Toggle("Local only", isOn: $localOnly).toggleStyle(MagneticSwitchStyle()).controlSize(.small)
                Picker("Episode layout", selection: $episodeLayout) {
                    ForEach(EpisodeLayout.allCases, id: \.self) { layout in
                        Image(systemName: layout.icon).tag(layout)
                    }
                }.pickerStyle(.segmented).labelsHidden().frame(width: 100)
            }
            if numbers.isEmpty { Text("No matching episodes.").foregroundStyle(.secondary) }
            else if episodeLayout == .cards {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 265), spacing: 10)], spacing: 10) {
                    ForEach(visibleNumbers, id: \.self) { episodeCard($0) }
                }
            } else if episodeLayout == .list {
                VStack(spacing: 5) {
                    ForEach(visibleNumbers, id: \.self) { n in
                        Button { selection = n } label: {
                            HStack {
                                Text("EP \(n)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                                Text(title(n)).font(.callout.weight(.medium))
                                Spacer()
                                if store.videoURL(episode(n)) != nil { Image(systemName: "play.circle") }
                            }.padding(9).background(accent.opacity(number == n ? 0.18 : 0.035), in: RoundedRectangle(cornerRadius: 8))
                        }.buttonStyle(.plain)
                    }
                }
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 55), spacing: 6)], spacing: 6) {
                    ForEach(visibleNumbers, id: \.self) { n in
                        Button { selection = n } label: {
                            Text("\(n)").font(.callout.monospacedDigit()).frame(maxWidth: .infinity).padding(8)
                                .background(accent.opacity(number == n ? 0.25 : 0.04), in: RoundedRectangle(cornerRadius: 8))
                        }.buttonStyle(.plain).help(title(n))
                    }
                }
            }
        }.padding(16).librarySurface(radius: 12)
            .onChange(of: query) { _, _ in episodePage = 0 }
            .onChange(of: localOnly) { _, _ in episodePage = 0 }
            .onChange(of: pageCount) { _, count in episodePage = min(episodePage, count - 1) }
    }
    private func episodeCard(_ n: Int) -> some View {
                    VStack(spacing: 0) {
                        Button { selection = n } label: {
                            HStack(alignment: .top, spacing: 10) {
                                ZStack(alignment: .bottomLeading) {
                                    EpisodeThumbnail(series: series, video: store.videoURL(episode(n)), width: 110, height: 64)
                                    Text("EP \(n)").font(.system(size: 9, weight: .bold)).padding(4)
                                        .background(.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 4)).padding(3).foregroundStyle(.white)
                                }
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(title(n)).font(.system(size: 12, weight: .semibold)).lineLimit(2)
                                    if let synopsis = store.episodeInfo[store.infoKey(series, n)]?.synopsis, !synopsis.isEmpty {
                                        Text(synopsis).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(3)
                                    } else {
                                        Text(store.videoURL(episode(n)) != nil ? "Local video" : "Episode \(n)")
                                            .font(.system(size: 11)).foregroundStyle(.secondary)
                                    }
                                }.frame(maxWidth: .infinity, alignment: .leading)
                            }.frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
                            .contentShape(Rectangle())
                        }.buttonStyle(.plain)
                        if let transfer = store.torrents.first(where: { $0.hash.caseInsensitiveCompare(episode(n).hash) == .orderedSame }) {
                            HStack(spacing: 6) {
                                ProgressView(value: min(1, max(0, transfer.progress))).tint(accent)
                                Text("\(Int(transfer.progress * 100))%").font(.caption2).monospacedDigit()
                                TransferControls(items: [transfer])
                            }.padding(.top, 6)
                        }
                        if store.videoURL(episode(n)) != nil {
                            HStack {
                                Spacer()
                                Button("Play", systemImage: "play.fill") {
                                    store.playPreferred(episode(n), series: series)
                                }.buttonStyle(GlowButtonStyle(compact: true))
                                Menu {
                                    Button("Play in Cairo") { store.play(episode(n)) }
                                } label: { Image(systemName: "ellipsis.circle") }
                                    .menuStyle(.borderlessButton).fixedSize()
                            }.padding(.top, 6)
                        }
                    }.padding(9).frame(maxWidth: .infinity, alignment: .leading)
                        .background(accent.opacity(number == n ? 0.18 : 0.025), in: RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(number == n ? accent : .white.opacity(0.08), lineWidth: 1))
                        .contextMenu {
                            if store.videoURL(episode(n)) != nil {
                                Button("Play episode") { store.playPreferred(episode(n), series: series) }
                                Button("Play in Cairo") { store.play(episode(n)) }
                            }
                            if catalog == nil {
                                Button("Link local file") { store.linkLocalEpisode(series: series, number: n) }
                            }
                        }
    }
    private var seriesPanel: some View {
        HStack(alignment: .top, spacing: 18) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    if let catalog {
                        if let id = store.followedID(catalog), let openRelated {
                            Button("Open in library") { openRelated(id) }
                        } else {
                            Button("Add to library", systemImage: "plus") { store.followDiscovery(catalog) }
                                .disabled(catalog.idMal == nil)
                        }
                        if store.followedID(catalog) == nil {
                            Button("Find downloads", systemImage: "arrow.down.circle") { showAddForDownload = true }
                                .disabled(catalog.idMal == nil)
                        }
                    }
                    if catalog == nil { Button("Edit show") { editing = true } }
                    if let resumeEpisode {
                        Button("Continue watching · Ep \(resumeEpisode.number)", systemImage: "play.fill") {
                            store.playPreferred(resumeEpisode, series: series)
                        }
                    }
                    if youtubeTrailerID != nil {
                        Button(trailerOpen ? "Close trailer" : "Watch trailer", systemImage: "play.rectangle") {
                            trailerOpen.toggle()
                        }
                    } else if let url = extras?.trailerURL ?? details?.trailer?.url.flatMap(URL.init(string:)), url.scheme == "https" {
                        Link(destination: url) { Label("Watch trailer", systemImage: "play.rectangle") }
                    }
                }.buttonStyle(GlowButtonStyle(compact: true))
                if trailerOpen, let trailerID = youtubeTrailerID {
                    YouTubeTrailerView(id: trailerID)
                        .frame(maxWidth: .infinity).frame(height: 300)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .accessibilityLabel("Trailer for \(series.title)")
                    if let url = URL(string: "https://www.youtube.com/watch?v=\(trailerID)") {
                        Link(destination: url) {
                            Label("Open trailer on YouTube if embedding is unavailable", systemImage: "arrow.up.right.square")
                        }
                        .font(.caption)
                    }
                }
                if let genres = details?.genres {
                    HStack { ForEach(genres, id: \.name) { genre in
                        Button(genre.name) { openGenre?(genre.name) }
                            .font(.caption.weight(.semibold)).padding(.horizontal, 9).padding(.vertical, 5)
                            .background(accent.opacity(0.22), in: Capsule())
                            .buttonStyle(.plain).help("Explore \(genre.name) anime")
                    } }
                }
                if let synopsis = details?.synopsis, !synopsis.isEmpty {
                    Text(synopsis).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                        .padding(12).frame(maxWidth: .infinity, alignment: .leading).background(.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 9))
                } else if details == nil {
                    HStack {
                        Text("Show information is unavailable or still loading.").font(.caption).foregroundStyle(.secondary)
                        Button("Retry") { Task { await store.loadAnimeDetails(series) } }.font(.caption)
                    }
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 175), alignment: .leading)], alignment: .leading, spacing: 10) {
                    fact("Format", details?.type)
                    fact("Status", details?.status ?? series.airingLabel)
                    fact("Episodes", details?.episodes.map(String.init) ?? series.totalEpisodes.map(String.init))
                    fact("Duration", details?.duration)
                    fact("Season", [details?.season?.capitalized, details?.year.map(String.init)].compactMap { $0 }.joined(separator: " "))
                    fact("Studio", details?.studios?.map(\.name).joined(separator: ", "))
                    fact("Rating", details?.score.map { String(format: "%.0f / 100", $0 * 10) })
                    fact("Start date", displayDate(details?.aired?.from))
                    fact("End date", displayDate(details?.aired?.to))
                    fact("Classification", details?.rating)
                }
                HStack {
                    if catalog == nil {
                        Label(series.watchStatus == "completed" ? "Completed" : series.watchStatus == "onHold" ? "On hold" : "Watching", systemImage: "bookmark")
                    }
                    Spacer()
                    if let source = details?.source { Text(source).foregroundStyle(.secondary) }
                    if catalog == nil { Button("Stop following") { deleting = true } }
                }.font(.caption).buttonStyle(GlowButtonStyle(compact: true))
            }
        }.padding(18).frame(maxWidth: .infinity, alignment: .leading).librarySurface(radius: 12)
    }
    private var extrasPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let nodes = extras?.characters?.nodes, !nodes.isEmpty {
                Text("Characters").font(.title3.bold())
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: 12) {
                        ForEach(Array(nodes.enumerated()), id: \.offset) { _, character in
                            VStack(alignment: .leading, spacing: 6) {
                                RemoteArtwork(url: character.image?.large).frame(width: 92, height: 125)
                                    .clipShape(RoundedRectangle(cornerRadius: 9)).overlay { ArtworkOutline(radius: 9) }
                                Text(character.name.full ?? "Unknown").font(.caption.weight(.medium)).lineLimit(2)
                            }.frame(width: 92, alignment: .leading)
                        }
                    }
                }.scrollIndicators(.hidden)
            }
            if let edges = extras?.relations?.edges, !edges.isEmpty {
                relatedShelf("Related entries", items: edges.map(\.node))
            }
            if let nodes = extras?.recommendations?.nodes {
                let items = nodes.compactMap(\.mediaRecommendation)
                if !items.isEmpty { relatedShelf("Recommendations", items: items) }
            }
            if let extrasIssue {
                HStack {
                    Text("Additional information unavailable · \(extrasIssue)").font(.caption).foregroundStyle(.secondary)
                    Button("Retry") { extrasRetry = UUID() }.buttonStyle(GlowButtonStyle(compact: true))
                }
            }
        }
    }
    private func relatedShelf(_ heading: String, items: [DiscoveryAnime]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            CairoSectionTitle(title: heading)
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 12) {
                    ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                        Button { if let openCatalog { openCatalog(item) } else { related = item } } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                RemoteArtwork(url: item.coverImage.best).frame(width: 112, height: 158)
                                    .clipShape(RoundedRectangle(cornerRadius: 10)).overlay { ArtworkOutline(radius: 10) }
                                Text(item.name).font(.caption.weight(.semibold)).lineLimit(2)
                            }.frame(width: 112, alignment: .leading)
                        }.buttonStyle(.plain)
                    }
                }
            }.scrollIndicators(.hidden)
        }
    }
    private func displayDate(_ value: String?) -> String? {
        guard let value else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        guard let date = formatter.date(from: String(value.prefix(10))) else { return nil }
        return date.formatted(date: .abbreviated, time: .omitted)
    }
    @ViewBuilder private func fact(_ label: String, _ value: String?) -> some View {
        if let value, !value.isEmpty {
            HStack(alignment: .top, spacing: 5) { Text(label).foregroundStyle(.secondary); Text(value).fontWeight(.semibold) }.font(.caption)
        }
    }
    private var releasePanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            DisclosureGroup("Release radar and download settings", isExpanded: $showReleases) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Button("Find episode \(series.nextEpisode)", systemImage: "magnifyingglass") { Task { await store.refresh() } }
                            .disabled(store.busy || series.watchStatus == "completed")
                        Toggle("Auto-download", isOn: Binding(get: { series.automatic }, set: { value in
                            var updated = series; updated.automatic = value; store.update(updated)
                        })).disabled(series.watchStatus == "completed" || series.watchStatus == "onHold")
                    }.buttonStyle(GlowButtonStyle(compact: true)).toggleStyle(MagneticSwitchStyle())
                    ForEach(store.releases) { release in
                        HStack {
                            VStack(alignment: .leading) { Text(release.title).font(.caption.weight(.semibold)); ReleaseMetrics(release: release) }
                            Spacer()
                            Button("Download") { Task { await store.download(release, series: series) } }.buttonStyle(GlowButtonStyle(compact: true)).disabled(store.busy)
                            Menu {
                                Button("Open in default torrent app") { store.openTransfer(release, series: series) }
                            } label: { Image(systemName: "ellipsis") }
                            .help("Other transfer options")
                        }.padding(10).librarySurface(radius: 10)
                    }
                    Button("Check torrent status") { Task { await store.refreshTorrents() } }.buttonStyle(GlowButtonStyle(compact: true))
                }.padding(.top, 12)
            }
        }.padding(16).librarySurface(radius: 12).id("releases")
    }
}

private extension DetailView {
    var youtubeTrailerID: String? {
        if let trailer = extras?.trailer, trailer.site?.lowercased() == "youtube",
           let id = trailer.id, Self.validYouTubeID(id) { return id }
        guard let raw = details?.trailer?.url, let url = URLComponents(string: raw),
              ["youtube.com", "www.youtube.com", "youtu.be"].contains(url.host?.lowercased() ?? "") else { return nil }
        let candidate = url.host?.lowercased() == "youtu.be" ? String(url.path.dropFirst()) : url.queryItems?.first(where: { $0.name == "v" })?.value
        guard let candidate, Self.validYouTubeID(candidate) else { return nil }
        return candidate
    }
    static func validYouTubeID(_ id: String) -> Bool {
        !id.isEmpty && id.count <= 64 && id.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }
    }
}

private struct YouTubeTrailerView: NSViewRepresentable {
    let id: String
    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.mediaTypesRequiringUserActionForPlayback = .all
        let view = WKWebView(frame: .zero, configuration: config)
        view.underPageBackgroundColor = .black
        return view
    }
    func updateNSView(_ view: WKWebView, context: Context) {
        guard view.url?.path != "/embed/\(id)",
              let url = URL(string: "https://www.youtube.com/embed/\(id)?playsinline=1") else { return }
        var request = URLRequest(url: url)
        request.setValue("https://www.youtube.com/", forHTTPHeaderField: "Referer")
        view.load(request)
    }
}
