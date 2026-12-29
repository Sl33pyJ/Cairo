import Foundation
import CryptoKit

// Prepare containers that AVKit cannot open directly without launching another app.
actor InlineMediaPreparation {
    static let shared = InlineMediaPreparation()
    private var jobs: [URL: Task<URL, Error>] = [:]
    private let cacheRoot: URL?
    init(cacheRoot: URL? = nil) { self.cacheRoot = cacheRoot }

    func prepare(_ source: URL) async throws -> URL {
        guard source.isFileURL, !["mp4", "m4v", "mov"].contains(source.pathExtension.lowercased()) else { return source }
        if let job = jobs[source] { return try await job.value }
        let root = cacheRoot
        let job = Task.detached(priority: .userInitiated) { try Self.remux(source, cacheRoot: root) }
        jobs[source] = job
        defer { jobs[source] = nil }
        return try await job.value
    }

    private static func remux(_ source: URL, cacheRoot: URL?) throws -> URL {
        let fm = FileManager.default
        let paths = [Bundle.main.resourceURL?.appendingPathComponent("ffmpeg").path,
                     "/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg", "/usr/bin/ffmpeg"].compactMap { $0 }
        guard let executable = paths.first(where: { fm.isExecutableFile(atPath: $0) }) else {
            throw AppError.message("This format needs the optional ffmpeg helper for inline playback. Install ffmpeg or select an MP4, M4V or MOV file.")
        }
        let attrs = try fm.attributesOfItem(atPath: source.path)
        let fingerprint = source.path + "|" + String(describing: attrs[.size] ?? "") + "|" + String(describing: attrs[.modificationDate] ?? "")
        let digest = SHA256.hash(data: Data(fingerprint.utf8)).map { String(format: "%02x", $0) }.joined()
        let root = cacheRoot ?? fm.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("app.aniflow.mac/InlineMedia", isDirectory: true)
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        let output = root.appendingPathComponent(digest + ".mp4")
        if fm.fileExists(atPath: output.path) { return output }
        let partial = root.appendingPathComponent(UUID().uuidString + ".partial.mp4")
        defer { try? fm.removeItem(at: partial) }
        let common = ["-nostdin", "-v", "error", "-i", source.path, "-map", "0:v:0", "-map", "0:a?"]
        // AVPlayer expects the hvc1 sample entry for reliable HEVC playback on macOS.
        // Probe only when ffprobe is available alongside ffmpeg.
        let probe = URL(fileURLWithPath: executable).deletingLastPathComponent().appendingPathComponent("ffprobe")
        var videoTag: [String] = []
        if fm.isExecutableFile(atPath: probe.path) {
            let process = Process(), pipe = Pipe()
            process.executableURL = probe
            process.arguments = ["-v", "error", "-select_streams", "v:0", "-show_entries", "stream=codec_name", "-of", "default=nw=1:nk=1", source.path]
            process.standardOutput = pipe
            process.standardError = FileHandle.nullDevice
            if (try? process.run()) != nil {
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                if String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines) == "hevc" {
                    videoTag = ["-tag:v", "hvc1"]
                }
            }
        }
        let encoding = ["-c:v", "copy", "-c:a", "aac", "-b:a", "192k"] + videoTag
        let destination = ["-movflags", "+faststart", "-y", partial.path]
        func run(_ arguments: [String]) throws -> Bool {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = arguments
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
        }
        // MP4 supports text subtitles. Bitmap subtitles require a different player.
        let withSubtitles = common + ["-map", "0:s?"] + encoding + ["-c:s", "mov_text"] + destination
        var succeeded = try run(withSubtitles)
        if !succeeded {
            succeeded = try run(common + encoding + ["-sn"] + destination)
        }
        guard succeeded, fm.fileExists(atPath: partial.path) else {
            throw AppError.message("This video codec could not be prepared for inline playback.")
        }
        try fm.moveItem(at: partial, to: output)
        // Keep at most two prepared copies. Original media is never modified.
        let cached = (try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        let copies = cached.filter { $0.lastPathComponent.range(of: #"^[0-9a-f]{64}\.mp4$"#, options: .regularExpression) != nil && $0 != output }
            .sorted { ((try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast) >
                      ((try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast) }
        for file in copies.dropFirst() { try? fm.removeItem(at: file) }
        return output
    }
}
