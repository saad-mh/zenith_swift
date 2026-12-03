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
    func testInsightsWithoutHistory() {
        let app = launch()
        app.tabBars.buttons["Insights"].tap()
        XCTAssertTrue(app.staticTexts["Not enough history yet"].waitForExistence(timeout: 10))
        keepScreenshot("insights-empty", of: app)
    }

    @MainActor
    func testInsightsInEveryPalette() {
        for (name, arguments) in [
            ("light", ["-appearance_mode", "light"]), ("dark", ["-appearance_mode", "dark"]),
            ("mono", ["-appearance_mode", "light", "-palette", "monochrome"]),
        ] {
            let app = launch("-sample-data", arguments: arguments)
            app.tabBars.buttons["Insights"].tap()
            XCTAssertTrue(app.staticTexts["Cash flow"].waitForExistence(timeout: 10))
            keepScreenshot("insights-\(name)-1", of: app)
            for page in 2...5 {
                app.swipeUp()
                keepScreenshot("insights-\(name)-\(page)", of: app)
            }
            app.terminate()
        }
    }

    @MainActor
    func testInsightsMonthSteps() {
        let app = launch("-sample-data")
        app.tabBars.buttons["Insights"].tap()
        let next = app.buttons["Next month"]
        XCTAssertTrue(next.waitForExistence(timeout: 10))
        XCTAssertFalse(next.isEnabled)
        app.buttons["Previous month"].tap()
        XCTAssertTrue(next.wait(for: \.isEnabled, toEqual: true, timeout: 10))
    }

    @MainActor
    func testBudgetsShowAndAddOne() {
        let app = launch("-sample-data")
        openFromOverview("Budgets", in: app)
        XCTAssertTrue(app.staticTexts["left this month"].waitForExistence(timeout: 10)
            || app.otherElements.containing(NSPredicate(format: "label CONTAINS 'left this month'")).firstMatch.exists)
        keepScreenshot("budgets", of: app)
        app.buttons["New budget"].tap()
        app.buttons.containing(NSPredicate(format: "label CONTAINS 'Category'")).firstMatch.tap()
        app.buttons["Transport"].tap()
        let limit = app.textFields["Monthly limit in ₹"]
        limit.tap()
        limit.typeText("2500")
        app.buttons["Save"].tap()
        let row = app.buttons.containing(NSPredicate(format: "label CONTAINS 'Transport'")).firstMatch
        scrollTo(row, in: app)
        XCTAssertTrue(row.exists)
        keepScreenshot("budgets-added", of: app)
    }

    @MainActor
    func testBudgetsEmptyState() {
        let app = launch()
        openFromOverview("Budgets", in: app)
        XCTAssertTrue(app.staticTexts["Set your first budget"].waitForExistence(timeout: 10))
        keepScreenshot("budgets-empty", of: app)
        app.buttons["Previous month"].tap()
        XCTAssertTrue(app.staticTexts["No budgets were set for this month."].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["New budget"].exists)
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
    private func row(_ text: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.containing(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    @MainActor
    func testEditAndRepeatOpenTheSheet() {
        let app = launch("-sample-data")
        openFromOverview("Transactions", in: app)
        for (button, title) in [("Edit", "Edit transaction"), ("Repeat", "Repeat transaction")] {
            let coffee = row("Third Wave Coffee", in: app)
            XCTAssertTrue(coffee.waitForExistence(timeout: 10))
            coffee.tap()
            assertTitle("Entry", in: app)
            // Below the fold of the half-height sheet.
            scrollTo(app.buttons[button], in: app)
            app.buttons[button].tap()
            assertTitle(title, in: app)
            closeSheet(title, in: app)
            assertTitle("Transactions", in: app)
        }
    }

    @MainActor
    func testDeletingASplitFromItsDetail() {
        let app = launch("-sample-data")
        openFromOverview("Transactions", in: app)
        let dinner = row("Dinner", in: app)
        XCTAssertTrue(dinner.waitForExistence(timeout: 10))
        keepScreenshot("transactions", of: app)
        dinner.tap()
        assertTitle("Entry", in: app)
        keepScreenshot("transactions-detail", of: app)
        XCTAssertFalse(app.buttons["Edit"].exists)
        scrollTo(app.buttons["Delete"], in: app)
        app.buttons["Delete"].tap()
        // The row's own button is still behind the dialog: confirm with the last one.
        let confirm = app.buttons.matching(identifier: "Delete")
        XCTAssertTrue(app.buttons["Keep it"].waitForExistence(timeout: 5) || confirm.count > 1)
        confirm.element(boundBy: confirm.count - 1).tap()
        XCTAssertTrue(dinner.waitForNonExistence(timeout: 10))
        assertTitle("Transactions", in: app)
    }

    @MainActor
    func testSearchNarrowsTheListAndSaysWhenNothingMatches() {
        let app = launch("-sample-data")
        openFromOverview("Transactions", in: app)
        XCTAssertTrue(row("Third Wave Coffee", in: app).waitForExistence(timeout: 10))
        let field = app.searchFields.firstMatch
        if !field.exists { app.swipeDown() }
        field.tap()
        field.typeText("metro")
        XCTAssertTrue(row("Third Wave Coffee", in: app).waitForNonExistence(timeout: 10))
        XCTAssertTrue(row("Metro card", in: app).exists)
        field.typeText("zzz")
        XCTAssertTrue(app.staticTexts["No results"].waitForExistence(timeout: 10))
        keepScreenshot("transactions-no-results", of: app)
    }

    @MainActor
    func testAddingASumFromTheKeypad() {
        let app = launch()
        app.buttons["Add transaction"].tap()
        assertTitle("Add transaction", in: app)
        for key in ["1", "2", "0", "Plus", "4", "5", "Decimal point", "5"] {
            app.buttons[key].tap()
        }
        XCTAssertTrue(app.staticTexts["= ₹165.50"].waitForExistence(timeout: 5))
        keepScreenshot("add-amount", of: app)
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Details'")).firstMatch.tap()
        assertTitle("Details", in: app)
        let note = app.textFields["Merchant or note"]
        note.tap()
        note.typeText("Stationery")
        keepScreenshot("add-details", of: app)
        app.buttons["Save expense · ₹165.50"].tap()
        XCTAssertTrue(app.navigationBars["Details"].waitForNonExistence(timeout: 10))
        openFromOverview("Transactions", in: app)
        XCTAssertTrue(row("Stationery", in: app).waitForExistence(timeout: 10))
    }

    @MainActor
    func testSplittingAnExpenseOffersARequest() {
        let app = launch()
        app.buttons["Add transaction"].tap()
        assertTitle("Add transaction", in: app)
        for key in ["9", "0", "0"] { app.buttons[key].tap() }
        app.buttons["Split with others"].tap()
        assertTitle("Split", in: app)
        let name = app.textFields["New person"]
        name.tap()
        name.typeText("Asha\n")
        let request = app.switches["Share a payment request after saving"]
        scrollTo(request, in: app)
        // The switch itself sits at the trailing edge of its row.
        request.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        keepScreenshot("split", of: app)
        let save = app.buttons["Save · others owe ₹450"]
        scrollTo(save, in: app)
        save.tap()
        assertTitle("Saved", in: app)
        XCTAssertTrue(app.buttons["Share request"].exists)
        keepScreenshot("split-saved", of: app)
        app.buttons["Done"].tap()
        XCTAssertTrue(app.navigationBars["Saved"].waitForNonExistence(timeout: 10))
        openFromOverview("Transactions", in: app)
        XCTAssertTrue(row("900", in: app).waitForExistence(timeout: 10))
    }

    @MainActor
    func testAddingAtTheLargestTextSize() {
        let app = launch(
            "-empty-data", arguments: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        )
        app.buttons["Add transaction"].tap()
        assertTitle("Add transaction", in: app)
        // Every key and Save are on screen without scrolling.
        for key in ["1", "0", "Minus", "Backspace"] { XCTAssertTrue(app.buttons[key].isHittable) }
        app.buttons["1"].tap()
        XCTAssertTrue(app.buttons["Save expense · ₹1"].isHittable)
        keepScreenshot("add-largest-text", of: app)
    }

    @MainActor
    func testSettlingWithAPerson() {
        let app = launch("-sample-data")
        openFromOverview("People", in: app)
        let asha = row("Asha", in: app)
        XCTAssertTrue(asha.waitForExistence(timeout: 10))
        keepScreenshot("people", of: app)
        asha.tap()
        assertTitle("Asha", in: app)
        keepScreenshot("payee", of: app)
        app.buttons["Share a statement"].tap()
        assertTitle("Statement", in: app)
        keepScreenshot("payee-statement", of: app)
        closeSheet("Statement", in: app)
        app.buttons["Record settlement"].tap()
        assertTitle("Record settlement", in: app)
        keepScreenshot("payee-settle", of: app)
        app.buttons["Save"].tap()
        XCTAssertTrue(app.navigationBars["Record settlement"].waitForNonExistence(timeout: 10))
        let remove = app.buttons["Remove Asha"]
        scrollTo(remove, in: app)
        XCTAssertTrue(remove.exists)
        keepScreenshot("payee-settled", of: app)
    }

    @MainActor
    func testAddingAPerson() {
        let app = launch()
        openFromOverview("People", in: app)
        XCTAssertTrue(app.buttons["Add a person"].waitForExistence(timeout: 10))
        app.buttons["Add a person"].tap()
        let name = app.textFields["Name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Ravi")
        app.buttons["Save"].tap()
        XCTAssertTrue(row("Ravi", in: app).waitForExistence(timeout: 10))
    }

    @MainActor
    func testAddingACategory() {
        let app = launch("-sample-data")
        openFromInsights("Categories", in: app)
        XCTAssertTrue(row("Food", in: app).waitForExistence(timeout: 10))
        keepScreenshot("category-list", of: app)
        app.buttons["Add category"].tap()
        let name = app.textFields["Name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Snacks")
        keepScreenshot("category-add", of: app)
        app.buttons["Save"].tap()
        let snacks = row("Snacks", in: app)
        scrollTo(snacks, in: app)
        // To the end of the list, clear of the accessory and tab bar that float over its bottom.
        app.swipeUp()
        keepScreenshot("category-before", of: app)
        snacks.tap()
        assertTitle("Edit category", in: app)
    }

    @MainActor
    private func openFromInsights(_ title: String, in app: XCUIApplication) {
        app.tabBars.buttons["Insights"].tap()
        openFromOverview(title, in: app)
        assertTitle(title, in: app)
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
        back(in: app)
        assertTitle("Overview", in: app)

        app.tabBars.buttons["Insights"].tap()
        for title in ["Budgets", "People", "Categories"] {
            openFromOverview(title, in: app)
            assertTitle(title, in: app)
            back(in: app)
            assertTitle("Insights", in: app)
        }

        openFromOverview("Categories", in: app)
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
