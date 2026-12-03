import Foundation
import Testing
import ZenithCore

/// Port of the Android `TxnItemsTest`.
struct TxnItemsTests {
    private let food = UUID()
    private let dev = UUID()
    private let kabir = UUID()

    private var names: TxnNames {
        TxnNames(categories: [food: "Food"], payees: [dev: "Dev", kabir: "Kabir"])
    }

    private func txn(_ type: TxnType, _ amount: Int64, payee: UUID? = nil, created: Int64) -> ZenithCore.Transaction {
        .init(amount: amount, type: type, transactedAt: 1, createdAt: created, categoryId: food, payeeId: payee)
    }

    @Test func splitFoldsIntoOneItemWithYourShare() throws {
        let items = TxnItems.of(
            [
                txn(.expense, 123_000, created: 5),
                txn(.dueTo, 41_000, payee: dev, created: 5),
                txn(.dueTo, 41_000, payee: kabir, created: 5),
            ],
            names: names
        )
        let item = try #require(items.first)
        #expect(items.count == 1)
        #expect(item.tag == .shared)
        #expect(item.yourShare == 41_000)
        #expect(item.signedAmount == -123_000)
        #expect(item.people == ["Dev", "Kabir"])
        #expect(item.title == "Food")
        #expect(item.detail == "your share ₹410 · Dev owes ₹410 · Kabir owes ₹410")
    }

    @Test func dueWrittenOnItsOwnStaysItsOwnRow() {
        let items = TxnItems.of([txn(.expense, 100, created: 1), txn(.dueTo, 50, payee: dev, created: 2)], names: names)
        #expect(items.map(\.tag) == [nil, .owesYou])
        #expect(items.map(\.signedAmount) == [-100, 50])
        #expect(items.map(\.title) == ["Food", "Dev"])
    }

    @Test(arguments: [
        (TxnType.income, "Food", "Income", 5), (.dueFrom, "Dev", "Dev", -5),
        (.settlementFrom, "Dev paid you", "", 5), (.settlementTo, "You paid Dev", "", -5),
        (.transferIn, "Transfer", "Transfer", 5), (.transferOut, "Transfer", "Transfer", -5),
    ] as [(TxnType, String, String, Int64)])
    func titlesDetailAndSignByType(type: TxnType, title: String, detail: String, signed: Int64) {
        // Income carries no payee on Android; the others name them.
        let item = TxnItems.of([txn(type, 5, payee: type == .income ? nil : dev, created: 1)], names: names)[0]
        #expect(item.title == title)
        #expect(item.detail == detail)
        #expect(item.signedAmount == signed)
    }

    @Test func detailFollowsTheGrouping() {
        let items = TxnItems.of(
            [txn(.expense, 20_000_000, created: 1), txn(.dueTo, 10_707_000, payee: dev, created: 1)],
            names: names, grouping: .international
        )
        #expect(items[0].detail == "your share ₹92,930 · Dev owes ₹107,070")
    }

    @Test func dayLabels() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
            calendar.date(from: DateComponents(year: year, month: month, day: day))!
        }
        let today = date(2026, 10, 20)
        #expect(dayLabel(today, today: today, calendar: calendar) == "Today")
        #expect(dayLabel(date(2026, 10, 19), today: today, calendar: calendar) == "Yesterday")
        #expect(dayLabel(date(2026, 10, 3), today: today, calendar: calendar) == "3 Oct")
        #expect(dayLabel(date(2025, 10, 3), today: today, calendar: calendar) == "3 Oct 2025")
        var buddhist = Calendar(identifier: .buddhist)
        buddhist.timeZone = calendar.timeZone
        #expect(dayLabel(date(2025, 10, 3), today: today, calendar: buddhist) == "3 Oct 2025")
    }

    @Test func preferredCategoryFollowsThePreferenceWhileItApplies() {
        let other = ZenithCore.Category(name: "Uncategorized", isDefault: true)
        let meals = ZenithCore.Category(id: food, name: "Food")
        let categories = [other, meals]
        let history = [
            txn(.expense, 1, created: 1),
            // Newer, but filed automatically.
            ZenithCore.Transaction(amount: 1, type: .settlementTo, transactedAt: 1, createdAt: 9, categoryId: other.id),
        ]
        #expect(preferredCategory(.fixed(food), categories: categories, history: []) == food)
        #expect(preferredCategory(.lastUsed, categories: categories, history: history) == food)
        #expect(preferredCategory(.fixed(UUID()), categories: categories, history: history) == other.id)
        #expect(preferredCategory(nil, categories: categories, history: history) == other.id)
    }

    @Test func filtersPickTheirKinds() {
        #expect(TxnFilter.settlements.matches(txn(.settlementTo, 1, created: 1)))
        #expect(!TxnFilter.expense.matches(txn(.dueTo, 1, created: 1)))
        #expect(TxnFilter.all.matches(txn(.transferIn, 1, created: 1)))
    }
}
