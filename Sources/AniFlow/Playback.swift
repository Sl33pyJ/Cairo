import Foundation
import AppKit
import Darwin

struct PlaybackProgress: Codable, Equatable {
    var position: Double
    var duration: Double
    var updated: Date
    var fraction: Double { duration > 0 ? min(1, max(0, position / duration)) : 0 }
}

enum PlayerIPC {
    static var folder: URL {
        URL(fileURLWithPath: "/tmp", isDirectory: true).appendingPathComponent("kairo-\(getuid())", isDirectory: true)
    }
    static func prepare() throws {
        if mkdir(folder.path, 0o700) != 0 && errno != EEXIST { throw AppError.message("Could not create the playback connection folder.") }
        var info = stat()
        guard lstat(folder.path, &info) == 0, info.st_uid == getuid(),
              (info.st_mode & S_IFMT) == S_IFDIR, (info.st_mode & 0o077) == 0 else {
            throw AppError.message("Playback connection folder has unsafe permissions.")
        }
    }
    struct Sample: Sendable { let path: String; let position: Double; let duration: Double }
    // Read-only mpv requests. Each connection is bounded and runs away from the UI.
    static func sample(socket path: String) -> Sample? {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8CString)
        guard bytes.count <= MemoryLayout.size(ofValue: address.sun_path) else { return nil }
        withUnsafeMutableBytes(of: &address.sun_path) { dest in bytes.withUnsafeBytes { src in dest.copyBytes(from: src) } }
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        var timeout = timeval(tv_sec: 1, tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        var noSig: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &noSig, socklen_t(MemoryLayout<Int32>.size))
        let connected = withUnsafePointer(to: &address) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        guard connected == 0 else { return nil }
        let commands = ["path", "time-pos", "duration"].enumerated().map { index, property in
            "{\"command\":[\"get_property\",\"\(property)\"],\"request_id\":\(index + 1)}\n"
        }.joined()
        let sent = commands.withCString { send(fd, $0, strlen($0), 0) }
        guard sent == commands.utf8.count else { return nil }
        var buffer = [UInt8](repeating: 0, count: 4096), data = Data()
        var values: [Int: Any] = [:]
        while data.count < 65536 && values.count < 3 {
            let count = recv(fd, &buffer, buffer.count, 0)
            guard count > 0 else { break }
            data.append(contentsOf: buffer.prefix(count))
            while let newline = data.firstIndex(of: 10) {
                let line = Data(data[..<newline]); data.removeSubrange(...newline)
                if let object = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
                   let id = object["request_id"] as? Int, let value = object["data"] { values[id] = value }
            }
        }
        guard let file = values[1] as? String, let pos = values[2] as? Double,
              let duration = values[3] as? Double, pos.isFinite, duration.isFinite, duration > 0 else { return nil }
        return Sample(path: file, position: max(0, pos), duration: duration)
    }
    static func sockets() -> [String] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isSymbolicLinkKey])) ?? []
        return files.filter { $0.pathExtension == "sock" }.map(\.path)
    }
}

extension Store {
    func launchTrackedIINA(_ url: URL, resume: Double? = nil) {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.colliderli.iina") else {
            error = "Install IINA to play local episodes."; return
        }
        let cli = app.appendingPathComponent("Contents/MacOS/iina-cli")
        guard FileManager.default.isExecutableFile(atPath: cli.path) else { error = "IINA’s command-line launcher was not found."; return }
        do { try PlayerIPC.prepare() } catch { self.error = error.localizedDescription; return }
        let socket = PlayerIPC.folder.appendingPathComponent(UUID().uuidString + ".sock").path
        let process = Process()
        process.executableURL = cli
        var args = ["--no-stdin", "--mpv-input-ipc-server=\(socket)"]
        if let resume, resume > 0 { args.append("--mpv-start=\(Int(resume))") }
        args.append(url.path); process.arguments = args
        do {
            try process.run()
            message = "Opened IINA · playback positions save while AniFlow is running."
        } catch { self.error = "Could not launch IINA. \(error.localizedDescription)" }
    }
    func pollPlayback() async {
        let paths = PlayerIPC.sockets()
        guard !paths.isEmpty else { return }
        let samples = await Task.detached(priority: .utility) { paths.compactMap { PlayerIPC.sample(socket: $0) } }.value
        var changed = false
        for sample in samples {
            let path = URL(fileURLWithPath: sample.path).standardizedFileURL.path
            for i in library.series.indices {
                for e in library.series[i].downloads.indices {
                    let episode = library.series[i].downloads[e]
                    guard let video = videoURL(episode), video.standardizedFileURL.path == path else { continue }
                    let progress = PlaybackProgress(position: min(sample.position, sample.duration), duration: sample.duration, updated: Date())
                    if abs((episode.playback?.position ?? -10) - progress.position) >= 2 {
                        library.series[i].downloads[e].playback = progress; changed = true
                    }
                }
            }
        }
        if changed { save() }
    }
}

extension Store {
    func linkLocalEpisode(series: Series, number: Int) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false; panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        panel.message = "Choose the local video for episode \(number). The file will stay where it is."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard MediaLayout.videoExtensions.contains(url.pathExtension.lowercased()) else {
            error = "Choose an MKV, MP4, MOV, AVI, WebM or M4V video."; return
        }
        guard let i = library.series.firstIndex(where: { $0.id == series.id }) else { return }
        if let e = library.series[i].downloads.firstIndex(where: { $0.number == number }) {
            library.series[i].downloads[e].localPath = url.path
        } else {
            library.series[i].downloads.append(Episode(number: number, title: url.lastPathComponent, hash: "local:" + UUID().uuidString, localPath: url.path))
        }
        save(); message = "Linked episode \(number) to your local library."
    }
    func copyIINASocketPath() {
        do {
            try PlayerIPC.prepare()
            let path = PlayerIPC.folder.appendingPathComponent("external.sock").path
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(path, forType: .string)
            message = "IINA socket path copied. Paste it into the input-ipc-server mpv option in IINA."
        } catch { self.error = error.localizedDescription }
    }
}
