import XCTest

final class ZenithUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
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
            app.buttons["Close"].tap()
            assertTitle(tab, in: app)
        }
    }

    @MainActor
    func testEditAndRepeatOpenTheSheet() {
        let app = launch()
        app.buttons["Transactions"].tap()
        for (button, title) in [("Edit sample", "Edit transaction"), ("Repeat sample", "Repeat transaction")] {
            app.buttons[button].tap()
            assertTitle(title, in: app)
            app.buttons["Close"].tap()
            assertTitle("Transactions", in: app)
        }
    }

    @MainActor
    func testEveryDestinationOpensAndCloses() {
        let app = launch()
        app.buttons["Transactions"].tap()
        assertTitle("Transactions", in: app)
        back(in: app)

        app.buttons["People"].tap()
        app.buttons["Sample person"].tap()
        assertTitle("Person", in: app)
        back(in: app)
        back(in: app)
        assertTitle("Overview", in: app)

        app.tabBars.buttons["Insights"].tap()
        for title in ["Budgets", "Categories"] {
            app.buttons[title].tap()
            assertTitle(title, in: app)
            back(in: app)
            assertTitle("Insights", in: app)
        }

        app.tabBars.buttons["Settings"].tap()
        let pages = [
            "Appearance", "Month starts on", "Week starts on", "Default split", "Accounts", "Default category",
            "Licences",
        ]
        for title in pages {
            app.buttons[title].tap()
            assertTitle(title, in: app)
            back(in: app)
            assertTitle("Settings", in: app)
        }
    }
}
