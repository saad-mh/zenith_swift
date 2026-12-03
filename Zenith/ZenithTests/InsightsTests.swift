import Foundation
import Testing
import ZenithCore
@testable import Zenith

private let kolkata: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Asia/Kolkata")!
    return calendar
}()

private func day(_ month: Int, _ date: Int) -> Date {
    kolkata.date(from: DateComponents(year: 2026, month: month, day: date, hour: 12))!
}

/// Port of InsightsStateTest and HistoryTest, plus the loaded state.
@MainActor
struct InsightsTests {
    private func totals(_ count: Int) -> [CategoryTotal] {
        (1...count).map { CategoryTotal(categoryId: UUID(), amount: Int64($0) * 10) }
    }

    @Test func smallCategoriesGroupAsEverythingElse() {
        let top = CategoryShare.top(totals(6), names: [:])

        #expect(top.count == 5)
        #expect(top.last?.name == "Everything else" && top.last?.amount == 30)
        #expect(top.last?.categories.count == 2)
        #expect(CategoryShare.top(totals(5), names: [:]).count == 5)
        #expect(CategoryShare.top(totals(5), names: [:]).first?.name == "Uncategorized")
    }

    @Test func worstBudgetsAreOverThenNearing() {
        let lines = [(100, 10), (100, 90), (100, 120), (100, 86)].map {
            BudgetLine(categoryId: UUID(), limit: Int64($0.0), spent: Int64($0.1))
        }

        #expect(InsightsState.worst(lines).map(\.spent) == [120, 90])
    }

    @Test func fiveEntriesAreEnough() {
        #expect(!History(entries: 4, firstEntry: day(10, 20)).enough)
        #expect(History(entries: 4, firstEntry: day(10, 20)).toGo == 1)
        #expect(History(entries: 5, firstEntry: day(10, 20)).enough)
    }

    @Test func trendWaitsForTwoWeeks() {
        func ready(_ first: Date?) -> Bool {
            History(entries: 9, firstEntry: first).trendReady(today: day(10, 20), calendar: kolkata)
        }
        #expect(!ready(nil))
        #expect(!ready(day(10, 8)))
        #expect(ready(day(10, 7)))
    }

    @Test func theMonthIsBrokenDownByDayAndWeek() async throws {
        let store = try await seededStore()
        let food = DefaultCategories.all[2].id
        let transport = DefaultCategories.all[3].id
        func txn(_ amount: Int64, _ type: TxnType, _ at: Date, _ category: UUID) -> ZenithCore.Transaction {
            ZenithCore.Transaction(
                amount: amount, type: type, transactedAt: at.millis, createdAt: at.millis, categoryId: category
            )
        }
        try await store.save([
            txn(1_000_000, .income, day(10, 1), food), txn(30_000, .expense, day(10, 1), food),
            txn(20_000, .expense, day(10, 6), transport), txn(10_000, .expense, day(10, 6), food),
            txn(70_000, .expense, day(9, 6), food), txn(5, .dueTo, day(10, 6), food),
        ])

        let state = try await store.insights(
            monthsBack: 0, monthStartDay: 1, weekStart: .monday, today: day(10, 10), calendar: kolkata
        )

        #expect(state.daily.count == 10)
        #expect(state.daily[0] == 30_000 && state.daily[5] == 30_000 && state.daily[1] == 0)
        #expect(state.spentPerDay == 6_000)
        #expect(state.keptPercent == 94)
        #expect(state.shares.map(\.name) == ["Food", "Transport"])
        // 1 October 2026 is a Thursday, so the 6th is in the next week.
        #expect(state.weeks.map(\.amounts) == [[30_000, 0], [10_000, 20_000]])
        #expect(state.keptText == "Kept 94% of income")
        #expect(state.history.entries == 5)

        // A later week with nothing spent is still there, and an entry dated ahead waits for its day.
        try await store.save([txn(900_000, .expense, day(10, 28), food)])
        let later = try await store.insights(
            monthsBack: 0, monthStartDay: 1, weekStart: .monday, today: day(10, 20), calendar: kolkata
        )
        #expect(later.weeks.map(\.total) == [30_000, 30_000, 0, 0, 900_000])
        #expect(later.daily.count == 28)
        #expect(later.spentPerDay == 3_000)
        try await store.save([txn(60_001, .expense, day(10, 2), food)])
        try await store.save([txn(41_000, .expense, day(10, 2), food)])
        let over = try await store.insights(
            monthsBack: 0, monthStartDay: 1, weekStart: .monday, today: day(10, 20), calendar: kolkata
        )
        #expect(over.keptText == "Spent 6% more than income")

        let last = try await store.insights(
            monthsBack: 1, monthStartDay: 1, weekStart: .monday, today: day(10, 10), calendar: kolkata
        )
        #expect(!last.isCurrentMonth)
        #expect(last.summary.expense == 70_000)
        #expect(last.daily.count == 30)
        #expect(last.keptPercent == nil)
    }
}
