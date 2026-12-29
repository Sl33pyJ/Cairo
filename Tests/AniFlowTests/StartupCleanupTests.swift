import XCTest
@testable import AniFlow

final class StartupCleanupTests: XCTestCase {
    func testCleanupOnlyRemovesOldRecognizedGeneratedFiles() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? fm.removeItem(at: root) }
        let art = root.appendingPathComponent("ArtworkV1")
        let media = root.appendingPathComponent("InlineMedia")
        try fm.createDirectory(at: art, withIntermediateDirectories: true)
        try fm.createDirectory(at: media, withIntermediateDirectories: true)
        let old = art.appendingPathComponent(String(repeating: "a", count: 64) + ".img")
        let recent = art.appendingPathComponent(String(repeating: "b", count: 64) + ".img")
        let personal = art.appendingPathComponent("personal.img")
        let copy = media.appendingPathComponent(String(repeating: "c", count: 64) + ".mp4")
        let partial = media.appendingPathComponent(UUID().uuidString + ".partial.mp4")
        for file in [old, recent, personal, copy, partial] { try Data([1]).write(to: file) }
        let now = Date()
        for file in [old, personal, copy, partial] {
            try fm.setAttributes([.modificationDate: now.addingTimeInterval(-40 * 86400)], ofItemAtPath: file.path)
        }
        let result = StartupCleanup.run(root: root, now: now)
        XCTAssertEqual(result.files, 2)
        for file in [recent, personal, copy] { XCTAssertTrue(fm.fileExists(atPath: file.path)) }
        for file in [old, partial] { XCTAssertFalse(fm.fileExists(atPath: file.path)) }
    }
}
