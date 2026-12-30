import XCTest
import AVFoundation
@testable import AniFlow

final class InlineMediaPreparationTests: XCTestCase {
    func testNativeFilesPassThrough() async throws {
        let source = URL(fileURLWithPath: "/tmp/example.mp4")
        let result = try await InlineMediaPreparation().prepare(source)
        XCTAssertEqual(result, source)
    }

    @MainActor
    func testMatroskaPreparationPreservesSource() async throws {
        let ffmpeg = ["/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg", "/usr/bin/ffmpeg"]
            .first { FileManager.default.isExecutableFile(atPath: $0) }
        guard let ffmpeg else { throw XCTSkip("ffmpeg is not installed") }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let source = root.appendingPathComponent("fixture.mkv")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: ffmpeg)
        process.arguments = ["-nostdin", "-v", "error", "-f", "lavfi", "-i", "color=c=black:s=64x64:r=10", "-t", "4", "-c:v", "libx264", "-y", source.path]
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw XCTSkip("H.264 fixture encoder unavailable") }
        let original = try Data(contentsOf: source)
        let streaming = InlineMediaPreparation()
        await streaming.prewarm(source)
        let streamURL = try await streaming.prepare(source)
        XCTAssertEqual(streamURL.pathExtension, "m3u8")
        let playlist = try String(contentsOf: streamURL)
        XCTAssertTrue(playlist.contains("#EXTM3U"))
        let streamedPlayer = AVPlayer(url: streamURL)
        streamedPlayer.play()
        for _ in 0..<160 {
            if streamedPlayer.currentItem?.status != .unknown { break }
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        XCTAssertEqual(streamedPlayer.currentItem?.status, .readyToPlay, streamedPlayer.currentItem?.error?.localizedDescription ?? "HLS should be ready")
        streamedPlayer.pause()

        let preparation = InlineMediaPreparation(cacheRoot: root.appendingPathComponent("cache"), useStreaming: false)
        await preparation.prewarm(source)
        let output = try await preparation.prepare(source)
        XCTAssertEqual(output.pathExtension, "mp4")
        XCTAssertTrue(FileManager.default.fileExists(atPath: output.path))
        XCTAssertEqual(try Data(contentsOf: source), original)
        let cached = try await preparation.prepare(source)
        XCTAssertEqual(output, cached)
        let asset = AVURLAsset(url: output)
        let playable = try await asset.load(.isPlayable)
        XCTAssertTrue(playable)
        let session = PlaybackSession()
        session.load(url: output, key: "fixture", title: "Fixture")
        session.start(at: 2, autoplay: false)
        for _ in 0..<80 {
            if abs(session.player.currentTime().seconds - 2) < 0.15 { break }
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        XCTAssertEqual(session.player.currentTime().seconds, 2, accuracy: 0.15)
        session.close()
    }
}
