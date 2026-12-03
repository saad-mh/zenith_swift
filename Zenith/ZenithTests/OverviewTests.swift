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

/// Port of OverviewStateTest, plus the loaded state.
@MainActor
struct OverviewTests {
    private let food = DefaultCategories.all[2].id

    private func expense(_ amount: Int64, _ at: Date) -> ZenithCore.Transaction {
        ZenithCore.Transaction(amount: amount, type: .expense, transactedAt: at.millis, createdAt: at.millis)
    }

    private func spend(_ rows: [ZenithCore.Transaction], today: Date) -> MonthSpend {
        let period = MonthPeriod.containing(today, calendar: kolkata)
        let cumulative = SpendAnalytics.cumulativeSpend(
            rows, period: period, previous: period.previous(calendar: kolkata), calendar: kolkata
        )
        return MonthSpend(period: period, cumulative: cumulative, today: today, calendar: kolkata)
    }

    @Test func comparesWithLastMonthOnTheSameDay() {
        let spend = spend(
            [expense(500, day(9, 1)), expense(4_500, day(9, 2)), expense(9_000, day(9, 20)),
             expense(1_000, day(10, 1)), expense(2_000, day(10, 3))],
            today: day(10, 3)
        )

        #expect(spend.spent == 3_000)
        #expect(spend.difference == -2_000)
        #expect(spend.thisSoFar == [1_000, 1_000, 3_000])
        #expect(spend.comparison(lastMonthName: "Sep", grouping: .indian) == "₹20 less than Sep at this point")
    }

    @Test func aLongerMonthComparesWithTheEndOfAShorterOne() {
        let spend = spend([expense(700, day(2, 28)), expense(700, day(3, 31))], today: day(3, 31))

        #expect(spend.lastAtSamePoint == 700)
        #expect(spend.comparison(lastMonthName: "Feb", grouping: .indian) == "Same as Feb at this point")
    }

    @Test func saysSoWhenThereIsNothingToCompare() {
        let spend = spend([expense(100, day(10, 1))], today: day(10, 3))

        #expect(spend.comparison(lastMonthName: "Sep", grouping: .indian) == "Nothing spent in Sep to compare with")
    }

    @Test func nudgesTheOldestPersonWhoOwesYou() {
        func nudge(_ lines: [PayeeBalanceLine]) -> Nudge? {
            Nudge(shared: SharedBalances.summarize(lines), today: day(10, 3), calendar: kolkata)
        }
        let owedByYou = PayeeBalanceLine(payeeId: UUID(), name: "A", net: -100, oldestOpenAt: 0)
        let owing = PayeeBalanceLine(payeeId: UUID(), name: "B", net: 100, oldestOpenAt: day(10, 1).millis)

        #expect(nudge([owedByYou]) == nil)
        #expect(nudge([owedByYou, owing])?.line.name == "B")
        #expect(nudge([owing])?.daysOpen == 2)
        #expect(nudge([owing])?.pending == "2 days pending")
    }

    @Test func aFreshInstallHasNoRecentRows() async throws {
        let state = try await OverviewState.load(
            from: try await seededStore(), monthStartDay: 1, today: day(10, 3), calendar: kolkata, grouping: .indian
        )

        #expect(state.recent.isEmpty)
        #expect(state.netPosition.net == 0)
        #expect(state.nudge == nil)
    }

    @Test func recentCountsASplitOnceAndGroupsByDay() async throws {
        let store = try await seededStore()
        let asha = Payee(name: "Asha")
        try await store.save(asha)
        try await store.saveSplit(
            total: 900, shares: [asha.id: 300], transactedAt: day(10, 3).millis, now: 1, categoryId: food
        )
        try await store.save((1...6).map { expense(Int64($0), day(10, $0 <= 2 ? 3 : 1).addingTimeInterval(Double(-$0))) })

        let state = try await OverviewState.load(
            from: store, monthStartDay: 1, today: day(10, 3), calendar: kolkata, grouping: .indian
        )

        #expect(state.recent.map(\.label) == ["Today", "1 Oct"])
        #expect(state.recent.flatMap(\.items).map(\.txn.amount) == [900, 1, 2, 3, 4])
        #expect(state.shared.owedToYou == 300)
    }

    @Test func tagTonesFollowTheDirection() {
        #expect(TxnTag.owesYou.tone == .caution)
        #expect(TxnTag.youOwe.tone == .negative)
        #expect(TxnTag.settled.tone == .positive)
        #expect(TxnTag.shared.tone == .neutral)
    }
}
