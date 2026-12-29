import AppKit
import SwiftUI
import CryptoKit
import ImageIO

// Only these generated cache files are eligible for cleanup.
enum CacheFiles {
    static let root = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("app.aniflow.mac", isDirectory: true)
    static let artwork = root.appendingPathComponent("ArtworkV1", isDirectory: true)

    static func safeDirectory(_ directory: URL) -> Bool {
        for url in [root, directory] {
            if (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == true { return false }
        }
        return true
    }

    static func files() -> [URL] {
        let rules: [(String, (URL) -> Bool)] = [
            ("ArtworkV1", { $0.pathExtension == "img" && isHash($0.deletingPathExtension().lastPathComponent) }),
            ("EpisodeFrames", { $0.pathExtension == "jpg" && isHash($0.deletingPathExtension().lastPathComponent) }),
            ("EpisodeMetadata", { url in
                let parts = url.deletingPathExtension().lastPathComponent.split(separator: "-")
                return url.pathExtension == "json" && parts.count == 2 && parts.allSatisfy { Int($0) != nil }
            })
        ]
        return rules.flatMap { name, matches -> [URL] in
            let dir = root.appendingPathComponent(name, isDirectory: true)
            guard safeDirectory(dir), let entries = try? FileManager.default.contentsOfDirectory(
                at: dir, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey]) else { return [] }
            return entries.filter { url in
                let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
                return values?.isRegularFile == true && values?.isSymbolicLink != true && matches(url)
            }
        }
    }

    private static func isHash(_ value: String) -> Bool {
        value.count == 64 && value.allSatisfy(\.isHexDigit)
    }

    static func size(_ files: [URL]) -> Int64 {
        files.reduce(0) { total, url in
            total + Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
    }

    static func removeGeneratedFiles() -> Int {
        var failures = 0
        for url in files() {
            do { try FileManager.default.removeItem(at: url) } catch { failures += 1 }
        }
        return failures
    }

    static func trimArtwork(to limit: Int64) {
        let files = files().filter { $0.deletingLastPathComponent().lastPathComponent == "ArtworkV1" }
            .sorted {
                let a = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                let b = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                return a < b
            }
        var total = size(files)
        for file in files where total > limit {
            let bytes = size([file])
            if (try? FileManager.default.removeItem(at: file)) != nil { total -= bytes }
        }
    }
}

actor ArtworkStore {
    static let shared = ArtworkStore()
    private let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.timeoutIntervalForRequest = 20
        return URLSession(configuration: configuration)
    }()
    private var pending: [URL: Task<Data?, Never>] = [:]
    private var generation = UUID()
    private var writes = 0
    private let memory = NSCache<NSString, NSImage>()

    private var diskLimit: Int64 {
        let value = UserDefaults.standard.integer(forKey: "storage.cacheLimitMB")
        return Int64([128, 256, 512, 1024].contains(value) ? value : 256) * 1024 * 1024
    }

    func optimize() {
        memory.removeAllObjects()
        memory.totalCostLimit = UserDefaults.standard.bool(forKey: "storage.lowMemory")
            ? 32 * 1024 * 1024 : 96 * 1024 * 1024
        CacheFiles.trimArtwork(to: diskLimit)
    }

    init() {
        memory.countLimit = 64
        memory.totalCostLimit = UserDefaults.standard.bool(forKey: "storage.lowMemory")
            ? 32 * 1024 * 1024 : 96 * 1024 * 1024
    }

    private func path(_ url: URL) -> URL {
        let hash = SHA256.hash(data: Data(url.absoluteString.utf8)).map { String(format: "%02x", $0) }.joined()
        return CacheFiles.artwork.appendingPathComponent(hash + ".img")
    }

    func data(for url: URL) async -> Data? {
        guard url.scheme == "https" else { return nil }
        let file = path(url)
        guard CacheFiles.safeDirectory(CacheFiles.artwork) else { return nil }
        if let data = try? Data(contentsOf: file), CGImageSourceCreateWithData(data as CFData, nil) != nil {
            if (try? file.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) != true {
                try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: file.path)
            }
            return data
        }
        if let task = pending[url] { return await task.value }
        let token = generation
        let session = self.session
        let task = Task<Data?, Never> {
            guard let (data, response) = try? await session.data(from: url),
                  let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                  data.count <= 20 * 1024 * 1024,
                  CGImageSourceCreateWithData(data as CFData, nil) != nil else { return nil }
            return data
        }
        pending[url] = task
        let data = await task.value
        guard token == generation else { return data }
        pending[url] = nil
        if let data {
            do {
                try FileManager.default.createDirectory(at: CacheFiles.artwork, withIntermediateDirectories: true)
                try data.write(to: file, options: .atomic)
                writes += 1
                if writes % 12 == 0 { CacheFiles.trimArtwork(to: diskLimit) }
            } catch { /* Artwork remains available for this request. */ }
        }
        return data
    }

    func image(for url: URL, maxPixels: Int = 2560) async -> NSImage? {
        let key = (url.absoluteString + "|" + String(maxPixels)) as NSString
        if let image = memory.object(forKey: key) { return image }
        let token = generation
        guard let data = await data(for: url), token == generation, !Task.isCancelled,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixels,
                kCGImageSourceShouldCacheImmediately: true
              ] as CFDictionary) else { return nil }
        let image = NSImage(cgImage: cg, size: .zero)
        memory.setObject(image, forKey: key, cost: cg.bytesPerRow * cg.height)
        return image
    }

    func clear() -> Int {
        generation = UUID()
        for task in pending.values { task.cancel() }
        pending.removeAll()
        memory.removeAllObjects()
        return CacheFiles.removeGeneratedFiles()
    }
}

@MainActor final class CacheMonitor: ObservableObject {
    static let shared = CacheMonitor()
    @Published private(set) var bytes: Int64 = 0
    @Published private(set) var cleaning = false
    @Published private(set) var message: String?
    var needsAttention: Bool {
        let configured = UserDefaults.standard.integer(forKey: "storage.cacheLimitMB")
        let limit = [128, 256, 512, 1024].contains(configured) ? configured : 256
        return bytes >= Int64(limit) * 1024 * 1024 * 3 / 4
    }
    var formatted: String { ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file) }

    func refresh() async {
        let size = await Task.detached(priority: .utility) { CacheFiles.size(CacheFiles.files()) }.value
        if !cleaning { bytes = size }
    }

    func optimize() async {
        guard !cleaning else { return }
        cleaning = true
        await ArtworkStore.shared.optimize()
        await ArtworkAtmosphereCache.shared.clear()
        cleaning = false
        message = "Artwork memory released and cache size checked."
        await refresh()
    }

    func clean() async {
        guard !cleaning else { return }
        cleaning = true
        let failures = await ArtworkStore.shared.clear()
        await ArtworkAtmosphereCache.shared.clear()
        cleaning = false
        message = failures == 0 ? "Generated cache cleared." : "Some cache files could not be removed."
        await refresh()
    }
}

struct CacheSettings: View {
    @ObservedObject private var cache = CacheMonitor.shared
    @AppStorage("storage.lowMemory") private var lowMemory = false
    @AppStorage("storage.cacheLimitMB") private var limit = 256
    @State private var confirm = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SettingsGroup("Generated cache") {
                HStack {
                    Text("Artwork, episode frames and metadata")
                    Spacer()
                    Text(cache.formatted).monospacedDigit().foregroundStyle(.secondary)
                }
                Text("Cleanup removes generated cache files only. Your videos, library, watch progress, downloads and credentials stay in place.")
                    .font(.caption).foregroundStyle(.secondary)
                Button("Clear generated cache…") { confirm = true }
                    .disabled(cache.bytes == 0 || cache.cleaning)
                if let message = cache.message { Text(message).font(.caption).foregroundStyle(.secondary) }
            }
            SettingsGroup("Resource use") {
                Toggle("Use less memory for artwork", isOn: $lowMemory)
                    .onChange(of: lowMemory) { _, _ in Task { await cache.optimize() } }
                Picker("Artwork disk cache limit", selection: $limit) {
                    ForEach([128, 256, 512, 1024], id: \.self) { value in Text("\(value) MB").tag(value) }
                }
                .onChange(of: limit) { _, _ in Task { await cache.optimize() } }
                Text("Older downloaded artwork is removed as the cache grows. Frames and metadata can be cleared above.")
                    .font(.caption).foregroundStyle(.secondary)
                Button("Optimize now") { Task { await cache.optimize() } }.disabled(cache.cleaning)
            }
        }
        .task { await cache.refresh() }
        .confirmationDialog("Clear generated cache?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Clear cache", role: .destructive) { Task { await cache.clean() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Artwork and episode information will be fetched or generated again when needed.")
        }
    }
}
