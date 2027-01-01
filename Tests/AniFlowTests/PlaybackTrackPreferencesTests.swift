import AVFoundation
import XCTest
@testable import AniFlow

final class PlaybackTrackPreferencesTests: XCTestCase {
    @MainActor
    func testCaptionsAreSelectedBeforePlaybackStarts() async throws {
        let ffmpeg = ["/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg", "/usr/bin/ffmpeg"]
            .first { FileManager.default.isExecutableFile(atPath: $0) }
        guard let ffmpeg else { throw XCTSkip("ffmpeg is not installed") }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let captions = root.appendingPathComponent("captions.srt")
        let movie = root.appendingPathComponent("fixture.mp4")
        try "1\n00:00:00,500 --> 00:00:01,500\nFirst line\n".write(to: captions, atomically: true, encoding: .utf8)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: ffmpeg)
        process.arguments = ["-nostdin", "-v", "error", "-f", "lavfi", "-i", "color=c=black:s=64x64:r=10:d=3",
                             "-i", captions.path, "-c:v", "libx264", "-c:s", "mov_text", "-shortest", "-y", movie.path]
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw XCTSkip("Synthetic fixture encoder unavailable") }

        let defaults = UserDefaults.standard
        let previousEnabled = defaults.object(forKey: "player.subtitlesEnabled")
        let previousLanguage = defaults.object(forKey: "player.subtitleLanguage")
        defaults.set(true, forKey: "player.subtitlesEnabled")
        defaults.set("Automatic", forKey: "player.subtitleLanguage")
        defer {
            if let previousEnabled { defaults.set(previousEnabled, forKey: "player.subtitlesEnabled") }
            else { defaults.removeObject(forKey: "player.subtitlesEnabled") }
            if let previousLanguage { defaults.set(previousLanguage, forKey: "player.subtitleLanguage") }
            else { defaults.removeObject(forKey: "player.subtitleLanguage") }
        }

        let session = PlaybackSession()
        session.load(url: movie, key: "caption-test", title: "Caption test")
        session.start(autoplay: false)
        for _ in 0..<100 {
            if session.trackPreferenceRevision > 0 { break }
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        let item = try XCTUnwrap(session.player.currentItem)
        let loadedGroup = try await item.asset.loadMediaSelectionGroup(for: .legible)
        let group = try XCTUnwrap(loadedGroup)
        XCTAssertNotNil(item.currentMediaSelection.selectedMediaOption(in: group))
        XCTAssertFalse(session.isPlaying)
        session.close()
    }
}
