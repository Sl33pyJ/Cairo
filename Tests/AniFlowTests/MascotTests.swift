import XCTest
import CoreGraphics
@testable import AniFlow

final class MascotTests: XCTestCase {
    func testMascotsFitTheirCanvas() {
        let canvas = CGRect(x: 0, y: 0, width: 100, height: 100)
        for mascot in MenuMascot.allCases {
            let path = MascotPaths.scaled(mascot, in: canvas)
            XCTAssertFalse(path.isEmpty)
            XCTAssertTrue(canvas.contains(path.boundingBoxOfPath), mascot.rawValue)
        }
    }
}
