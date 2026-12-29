import Foundation

/// Only removes known, regenerable files inside Cairo's cache directory.
enum StartupCleanup {
    struct Result {
        var files = 0
        var bytes: Int64 = 0
    }

    static func run(root: URL = CacheFiles.root, now: Date = Date()) -> Result {
        let fm = FileManager.default
        var result = Result()
        guard (try? root.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) != true else { return result }
        for folder in ["ArtworkV1", "EpisodeFrames", "EpisodeMetadata", "InlineMedia"] {
            let directory = root.appendingPathComponent(folder, isDirectory: true)
            guard (try? directory.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) != true,
                  let entries = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: [
                    .isRegularFileKey, .isSymbolicLinkKey, .contentModificationDateKey, .fileSizeKey
                  ]) else { continue }
            for file in entries {
                let name = file.lastPathComponent
                let stem = file.deletingPathExtension().lastPathComponent
                let hash = stem.count == 64 && stem.allSatisfy(\.isHexDigit)
                let isPartial = folder == "InlineMedia" && name.hasSuffix(".partial.mp4")
                    && UUID(uuidString: String(name.dropLast(".partial.mp4".count))) != nil
                let recognized: Bool
                switch folder {
                case "ArtworkV1": recognized = hash && file.pathExtension == "img"
                case "EpisodeFrames": recognized = hash && file.pathExtension == "jpg"
                case "EpisodeMetadata":
                    let parts = stem.split(separator: "-")
                    recognized = file.pathExtension == "json" && parts.count == 2 && parts.allSatisfy { Int($0) != nil }
                default: recognized = isPartial
                }
                // Completed playback copies are left alone because another player may be using them.
                let age: TimeInterval = isPartial ? 86400 : 30 * 86400
                guard recognized, let values = try? file.resourceValues(forKeys: [
                    .isRegularFileKey, .isSymbolicLinkKey, .contentModificationDateKey, .fileSizeKey
                ]), values.isRegularFile == true, values.isSymbolicLink != true,
                let modified = values.contentModificationDate, now.timeIntervalSince(modified) > age else { continue }
                if (try? fm.removeItem(at: file)) != nil {
                    result.files += 1
                    result.bytes += Int64(values.fileSize ?? 0)
                }
            }
        }
        return result
    }
}
