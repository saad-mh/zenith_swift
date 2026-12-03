import Foundation
import Observation
import ZenithCore

/// Spending so far this month, and the month before it up to the same day.
nonisolated struct MonthSpend: Equatable, Sendable {
    let period: MonthPeriod
    let spent: Int64
    let lastAtSamePoint: Int64
    let thisSoFar: [Int64]
    let lastMonth: [Int64]

    /// Positive when this month is ahead of the last one.
    var difference: Int64 { spent - lastAtSamePoint }

    init(period: MonthPeriod, cumulative: CumulativeSpend, today: Date, calendar: Calendar) {
        let day = max(BudgetRules.elapsedDays(period, today: today, calendar: calendar) - 1, 0)
        self.period = period
        thisSoFar = Array(cumulative.thisMonth.prefix(day + 1))
        lastMonth = cumulative.previousMonth
        spent = thisSoFar.last ?? 0
        lastAtSamePoint = lastMonth.indices.contains(day) ? lastMonth[day] : lastMonth.last ?? 0
    }

    func comparison(lastMonthName: String, grouping: NumberFormat) -> String {
        if lastMonth.last ?? 0 == 0 { return "Nothing spent in \(lastMonthName) to compare with" }
        if difference == 0 { return "Same as \(lastMonthName) at this point" }
        let amount = MoneyFormatter.format(abs(difference), grouping: grouping).text
        return "\(amount) \(difference < 0 ? "less" : "more") than \(lastMonthName) at this point"
    }
}

/// The oldest balance someone still owes the user.
nonisolated struct Nudge: Equatable, Sendable {
    let line: PayeeBalanceLine
    let daysOpen: Int

    var pending: String {
        switch daysOpen {
        case 0: "Pending since today"
        case 1: "1 day pending"
        default: "\(daysOpen) days pending"
        }
    }

    init?(shared: SharedBalanceSummary, today: Date, calendar: Calendar) {
        guard let line = shared.oldestFirst.first(where: { $0.direction == .owesYou }) else { return nil }
        let since = line.oldestOpenAt.map(Date.init(millis:)) ?? today
        let days = calendar.dateComponents(
            [.day], from: calendar.startOfDay(for: since), to: calendar.startOfDay(for: today)
        ).day ?? 0
        self.line = line
        daysOpen = max(days, 0)
    }
}

nonisolated struct OverviewState: Sendable {
    struct Day: Identifiable, Sendable {
        let label: String
        var items: [TxnItem]
        var id: String { label }
    }

    static let recentCount = 5

    let netPosition: NetPosition
    let spend: MonthSpend
    let shared: SharedBalanceSummary
    let nudge: Nudge?
    /// The latest entries by day, newest first. Empty on a fresh install.
    let recent: [Day]
}

extension ZenithStore {
    /// One read of the store, so every figure comes from the same rows, and the sums stay off the main actor.
    func overview(monthStartDay: Int, today: Date, calendar: Calendar, grouping: NumberFormat) throws -> OverviewState {
        let all = try transactions()
        let shared = try sharedBalances()
        let period = MonthPeriod.containing(today, startDay: monthStartDay, calendar: calendar)
        let cumulative = SpendAnalytics.cumulativeSpend(
            all, period: period, previous: period.previous(calendar: calendar), calendar: calendar
        )
        // Folded before counting, so a split counts as one of the five.
        var days: [OverviewState.Day] = []
        let items = TxnItems.of(all, names: try transactionNames(), grouping: grouping)
        for item in items.prefix(OverviewState.recentCount) {
            let label = dayLabel(Date(millis: item.txn.transactedAt), today: today, calendar: calendar)
            if days.last?.label == label {
                days[days.count - 1].items.append(item)
            } else {
                days.append(OverviewState.Day(label: label, items: [item]))
            }
        }
        return OverviewState(
            netPosition: NetPosition(accounts: AccountBalance.of(try accounts(), transactions: all), shared: shared),
            spend: MonthSpend(period: period, cumulative: cumulative, today: today, calendar: calendar),
            shared: shared, nudge: Nudge(shared: shared, today: today, calendar: calendar), recent: days
        )
    }
}

@Observable
final class OverviewModel {
    /// Nil until the first read, so the screen never shows a false zero.
    private(set) var state: OverviewState?
    private(set) var failed = false

    func load(from store: ZenithStore, monthStartDay: Int, grouping: NumberFormat) async {
        do {
            state = try await store.overview(
                monthStartDay: monthStartDay, today: .now, calendar: .zenith, grouping: grouping
            )
            failed = false
        } catch {
            failed = true
        }
    }
}
