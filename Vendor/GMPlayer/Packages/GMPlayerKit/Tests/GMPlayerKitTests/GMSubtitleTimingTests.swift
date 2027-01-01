import Foundation
import XCTest
@testable import GMPlayerKit

final class GMSubtitleTimingTests: XCTestCase {
    func testWebVTTCuesUseTheSameZeroBasedClockAsMedia() throws {
        let ffmpeg = ["/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg", "/usr/bin/ffmpeg"]
            .first { FileManager.default.isExecutableFile(atPath: $0) }
        guard let ffmpeg else { throw XCTSkip("ffmpeg is not installed") }

        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let captions = root.appendingPathComponent("captions.srt")
        let movie = root.appendingPathComponent("fixture.mkv")
        try "1\n00:00:01,000 --> 00:00:02,000\nTiming check\n".write(to: captions, atomically: true, encoding: .utf8)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: ffmpeg)
        process.arguments = ["-nostdin", "-v", "error",
                             "-f", "lavfi", "-i", "color=c=black:s=64x64:r=10:d=4",
                             "-i", captions.path, "-c:v", "libx264", "-c:s", "srt",
                             "-shortest", "-y", movie.path]
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw XCTSkip("Synthetic fixture encoder unavailable") }

        let source = try XCTUnwrap(GMFileByteSource(path: movie.path))
        let session = try GMStreamSession(source: source)
        let subtitle = try XCTUnwrap(session.tracks.first { $0.kind == .subtitle })
        let segment = try String(decoding: session.subtitleSegment(source: subtitle.sourceIndex, 0), as: UTF8.self)
        XCTAssertTrue(segment.contains("X-TIMESTAMP-MAP=MPEGTS:0,LOCAL:00:00:00.000"), segment)
        XCTAssertTrue(segment.contains("00:00:01.000 --> 00:00:02.000"), segment)
        XCTAssertTrue(segment.contains("Timing check"), segment)
    }
}
