import SwiftUI

private let animeGenres = ["Action", "Adventure", "Comedy", "Drama", "Fantasy", "Horror", "Mystery", "Romance", "Sci-Fi", "Slice of Life", "Sports", "Supernatural", "Thriller", "Music", "Mecha", "Psychological"]

struct AnimeBrowseTopBar: View {
    @ObservedObject var state: AnimeBrowseState
    let refresh: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Text("Explore anime").font(.system(size: 13, weight: .semibold)).lineLimit(1)
            searchField("Search anime")
            Menu {
                ForEach(animeGenres, id: \.self) { genre in
                    Button {
                        if state.genres.contains(genre) { state.genres.remove(genre) }
                        else { state.genres.insert(genre) }
                    } label: {
                        if state.genres.contains(genre) { Label(genre, systemImage: "checkmark") }
                        else { Text(genre) }
                    }
                }
                if !state.genres.isEmpty {
                    Divider()
                    Button("Clear genres") { state.genres = [] }
                }
            } label: { Label(state.genres.isEmpty ? "Genres" : "Genres · \(state.genres.count)", systemImage: "line.3.horizontal.decrease") }
            Menu {
                Button("All formats") { state.format = "" }
                ForEach([("TV series", "TV"), ("Movie", "MOVIE"), ("OVA", "OVA"), ("ONA", "ONA"), ("Special", "SPECIAL")], id: \.1) { entry in
                    Button(entry.0) { state.format = entry.1 }
                }
                Divider()
                Toggle("Currently airing", isOn: $state.airingOnly)
                Picker("Sort", selection: $state.sort) {
                    Text("Popular").tag("POPULARITY_DESC")
                    Text("Trending").tag("TRENDING_DESC")
                    Text("Top rated").tag("SCORE_DESC")
                    Text("Newest").tag("START_DATE_DESC")
                }
            } label: { Label("Filters", systemImage: "slider.horizontal.3") }
            refreshButton
        }
        .menuStyle(.borderlessButton)
        .font(.system(size: 12, weight: .medium))
        .padding(.horizontal, 10).padding(.vertical, 7)
        .modifier(FloatingToolbarSurface())
    }

    private func searchField(_ prompt: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField(prompt, text: $state.search)
                .textFieldStyle(.plain)
                .frame(minWidth: 105, idealWidth: 190, maxWidth: 270)
                .accessibilityLabel(prompt)
            if !state.search.isEmpty {
                Button { state.search = "" } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain).help("Clear search")
            }
        }
    }

    private var refreshButton: some View {
        Button(action: refresh) { Image(systemName: "arrow.clockwise") }
            .buttonStyle(.plain).help("Refresh discovery")
    }
}

