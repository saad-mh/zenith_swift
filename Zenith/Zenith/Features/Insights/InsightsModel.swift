import Foundation
import Observation
import ZenithCore

/// How much has been recorded: income and expense entries, and the day of the first one.
nonisolated struct History: Equatable, Sendable {
    static let entriesNeeded = 5
    static let trendDays = 14

    let entries: Int
    let firstEntry: Date?

    var enough: Bool { entries >= Self.entriesNeeded }
    var toGo: Int { max(Self.entriesNeeded - entries, 0) }

    /// A trend over a few days would mislead, so it waits for two weeks.
    func trendReady(today: Date, calendar: Calendar) -> Bool {
        guard let firstEntry,
              let latest = calendar.date(byAdding: .day, value: 1 - Self.trendDays, to: calendar.startOfDay(for: today))
        else { return false }
        return calendar.startOfDay(for: firstEntry) <= latest
    }
}

nonisolated struct CategoryShare: Identifiable, Equatable, Sendable {
    let name: String
    let amount: Int64
    /// The categories it stands for: one, or all of "Everything else".
    let categories: Set<UUID?>
    var id: String { "\(name)-\(categories.compactMap { $0?.uuidString }.sorted().joined())" }

    static let named = 4

    /// The largest categories by name, and the rest added up. A single leftover keeps its own name.
    static func top(_ totals: [CategoryTotal], names: [UUID: String]) -> [CategoryShare] {
        let sorted = totals.sorted { $0.amount > $1.amount }
        let keep = sorted.count <= named + 1 ? sorted.count : named
        var shares = sorted.prefix(keep).map {
            CategoryShare(
                name: $0.categoryId.flatMap { names[$0] } ?? "Uncategorized", amount: $0.amount,
                categories: [$0.categoryId]
            )
        }
        let rest = sorted.dropFirst(keep)
        if !rest.isEmpty {
            shares.append(
                CategoryShare(
                    name: "Everything else", amount: rest.reduce(0) { $0 + $1.amount },
                    categories: Set(rest.map(\.categoryId))
                )
            )
        }
        return shares
    }
}

/// One week's spend, split the way the month's shares are, in their order.
nonisolated struct WeekSpend: Identifiable, Equatable, Sendable {
    let start: Date
    let amounts: [Int64]
    var id: Date { start }
    var total: Int64 { amounts.reduce(0, +) }
}

nonisolated struct InsightsState: Sendable {
    let today: Date
    let period: MonthPeriod
    let isCurrentMonth: Bool
    let summary: MonthSummary
    let budgets: MonthBudgets
    let trend: MonthTrend
    let shares: [CategoryShare]
    /// Spend for each day of the period, the first day first: up to today, or to a later dated entry.
    let daily: [Int64]
    /// Days of the period that have begun.
    let elapsedDays: Int
    let weeks: [WeekSpend]
    let shared: SharedBalanceSummary
    let names: TxnNames
    let history: History

    /// The share of income not spent, or nil with no income to compare against.
    var keptPercent: Int? {
        summary.income <= 0 ? nil : Int(clamping: Int128(summary.net) * 100 / Int128(summary.income))
    }

    /// In whole rupees, over the days of the period that have begun. Entries dated later wait for their day.
    var spentPerDay: Int64 { daily.prefix(elapsedDays).reduce(0, +) / Int64(max(elapsedDays, 1)) / 100 * 100 }

    /// What was kept of the income, in words, or nil with no income.
    var keptText: String? {
        guard let kept = keptPercent else { return nil }
        if summary.net >= 0 { return "Kept \(kept)% of income" }
        return kept == 0 ? "Spent slightly more than income" : "Spent \(-kept)% more than income"
    }

    /// The two budgets that most need a look, worst first.
    static func worst(_ lines: [BudgetLine]) -> [BudgetLine] {
        let troubled = lines.filter { $0.status != .onTrack }
        // Compared by cross-multiplying, so no money goes through floating point.
        return Array(troubled.sorted { Int128($0.spent) * Int128($1.limit) > Int128($1.spent) * Int128($0.limit) }.prefix(2))
    }
}

extension ZenithStore {
    func insights(monthsBack: Int, monthStartDay: Int, weekStart: WeekStart, today: Date, calendar: Calendar)
        throws -> InsightsState
    {
        var period = MonthPeriod.containing(today, startDay: monthStartDay, calendar: calendar)
        for _ in 0..<max(monthsBack, 0) { period = period.previous(calendar: calendar) }
        let all = try transactions()
        let names = try transactionNames()
        let shares = CategoryShare.top(SpendAnalytics.spendByCategory(all, period: period), names: names.categories)
        let elapsed = BudgetRules.elapsedDays(period, today: today, calendar: calendar)
        let byDay = Dictionary(
            SpendAnalytics.dayTotals(all, period: period, calendar: calendar).map { ($0.date, $0.expense) }
        ) { first, _ in first }
        let dates = (0..<period.days).map { offset in
            calendar.startOfDay(for: calendar.date(byAdding: .day, value: offset, to: period.startDate)!)
        }
        let spent = dates.map { byDay[$0] ?? 0 }
        let shown = max(elapsed, (spent.lastIndex { $0 > 0 } ?? -1) + 1)
        let weekly = Dictionary(
            grouping: SpendAnalytics.weeklySpendByCategory(all, period: period, weekStart: weekStart, calendar: calendar),
            by: \.weekStart
        )
        // Every week so far, so one without spending shows as nothing rather than going missing.
        let first = weekStart == .sunday ? 1 : 2
        let starts = Set(dates.prefix(shown).map { day in
            let back = (calendar.component(.weekday, from: day) - first + 7) % 7
            return max(calendar.startOfDay(for: calendar.date(byAdding: .day, value: -back, to: day)!), period.startDate)
        })
        let weeks = weekly.isEmpty ? [] : starts.sorted().map { start in
            WeekSpend(
                start: start,
                amounts: shares.map { share in
                    (weekly[start] ?? []).filter { share.categories.contains($0.categoryId) }.reduce(0) { $0 + $1.amount }
                }
            )
        }
        let money = all.filter { $0.type == .income || $0.type == .expense }
        return InsightsState(
            today: today, period: period, isCurrentMonth: monthsBack <= 0,
            summary: SpendAnalytics.summarize(all, period: period),
            budgets: BudgetRules.summarize(
                period, budgets: try budgets(startDate: period.startMillis), transactions: all, today: today,
                calendar: calendar
            ),
            trend: SpendAnalytics.trend(all, ending: period, today: today, calendar: calendar),
            shares: shares, daily: Array(spent.prefix(shown)), elapsedDays: elapsed, weeks: weeks, shared: try sharedBalances(), names: names,
            history: History(entries: money.count, firstEntry: money.map(\.transactedAt).min().map(Date.init(millis:)))
        )
    }
}

@Observable
final class InsightsModel {
    private(set) var state: InsightsState?
    private(set) var failed = false
    /// How many months before the current one is shown.
    private(set) var monthsBack = 0

    func previousMonth() { monthsBack += 1 }
    func nextMonth() { monthsBack = max(monthsBack - 1, 0) }

    func load(from store: ZenithStore, monthStartDay: Int, weekStart: WeekStart) async {
        let asked = monthsBack
        do {
            let loaded = try await store.insights(
                monthsBack: asked, monthStartDay: monthStartDay, weekStart: weekStart, today: .now, calendar: .zenith
            )
            // A slower load of a month since left behind is dropped.
            guard asked == monthsBack else { return }
            state = loaded
            failed = false
        } catch {
            guard asked == monthsBack else { return }
            failed = true
        }
    }
}
