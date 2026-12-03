import XCTest

final class ZenithUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testLaunch() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.staticTexts["Zenith"].waitForExistence(timeout: 10))
        app.buttons["Swatches"].tap()
        XCTAssertTrue(app.staticTexts["monochrome dark"].waitForExistence(timeout: 10))
    }
}
