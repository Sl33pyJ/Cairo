import SwiftUI
import AppKit

enum TitleArtworkID: Hashable {
    case anime(mal: Int?, aniList: Int?)
    case screen(String)

    static func anime(_ item: DiscoveryAnime) -> Self {
        .anime(mal: item.idMal, aniList: item.id)
    }
}

private actor LogoLookup {
    static let shared = LogoLookup()
    private var mappings: [TitleArtworkID: URL] = [:]
    private var requests: [TitleArtworkID: Task<URL?, Never>] = [:]

    func url(for id: TitleArtworkID) async -> URL? {
        if let url = mappings[id] { return url }
        if let request = requests[id] { return await request.value }
        let request = Task { await Self.resolve(id) }
        requests[id] = request
        let url = await request.value
        requests[id] = nil
        if mappings.count >= 128 { mappings.removeAll() }
        mappings[id] = url
        return url
    }

    private static func resolve(_ id: TitleArtworkID) async -> URL? {
        let imdb: String
        switch id {
        case .screen(let identifier):
            imdb = identifier
        case .anime(let mal, let aniList):
            guard let identifier = mal ?? aniList, identifier > 0 else { return nil }
            let key = mal == nil ? "anilist_id" : "mal_id"
            guard let url = URL(string: "https://api.ani.zip/mappings?\(key)=\(identifier)") else { return nil }
            var request = URLRequest(url: url, timeoutInterval: 8)
            request.setValue("Cairo/0.3.13", forHTTPHeaderField: "User-Agent")
            struct Response: Decodable {
                struct Mapping: Decodable { let imdb_id: String? }
                let mappings: Mapping
            }
            guard let (data, response) = try? await URLSession.shared.data(for: request),
                  (response as? HTTPURLResponse)?.statusCode == 200,
                  let match = try? JSONDecoder().decode(Response.self, from: data).mappings.imdb_id else { return nil }
            imdb = match
        }
        guard imdb.range(of: #"^tt[0-9]{7,10}$"#, options: .regularExpression) != nil else { return nil }
        return URL(string: "https://images.metahub.space/logo/medium/\(imdb)/img")
    }
}

struct TitleArtwork: View {
    let title: String
    let id: TitleArtworkID
    var height: CGFloat = 88
    var textSize: CGFloat = 32
    @AppStorage("appearance.titleLogos") private var enabled = true
    @State private var logo: NSImage?
    private var usesNativeScript: Bool {
        title.unicodeScalars.contains { (0x2E80...0x9FFF).contains($0.value) || (0xAC00...0xD7AF).contains($0.value) }
    }

    var body: some View {
        Group {
            if enabled, let logo, !usesNativeScript {
                Image(nsImage: logo).resizable().scaledToFit()
                    .frame(maxWidth: 350, maxHeight: height, alignment: .leading)
                    .shadow(color: .black.opacity(0.65), radius: 5, y: 2)
            } else {
                Text(title).font(.system(size: textSize, weight: .semibold))
                    .tracking(-0.7).lineLimit(2).textSelection(.enabled)
            }
        }
        .foregroundStyle(.white)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .contextMenu {
            Button("Copy title") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(title, forType: .string)
            }
        }
        .task(id: enabled ? id : nil) {
            logo = nil
            guard enabled, !Store.isDesignDemo, let url = await LogoLookup.shared.url(for: id),
                  !Task.isCancelled else { return }
            let image = await ArtworkStore.shared.image(for: url, maxPixels: 1024)
            if !Task.isCancelled { logo = image }
        }
    }
}
