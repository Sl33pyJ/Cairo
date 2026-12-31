import SwiftUI
import AppKit

struct AnimePosterLibrary: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var look: Appearance
    let openSeries: (UUID) -> Void
    @State private var search = ""
    @AppStorage("library.grid.status") private var status = "All"
    @AppStorage("library.grid.sort") private var sort = "Title"
    @AppStorage("library.grid.density") private var density = "Comfortable"
    private var posterWidth: CGFloat { density == "Compact" ? 120 : density == "Large" ? 190 : 154 }
    @State private var artworkLoading = false
    private let statuses = ["All", "Watching", "Completed", "On hold", "Currently airing", "Upcoming", "Finished airing"]
    private var filtered: [Series] {
        store.library.series.filter { series in
            let match: Bool
            switch status {
            case "Watching": match = series.watchStatus == nil || series.watchStatus == "watching"
            case "Completed": match = series.watchStatus == "completed"
            case "On hold": match = series.watchStatus == "onHold"
            case "Currently airing": match = series.airingStatus == "airing"
            case "Upcoming": match = series.airingStatus == "upcoming"
            case "Finished airing": match = series.airingStatus == "finished"
            default: match = true
            }
            return match && (search.isEmpty || series.title.localizedCaseInsensitiveContains(search))
        }.sorted { a, b in
            if sort == "Recently watched" {
                let x = a.downloads.compactMap { $0.playback?.updated }.max() ?? .distantPast
                let y = b.downloads.compactMap { $0.playback?.updated }.max() ?? .distantPast
                if x != y { return x > y }
            }
            if sort == "New releases", (a.availableEpisode != nil) != (b.availableEpisode != nil) { return a.availableEpisode != nil }
            return a.title.localizedStandardCompare(b.title) == .orderedAscending
        }
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                PageHeading(kicker: "PERSONAL COLLECTION", title: "Your library", subtitle: "\(store.library.series.count) series · Your watchlist and local episodes")
                HStack(spacing: 12) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("", text: $search, prompt: Text("Search your library").foregroundStyle(look.style.isLight ? look.style.foreground.opacity(0.7) : .white.opacity(0.75)))
                        .textFieldStyle(.plain).foregroundStyle(look.style.isLight ? look.style.foreground : .white)
                    Divider().frame(height: 22)
                    Menu {
                        ForEach(statuses, id: \.self) { value in
                            Button { status = value } label: { if status == value { Label(value, systemImage: "checkmark") } else { Text(value) } }
                        }
                    } label: { Label(status, systemImage: "line.3.horizontal.decrease") }
                    Menu {
                        ForEach(["Title", "Recently watched", "New releases"], id: \.self) { value in
                            Button { sort = value } label: { if sort == value { Label(value, systemImage: "checkmark") } else { Text(value) } }
                        }
                    } label: { Image(systemName: "arrow.up.arrow.down") }.help("Sort library")
                }.font(.system(size: 12, weight: .medium)).menuStyle(.borderlessButton).padding(14).librarySurface(radius: 13)
                if filtered.isEmpty {
                    ContentUnavailableView {
                        Label(store.library.series.isEmpty ? "Your library is empty" : "No matching series", systemImage: "square.grid.2x2")
                    } description: {
                        Text(store.library.series.isEmpty ? "Add a series from Discover to start your collection." : "Try another search or status filter.")
                    } actions: {
                        if store.library.series.isEmpty { Button("Follow anime") { store.adding = true } }
                        else { Button("Clear filters") { search = ""; status = "All" } }
                    }.frame(maxWidth: .infinity).padding(.vertical, 40)
                } else {
                    Text("\(filtered.count) series").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: posterWidth, maximum: posterWidth + 18), alignment: .top)], alignment: .leading, spacing: 22) {
                        ForEach(filtered) { series in
                            VStack(alignment: .leading, spacing: 8) {
                                Button { openSeries(series.id) } label: {
                                    LocalPoster(series: series).frame(width: posterWidth, height: posterWidth * 1.43)
                                        .clipped().clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous)).overlay { ArtworkOutline(radius: 13) }
                                        .overlay(alignment: .bottomLeading) {
                                            if let ep = series.availableEpisode {
                                                Label("Ep \(ep) available", systemImage: "sparkle")
                                                    .font(.system(size: 10, weight: .semibold)).padding(7)
                                                    .foregroundStyle(.white).background(.black.opacity(0.7), in: Capsule()).padding(7)
                                            }
                                        }
                                }.buttonStyle(ArtworkButtonStyle())
                                    .accessibilityLabel("Open \(series.title)")
                                Button { openSeries(series.id) } label: {
                                    Text(series.title).font(.system(size: 13, weight: .semibold)).lineLimit(2)
                                        .multilineTextAlignment(.leading).frame(width: posterWidth, height: 34, alignment: .topLeading)
                                }.buttonStyle(.plain)
                                Text(series.watchStatus == "completed" ? "Completed" : series.watchStatus == "onHold" ? "On hold" : "Episode \(series.nextEpisode) next")
                                    .font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
                            }.frame(width: posterWidth, alignment: .leading)
                        }
                    }
                }
            }.padding(.horizontal, 32).padding(.top, 24).padding(.bottom, 84).frame(maxWidth: 1500).frame(maxWidth: .infinity)
        }.task {
            guard !artworkLoading else { return }
            artworkLoading = true; defer { artworkLoading = false }
            let missing = store.library.series.filter { $0.artworkURL == nil }.compactMap { Int($0.malID) }
            for start in stride(from: 0, to: missing.count, by: 24) {
                guard !Task.isCancelled else { return }
                if let items = try? await store.api.discovery(ids: Array(missing[start..<min(start + 24, missing.count)])) {
                    var changed = false
                    for item in items {
                        if let i = store.library.series.firstIndex(where: { $0.malID == item.idMal.map(String.init) }),
                           let url = item.coverImage.best {
                            store.library.series[i].artworkURL = url; changed = true
                        }
                    }
                    if changed { store.save() }
                }
            }
        }
    }
}

struct PageHeading: View {
    @EnvironmentObject var look: Appearance
    let kicker: String
    let title: String
    let subtitle: String
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(kicker).font(CairoDesign.TypeStyle.section).tracking(1.3).foregroundStyle(look.style.accent)
            Text(title).font(CairoDesign.TypeStyle.page).tracking(-1.5).accessibilityAddTraits(.isHeader)
            Text(subtitle).font(CairoDesign.TypeStyle.supporting).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .trailing) {
            if title == "Your library" {
                KairoGlyph(mascot: .bear).fill(look.style.accent.opacity(0.55))
                    .frame(width: 48, height: 48)
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
        }
    }
}

struct ScheduledAnime: Decodable, Identifiable {
    let episode: Int
    let airingAt: Int
    let media: DiscoveryAnime
    var id: String { "\(media.id)-\(episode)" }
}

extension API {
    func airingDay(_ day: Date) async throws -> [ScheduledAnime] {
        let start = Int(Calendar.current.startOfDay(for: day).timeIntervalSince1970)
        let end = Int(Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: day))!.timeIntervalSince1970)
        struct Response: Decodable {
            struct Payload: Decodable {
                struct Page: Decodable {
                    struct Info: Decodable { let hasNextPage: Bool }
                    let pageInfo: Info
                    let airingSchedules: [ScheduledAnime]
                }
                let Page: Page
            }
            let data: Payload?
        }
        let fields = "id idMal title { romaji english native } coverImage { extraLarge large } bannerImage genres status episodes averageScore description(asHtml: false) format season seasonYear duration nextAiringEpisode { episode airingAt }"
        var results: [ScheduledAnime] = []
        for page in 1...4 {
            let query = "{ Page(page: \(page), perPage: 50) { pageInfo { hasNextPage } airingSchedules(airingAt_greater: \(start - 1), airingAt_lesser: \(end), sort: TIME) { episode airingAt media { \(fields) } } } }"
            var req = URLRequest(url: URL(string: "https://graphql.anilist.co")!)
            req.httpMethod = "POST"; req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: ["query": query])
            req.timeoutInterval = 15
            let (data, response) = try await session.data(for: req)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                  let result = try JSONDecoder().decode(Response.self, from: data).data?.Page else {
                throw AppError.message("The airing schedule is unavailable. Try again later.")
            }
            results += result.airingSchedules
            if !result.pageInfo.hasNextPage { break }
        }
        return results
    }
}

enum AiringClock {
    static func label(_ timestamp: Int, in zone: TimeZone, includeDate: Bool = true) -> String {
        let formatter = DateFormatter()
        formatter.locale = .autoupdatingCurrent
        formatter.timeZone = zone
        formatter.dateStyle = includeDate ? .full : .none
        formatter.timeStyle = .short
        return formatter.string(from: Date(timeIntervalSince1970: Double(timestamp)))
    }
    static var localZone: TimeZone { .autoupdatingCurrent }
    static var japanZone: TimeZone { TimeZone(identifier: "Asia/Tokyo")! }
}

struct ScheduleBoard: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var look: Appearance
    @ObservedObject var discovery: DiscoveryStore
    let openSeries: (UUID) -> Void
    var openCatalog: ((DiscoveryAnime) -> Void)? = nil
    @State private var dayOffset = 0
    @State private var allAnime = false
    @State private var filterDay = false
    @State private var entries: [ScheduledAnime] = []
    @State private var loading = false
    @State private var issue: String?
    @State private var preview: DiscoveryAnime?
    @State private var refreshID = UUID()
    @State private var localZone = TimeZone.current
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var days: [Date] {
        (-1...7).compactMap { Calendar.autoupdatingCurrent.date(byAdding: .day, value: $0, to: Calendar.autoupdatingCurrent.startOfDay(for: Date())) }
    }
    private var selectedDay: Date { days[min(max(dayOffset + 1, 0), days.count - 1)] }
    private var watching: [Series] {
        store.library.series.filter { $0.watchStatus == nil || $0.watchStatus == "watching" }.sorted { a, b in
            let x = nextAiring(a)?.airingAt ?? Int.max
            let y = nextAiring(b)?.airingAt ?? Int.max
            return x == y ? a.title.localizedStandardCompare(b.title) == .orderedAscending : x < y
        }
    }
    private func nextAiring(_ series: Series) -> DiscoveryAnime.Airing? {
        discovery.schedule.first { $0.idMal.map(String.init) == series.malID }?.nextAiringEpisode
    }
    private var visibleWatching: [Series] {
        guard filterDay else { return watching }
        return watching.filter {
            guard let next = nextAiring($0) else { return false }
            return Calendar.autoupdatingCurrent.isDate(Date(timeIntervalSince1970: Double(next.airingAt)), inSameDayAs: selectedDay)
        }
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                PageHeading(kicker: "AIRING CALENDAR", title: "Schedule", subtitle: "Upcoming episodes for your watchlist and the wider catalog.")
                HStack {
                    Picker("Schedule scope", selection: $allAnime) {
                        Text("My library").tag(false); Text("All anime").tag(true)
                    }.pickerStyle(.segmented).frame(maxWidth: 270)
                    Spacer()
                    Button { refreshID = UUID() } label: { Label("Refresh", systemImage: "arrow.clockwise") }
                        .buttonStyle(GlowButtonStyle(compact: true)).disabled(loading)
                }
                if !allAnime {
                    Toggle("Filter by date", isOn: $filterDay).toggleStyle(MagneticSwitchStyle()).font(.callout)
                }
                if allAnime || filterDay { dayPicker }
                HStack {
                    Text(allAnime || filterDay ? selectedDay.formatted(date: .complete, time: .omitted) : "Watching now")
                        .font(.system(size: 21, weight: .semibold))
                    Spacer()
                    if loading { ProgressView().controlSize(.small) }
                    else if !allAnime { Text("\(visibleWatching.count) series").font(.caption).foregroundStyle(.secondary) }
                }
                if let issue = allAnime ? issue : discovery.scheduleIssue {
                    Label(issue, systemImage: "wifi.exclamationmark").font(.caption).foregroundStyle(.secondary)
                }
                if allAnime {
                    ForEach(entries) { entry in
                        Button {
                            if let id = store.followedID(entry.media) { openSeries(id) } else if let openCatalog { openCatalog(entry.media) } else { preview = entry.media }
                        } label: {
                            airingRow(title: entry.media.name, artwork: entry.media.coverImage.best,
                                      episode: entry.episode, time: entry.airingAt, note: nil)
                        }.buttonStyle(.plain)
                    }
                } else {
                    ForEach(visibleWatching) { series in
                        let next = nextAiring(series)
                        Button { openSeries(series.id) } label: {
                            airingRow(title: series.title, artwork: series.artworkURL,
                                      episode: next?.episode, time: next?.airingAt,
                                      note: next == nil ? "No next airing time listed" : nil)
                        }.buttonStyle(.plain)
                    }
                }
                if !loading && (allAnime ? entries.isEmpty : visibleWatching.isEmpty) {
                    Text(allAnime || filterDay ? "No episodes listed for this date." : "No series marked Watching in your library.")
                        .foregroundStyle(.secondary).padding(.vertical, 16)
                }
                Divider()
                VStack(alignment: .leading, spacing: 5) {
                    Label("Local time · \(localZone.identifier)", systemImage: "clock")
                    Text("Japan time (JST) is shown as a reference. Airing times come from AniList and may differ from a broadcaster’s official schedule.")
                }.font(.caption).foregroundStyle(.secondary)
            }.padding(.horizontal, 32).padding(.top, 24).padding(.bottom, 84).frame(maxWidth: 1100).frame(maxWidth: .infinity)
        }
        .task(id: "\(allAnime)-\(allAnime || filterDay ? dayOffset : 0)-\(refreshID)-\(store.library.series.map { $0.id.uuidString + ($0.watchStatus ?? "") }.joined())") {
            loading = true; issue = nil
            if allAnime {
                entries = []
                do { let result = try await store.api.airingDay(selectedDay); if !Task.isCancelled { entries = result } }
                catch { if !Task.isCancelled { issue = error.localizedDescription } }
            } else {
                await discovery.loadSchedule(api: store.api, followed: store.library.series)
            }
            if !Task.isCancelled { loading = false }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in
            localZone = .current
        }
        .task {
            while !Task.isCancelled {
                do { try await Task.sleep(nanoseconds: 900_000_000_000) } catch { return }
                if !allAnime { await discovery.loadSchedule(api: store.api, followed: store.library.series) }
            }
        }
        .sheet(item: $preview) { item in ExploreTitleView(item: item, openSeries: { id in preview = nil; openSeries(id) }) }
    }
    private var dayPicker: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(Array(days.enumerated()), id: \.offset) { index, date in
                    Button {
                        withAnimation(!reduceMotion ? look.controlAnimation : nil) { dayOffset = index - 1 }
                    } label: {
                        VStack(spacing: 5) {
                            Text(index == 1 ? "Today" : date.formatted(.dateTime.weekday(.abbreviated)))
                                .font(.system(size: 11, weight: .medium))
                            Text(date.formatted(.dateTime.day())).font(.system(size: 19, weight: .semibold)).monospacedDigit()
                        }.frame(width: 60, height: 60)
                            .background(index - 1 == dayOffset ? look.style.accent.opacity(0.18) : look.style.foreground.opacity(0.045), in: RoundedRectangle(cornerRadius: 12))
                    }.buttonStyle(.plain)
                }
            }
        }.scrollIndicators(.hidden)
    }
    private func airingRow(title: String, artwork: String?, episode: Int?, time: Int?, note: String?) -> some View {
        HStack(alignment: .center, spacing: 14) {
            RemoteArtwork(url: artwork).frame(width: 44, height: 62).clipShape(RoundedRectangle(cornerRadius: 7)).overlay { ArtworkOutline(radius: 7) }
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.system(size: 14, weight: .semibold))
                Text(episode.map { "Episode \($0)" } ?? note ?? "Schedule unavailable").font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            if let time {
                VStack(alignment: .trailing, spacing: 4) {
                    Text("Local · \(AiringClock.label(time, in: localZone))")
                        .font(.system(size: 12, weight: .semibold)).foregroundStyle(look.style.accent)
                    Text("Japan · \(AiringClock.label(time, in: AiringClock.japanZone)) JST")
                        .font(.caption).foregroundStyle(.secondary)
                }.multilineTextAlignment(.trailing)
            }
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
        }.padding(12).librarySurface(radius: 12).contentShape(Rectangle())
    }
}
