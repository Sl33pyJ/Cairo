import XCTest
@testable import AniFlow

final class PlaybackVisibilityTests: XCTestCase {
    func testAllControlsExpireTogetherAfterThreeSeconds() {
        let start = Date(timeIntervalSince1970: 100)
        var state = PlaybackVisibility(lastInteraction: start)
        XCTAssertTrue(state.visible(at: start.addingTimeInterval(2.9)))
        XCTAssertFalse(state.visible(at: start.addingTimeInterval(3)))
        state.lastInteraction = start.addingTimeInterval(5)
        XCTAssertTrue(state.visible(at: start.addingTimeInterval(6)))
    }
    func testOpenMenuAndAccessibilityKeepControlsAvailable() {
        let start = Date(timeIntervalSince1970: 100)
        var state = PlaybackVisibility(lastInteraction: start, menuOpen: true)
        XCTAssertTrue(state.visible(at: start.addingTimeInterval(100)))
        state.menuOpen = false
        XCTAssertFalse(state.visible(at: start.addingTimeInterval(100)))
        state.pinned = true
        XCTAssertTrue(state.visible(at: start.addingTimeInterval(100)))
    }
    func testSkipOnlyWithinProvidedInterval() {
        let interval = SkipInterval(interval: .init(startTime: 90, endTime: 180), skipType: "op")
        XCTAssertFalse(interval.contains(89.9))
        XCTAssertTrue(interval.contains(90))
        XCTAssertTrue(interval.contains(179.9))
        XCTAssertFalse(interval.contains(180))
    }
}
