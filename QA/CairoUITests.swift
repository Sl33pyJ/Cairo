import XCTest

final class CairoUITests: XCTestCase {
    private var cairo: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        let bundle = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent(".build/Cairo-QA.app")
        XCTAssertTrue(FileManager.default.fileExists(atPath: bundle.path), "Run QA/run-ui-tests.sh to stage Cairo-QA.app")
        cairo = XCUIApplication(url: bundle)
        cairo.launchArguments += ["--design-demo", "--demo-showcase"]
        cairo.launch()
        cairo.activate()
        XCTAssertTrue(cairo.buttons["qa.launcher"].waitForExistence(timeout: 15), "Cairo did not show its launcher")
    }

    override func tearDownWithError() throws {
        cairo?.terminate()
    }

    func testToastOpensOnOneClickAndNestedMenuResponds() {
        let launcher = cairo.buttons["qa.launcher"]
        for _ in 0..<3 {
            launcher.click()
            let anime = cairo.buttons["qa.quick.Anime"]
            XCTAssertTrue(anime.waitForExistence(timeout: 3), "First click should expose the icon rail")
            XCTAssertFalse(cairo.buttons["qa.submenu.Discover anime"].exists, "Submenu should stay hidden until selection")
            anime.click()
            XCTAssertTrue(cairo.buttons["qa.submenu.Discover anime"].waitForExistence(timeout: 3))
            launcher.click()
            XCTAssertFalse(cairo.buttons["qa.quick.Anime"].exists)
        }
    }

    func testSettingsBranchAndDiscoveryControls() {
        cairo.buttons["qa.launcher"].click()
        XCTAssertTrue(cairo.buttons["qa.quick.Settings"].waitForExistence(timeout: 3))
        cairo.buttons["qa.quick.Settings"].click()
        XCTAssertTrue(cairo.buttons["qa.submenu.Appearance"].waitForExistence(timeout: 3))
        XCTAssertTrue(cairo.buttons["qa.submenu.Motion"].exists)
        cairo.buttons["qa.quick.Anime"].click()
        cairo.buttons["qa.submenu.Discover anime"].click()
        XCTAssertTrue(cairo.textFields["Search anime"].waitForExistence(timeout: 3))
        XCTAssertTrue(cairo.menuButtons["Genres"].exists)
        XCTAssertTrue(cairo.menuButtons["Filters"].exists)
    }

    func testAppearanceLayout() {
        cairo.buttons["qa.launcher"].click()
        cairo.buttons["qa.quick.Settings"].click()
        cairo.buttons["qa.submenu.Appearance"].click()
        let appearance = XCTAttachment(screenshot: cairo.screenshot())
        appearance.name = "Appearance menu layout"
        appearance.lifetime = .keepAlways
        add(appearance)
    }
}
