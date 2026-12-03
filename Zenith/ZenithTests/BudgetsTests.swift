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

@MainActor
struct BudgetsScreenStateTests {
    private let food = DefaultCategories.all[2].id
    private let transport = DefaultCategories.all[3].id

    private func state(_ store: ZenithStore, back: Int = 0) async throws -> BudgetsState {
        try await store.budgetsState(monthsBack: back, monthStartDay: 1, today: day(10, 20), calendar: kolkata)
    }

    private func spend(_ amount: Int64, _ at: Date, _ category: UUID) -> ZenithCore.Transaction {
        ZenithCore.Transaction(
            amount: amount, type: .expense, transactedAt: at.millis, createdAt: at.millis, categoryId: category
        )
    }

    @Test func anEmptyMonthOffersSuggestionsAndLastMonthsBudgets() async throws {
        let store = try await seededStore()
        try await store.save([spend(300_000, day(7, 5), food), spend(600_000, day(8, 5), transport)])
        let september = MonthPeriod.containing(day(9, 5), calendar: kolkata)
        try await store.saveBudget(september, categoryId: food, limit: 5_000, today: day(9, 5), calendar: kolkata)

        let shown = try await state(store)

        #expect(shown.summary == nil)
        #expect(shown.canCopyLastMonth)
        #expect(shown.suggestions.map(\.categoryId) == [transport, food])
        #expect(shown.suggestions.map(\.limit) == [200_000, 100_000])
        // A past month cannot be changed, so it offers nothing.
        let earlier = try await state(store, back: 2)
        #expect(!earlier.month.editable && earlier.suggestions.isEmpty && !earlier.canCopyLastMonth)
        #expect(try await state(store, back: 99).history.count == BudgetsState.historyMonths)
    }

    @Test func troubledBudgetsComeFirstAndUnbudgetedCategoriesCanBeAdded() async throws {
        let store = try await seededStore()
        let october = MonthPeriod.containing(day(10, 20), calendar: kolkata)
        try await store.saveBudgets(
            october, limits: [(food, 100_000), (transport, 10_000)], today: day(10, 20), calendar: kolkata
        )
        try await store.save([spend(12_000, day(10, 2), transport)])

        let shown = try await state(store)

        #expect(shown.lines.map(\.categoryId) == [transport, food])
        #expect(shown.lines.first?.words(grouping: .indian) == "₹20 over")
        #expect(shown.lines.last?.words(grouping: .indian) == "On track · ₹1,000 left")
        #expect(!shown.unbudgeted.contains { $0.id == food })
        #expect(shown.unbudgeted.allSatisfy { $0.txnType == .expense })
        #expect(shown.suggestions.isEmpty)
        #expect(shown.daysLeft == 12)
        #expect(shown.summary?.health == .onTrack)
    }

    @Test func savingSeveralLimitsIsAllOrNothingAndRemovingHidesOne() async throws {
        let store = try await seededStore()
        let october = MonthPeriod.containing(day(10, 20), calendar: kolkata)

        await #expect(throws: UseCaseError.amountNotPositive) {
            try await store.saveBudgets(october, limits: [(food, 1), (transport, 0)], today: day(10, 20), calendar: kolkata)
        }
        #expect(try await state(store).summary == nil)
        try await store.saveBudgets(october, limits: [(nil, 5), (food, 1)], today: day(10, 20), calendar: kolkata)
        try await store.removeBudget(nil, in: october, today: day(10, 20), calendar: kolkata)

        let shown = try await state(store)
        #expect(shown.month.overall == nil)
        #expect(shown.lines.map(\.categoryId) == [food])
    }
}
