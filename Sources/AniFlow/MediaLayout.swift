import Foundation

struct MediaLayout {
    let title: String
    let season: Int
    let folder: URL
    static let videoExtensions: Set<String> = ["mkv", "mp4", "avi", "mov", "webm", "m4v"]
    // Resolve a completed torrent folder only when it contains one unambiguous video.
    static func playableFile(at url: URL) -> URL? {
        let fm = FileManager.default
        var directory: ObjCBool = false
        guard fm.fileExists(atPath: url.path, isDirectory: &directory) else { return nil }
        func valid(_ file: URL) -> Bool {
            videoExtensions.contains(file.pathExtension.lowercased()) &&
            !file.lastPathComponent.localizedCaseInsensitiveContains("sample")
        }
        if !directory.boolValue { return valid(url) ? url : nil }
        guard let files = fm.enumerator(at: url, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey],
                                        options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { return nil }
        var result: URL?
        var inspected = 0
        for case let file as URL in files {
            inspected += 1
            guard inspected <= 1000 else { return nil }
            let values = try? file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
            guard values?.isRegularFile == true, values?.isSymbolicLink != true, valid(file) else { continue }
            if result != nil { return nil }
            result = file
        }
        return result
    }
    static func forSeries(_ series: Series, root: URL) -> MediaLayout {
        var title = series.title.components(separatedBy: "[")[0]
        title = title.replacingOccurrences(of: ":", with: " -")
        title = title.components(separatedBy: CharacterSet(charactersIn: "/\\:*?\"<>|").union(.controlCharacters)).joined(separator: " ")
        title = title.split(whereSeparator: \.isWhitespace).joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: " ."))
        var bounded = ""
        for character in title { if (bounded + String(character)).utf8.count > 160 { break }; bounded.append(character) }
        title = bounded.isEmpty ? "Anime" : bounded
        var season = 1
        let source = URL(fileURLWithPath: series.localFolder ?? series.title).lastPathComponent
        if let regex = try? NSRegularExpression(pattern: #"(?i)(?:^|[\s._(\-])(?:S|Season[\s_-]*)0*(\d{1,2})(?=$|[\s._)\-])"#), let match = regex.firstMatch(in: source, range: NSRange(source.startIndex..., in: source)), let range = Range(match.range(at: 1), in: source), let number = Int(source[range]), number > 0 { season = number }
        let folder = root.appendingPathComponent(title).appendingPathComponent(String(format: "Season %02d", season))
        return MediaLayout(title: title, season: season, folder: folder)
    }
    func filename(episode: Int, original: String) -> String {
        let ext = URL(fileURLWithPath: original).pathExtension.lowercased()
        var quality = ""
        if let range = original.range(of: #"(?i)(?<!\d)(2160|1080|720|576|480)p(?!\d)"#, options: .regularExpression) { quality = " [" + original[range].lowercased() + "]" }
        return title + String(format: " - S%02dE%02d", season, episode) + quality + (ext.isEmpty ? "" : "." + ext)
    }
}
struct MediaMove: Codable {
    let source: String
    let destination: String
    let bytes: UInt64
    let inode: UInt64
}
struct OrganizationPlan {
    var moves: [MediaMove] = []
    var folders: [UUID: String] = [:]
    var skipped: [String] = []
}
enum LibraryOrganizer {
    private static func identity(_ path: String) throws -> (UInt64, UInt64) {
        let attrs = try FileManager.default.attributesOfItem(atPath: path)
        return ((attrs[.size] as? NSNumber)?.uint64Value ?? 0, (attrs[.systemFileNumber] as? NSNumber)?.uint64Value ?? 0)
    }
    static func plan(library: Library, protectedPaths: [String]) throws -> OrganizationPlan {
        let root = URL(fileURLWithPath: library.preferences.destination).standardizedFileURL
        let resolvedRoot = root.resolvingSymlinksInPath().path
        let protected = protectedPaths.map { URL(fileURLWithPath: $0).resolvingSymlinksInPath().path }
        var result = OrganizationPlan()
        var destinations = Set<String>(), sources = Set<String>()
        func append(_ source: URL, _ destination: URL) throws {
            let resolved = source.resolvingSymlinksInPath().path
            guard resolved.hasPrefix(resolvedRoot + "/") else { result.skipped.append(source.path + ": outside library"); return }
            guard !protected.contains(where: { resolved == $0 || resolved.hasPrefix($0 + "/") }) else { result.skipped.append(source.path + ": managed by qBittorrent"); return }
            guard source.path != destination.path, sources.insert(source.path).inserted else { return }
            guard FileManager.default.fileExists(atPath: source.path) else { result.skipped.append(source.path + ": file unavailable"); return }
            if FileManager.default.fileExists(atPath: destination.path) {
                let a = try identity(source.path), b = try identity(destination.path)
                if a.1 == b.1 { return }
                throw AppError.message("Organization stopped to avoid overwriting \(destination.lastPathComponent).")
            }
            guard destinations.insert(destination.path.lowercased()).inserted else { throw AppError.message("Two files would receive the same name: \(destination.lastPathComponent).") }
            let stat = try identity(source.path)
            result.moves.append(MediaMove(source: source.path, destination: destination.path, bytes: stat.0, inode: stat.1))
        }
        for series in library.series where series.localFolder != nil || series.downloads.contains(where: { $0.localPath != nil }) {
            let layout = MediaLayout.forSeries(series, root: root)
            result.folders[series.id] = layout.folder.path
            for episode in series.downloads {
                guard let path = episode.localPath else { continue }
                let source = URL(fileURLWithPath: path).standardizedFileURL
                try append(source, layout.folder.appendingPathComponent(layout.filename(episode: episode.number, original: source.lastPathComponent)))
            }
            if let folder = series.localFolder, FileManager.default.fileExists(atPath: folder) {
                let extras = (try? FileManager.default.contentsOfDirectory(at: URL(fileURLWithPath: folder), includingPropertiesForKeys: [.isRegularFileKey], options: .skipsHiddenFiles)) ?? []
                for file in extras where !MediaLayout.videoExtensions.contains(file.pathExtension.lowercased()) {
                    if (try? file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true {
                        try append(file, layout.folder.deletingLastPathComponent().appendingPathComponent("Extras").appendingPathComponent(file.lastPathComponent))
                    }
                }
            }
        }
        return result
    }
    static func apply(_ plan: OrganizationPlan, library: Library, libraryFile: URL, backupRoot: URL) throws -> Library {
        let fm = FileManager.default
        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-") + "-" + UUID().uuidString.prefix(6)
        let backup = backupRoot.appendingPathComponent(stamp)
        try fm.createDirectory(at: backup, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let original = try JSONEncoder().encode(library)
        try original.write(to: backup.appendingPathComponent("library.before.json"), options: .atomic)
        var moved: [MediaMove] = [], archived: [String: String] = [:]
        func manifest(_ status: String) throws {
            let data = try JSONSerialization.data(withJSONObject: ["status": status, "moves": plan.moves.map { ["source": $0.source, "destination": $0.destination, "bytes": $0.bytes, "inode": $0.inode] as [String: Any] }, "archivedFolders": archived, "skipped": plan.skipped], options: [.prettyPrinted, .sortedKeys])
            try data.write(to: backup.appendingPathComponent("manifest.json"), options: .atomic)
        }
        try manifest("planned")
        do {
            // Validate the entire plan before the first move.
            for move in plan.moves {
                let stat = try identity(move.source)
                guard stat.0 == move.bytes, stat.1 == move.inode, !fm.fileExists(atPath: move.destination) else { throw AppError.message("Files changed after the organization plan was created. Nothing will be overwritten.") }
            }
            for folder in Set(plan.folders.values) { try fm.createDirectory(atPath: folder, withIntermediateDirectories: true) }
            for move in plan.moves {
                try fm.createDirectory(at: URL(fileURLWithPath: move.destination).deletingLastPathComponent(), withIntermediateDirectories: true)
                try fm.moveItem(atPath: move.source, toPath: move.destination)
                moved.append(move)
                let stat = try identity(move.destination)
                guard stat.0 == move.bytes, stat.1 == move.inode else { throw AppError.message("A moved file failed the identity check.") }
            }
            let mappings = Dictionary(uniqueKeysWithValues: plan.moves.map { ($0.source, $0.destination) })
            var updated = library
            for i in updated.series.indices {
                if let folder = plan.folders[updated.series[i].id] { updated.series[i].localFolder = folder }
                for e in updated.series[i].downloads.indices {
                    guard let old = updated.series[i].downloads[e].localPath, let new = mappings[old] else { continue }
                    updated.series[i].downloads[e].localPath = new
                    updated.series[i].downloads[e].title = URL(fileURLWithPath: new).lastPathComponent
                    if updated.series[i].downloads[e].hash.hasPrefix("local:") { updated.series[i].downloads[e].hash = "local:" + new }
                }
            }
            // Preserve old empty release folders and Finder metadata in the undo backup.
            for series in library.series {
                guard let old = series.localFolder, old != plan.folders[series.id], old != library.preferences.destination,
                      old.hasPrefix(library.preferences.destination + "/"), fm.fileExists(atPath: old),
                      let contents = try? fm.contentsOfDirectory(atPath: old), contents.allSatisfy({ $0.hasPrefix(".") }) else { continue }
                let target = backup.appendingPathComponent("original-folders/" + series.id.uuidString)
                try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
                try fm.moveItem(atPath: old, toPath: target.path); archived[old] = target.path
            }
            try JSONEncoder().encode(updated).write(to: libraryFile, options: .atomic)
            try manifest("applied")
            return updated
        } catch {
            var failures = 0
            for (old, saved) in archived {
                do { try fm.createDirectory(at: URL(fileURLWithPath: old).deletingLastPathComponent(), withIntermediateDirectories: true); try fm.moveItem(atPath: saved, toPath: old) } catch { failures += 1 }
            }
            for move in moved.reversed() {
                do { try fm.createDirectory(at: URL(fileURLWithPath: move.source).deletingLastPathComponent(), withIntermediateDirectories: true); try fm.moveItem(atPath: move.destination, toPath: move.source) } catch { failures += 1 }
            }
            do { try original.write(to: libraryFile, options: .atomic) } catch { failures += 1 }
            try? manifest(failures == 0 ? "rolled-back" : "recovery-needed")
            throw AppError.message(failures == 0 ? "Organization stopped and its moves were rolled back: \(error.localizedDescription)" : "Organization needs recovery. Use the manifest at \(backup.path).")
        }
    }
}
