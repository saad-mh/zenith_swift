import XCTest

final class ZenithUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func launch(_ data: String = "-empty-data", arguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [data] + arguments
        app.launch()
        return app
    }

    @MainActor
    private func assertTitle(_ title: String, in app: XCUIApplication, line: UInt = #line) {
        XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 10), "no \(title) screen", line: line)
    }

    @MainActor
    private func back(in app: XCUIApplication) {
        app.navigationBars.buttons.element(boundBy: 0).tap()
    }

    @MainActor
    private func closeSheet(_ title: String, in app: XCUIApplication, line: UInt = #line) {
        app.buttons["Close"].tap()
        XCTAssertTrue(app.navigationBars[title].waitForNonExistence(timeout: 10), "\(title) still open", line: line)
    }

    @MainActor
    func testTabSwitching() {
        let app = launch()
        assertTitle("Overview", in: app)
        for tab in ["Insights", "Settings", "Overview"] {
            app.tabBars.buttons[tab].tap()
            assertTitle(tab, in: app)
        }
    }

    @MainActor
    func testAddSheetOpensFromEveryTabAndCloses() {
        let app = launch()
        for tab in ["Overview", "Insights", "Settings"] {
            app.tabBars.buttons[tab].tap()
            app.buttons["Add transaction"].tap()
            assertTitle("Add transaction", in: app)
            closeSheet("Add transaction", in: app)
            assertTitle(tab, in: app)
        }
    }

    @MainActor
    func testWholeAccessoryOpensTheSheet() {
        let app = launch()
        app.buttons["Add transaction"].coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.5)).tap()
        assertTitle("Add transaction", in: app)
    }

    @MainActor
    func testDebugSwatchesOpen() {
        let app = launch()
        app.tabBars.buttons["Settings"].tap()
        scrollTo(app.buttons["Swatches"], in: app)
        app.buttons["Swatches"].tap()
        assertTitle("Swatches", in: app)
    }

    @MainActor
    private func scrollTo(_ element: XCUIElement, in app: XCUIApplication) {
        _ = element.waitForExistence(timeout: 5)
        for _ in 0..<12 where !(element.exists && element.isHittable) { app.swipeUp() }
    }

    @MainActor
    func testFirstRunOverviewOffersToStart() {
        let app = launch()
        XCTAssertTrue(app.staticTexts["Start with one entry"].waitForExistence(timeout: 10))
        app.buttons["Add your first transaction"].tap()
        assertTitle("Add transaction", in: app)
        closeSheet("Add transaction", in: app)
        scrollTo(app.buttons["Add an account balance first"], in: app)
        app.buttons["Add an account balance first"].tap()
        assertTitle("Accounts", in: app)
    }

    @MainActor
    func testOverviewShowsTheRecords() {
        let app = launch("-sample-data")
        XCTAssertTrue(app.staticTexts["Between friends"].waitForExistence(timeout: 10))
        keepScreenshot("overview", of: app)
        scrollTo(app.staticTexts["Third Wave Coffee"], in: app)
        XCTAssertTrue(app.staticTexts["Third Wave Coffee"].exists || app.cells.containing(
            NSPredicate(format: "label CONTAINS 'Third Wave Coffee'")).firstMatch.exists)
        app.buttons["Profile and settings"].tap()
        assertTitle("Settings", in: app)
    }

    @MainActor
    func testOverviewAtTheLargestTextSize() {
        let app = launch(
            "-sample-data", arguments: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        )
        assertTitle("Overview", in: app)
        keepScreenshot("overview-largest-text", of: app)
        scrollTo(app.buttons["People"], in: app)
        app.buttons["People"].tap()
        assertTitle("People", in: app)
    }

    @MainActor
    private func keepScreenshot(_ name: String, of app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    private func openFromOverview(_ title: String, in app: XCUIApplication) {
        scrollTo(app.buttons[title], in: app)
        app.buttons[title].tap()
    }

    @MainActor
    func testEditAndRepeatOpenTheSheet() {
        let app = launch()
        openFromOverview("Transactions", in: app)
        for (button, title) in [("Edit sample", "Edit transaction"), ("Repeat sample", "Repeat transaction")] {
            app.buttons[button].tap()
            assertTitle(title, in: app)
            closeSheet(title, in: app)
            assertTitle("Transactions", in: app)
        }
    }

    @MainActor
    func testComponentGalleryOpens() {
        let app = launch()
        app.tabBars.buttons["Settings"].tap()
        scrollTo(app.buttons["Components"], in: app)
        app.buttons["Components"].tap()
        assertTitle("Components", in: app)
    }

    @MainActor
    func testEveryDestinationOpensAndCloses() {
        let app = launch()
        openFromOverview("Transactions", in: app)
        assertTitle("Transactions", in: app)
        back(in: app)

        openFromOverview("People", in: app)
        assertTitle("People", in: app)
        app.buttons["Sample person"].tap()
        assertTitle("Person", in: app)
        back(in: app)
        assertTitle("People", in: app)
        back(in: app)
        assertTitle("Overview", in: app)

        app.tabBars.buttons["Insights"].tap()
        for title in ["Budgets", "People", "Categories"] {
            app.buttons[title].tap()
            assertTitle(title, in: app)
            back(in: app)
            assertTitle("Insights", in: app)
        }

        app.buttons["Categories"].tap()
        app.buttons["Default category"].tap()
        assertTitle("Default category", in: app)
        back(in: app)
        assertTitle("Categories", in: app)
        back(in: app)
        assertTitle("Insights", in: app)

        app.tabBars.buttons["Settings"].tap()
        let pages = [
            "Categories", "People", "Budgets", "Appearance", "Month starts on", "Week starts on", "Default split", "Accounts", "Default category",
            "Licences",
        ]
        for title in pages {
            scrollTo(app.buttons[title], in: app)
            app.buttons[title].tap()
            assertTitle(title, in: app)
            back(in: app)
            assertTitle("Settings", in: app)
        }
    }
}
