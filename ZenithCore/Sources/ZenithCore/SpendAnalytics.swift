import Foundation

// Only income and expense count as income and spending: dues, settlements and transfers move
// balances but are not spending.

public struct MonthSummary: Hashable, Sendable {
    public let income: Int64
    public let expense: Int64
    public var net: Int64 { income - expense }
}

public struct DayTotal: Hashable, Sendable {
    /// The first instant of the day.
    public let date: Date
    public let income: Int64
    public let expense: Int64

    public init(date: Date, income: Int64, expense: Int64) {
        self.date = date
        self.income = income
        self.expense = expense
    }
}

public struct CategoryTotal: Hashable, Sendable {
    public let categoryId: UUID?
    public let amount: Int64

    public init(categoryId: UUID?, amount: Int64) {
        self.categoryId = categoryId
        self.amount = amount
    }
}

/// Running spend by day of the period: one entry per day, the first day first.
public struct CumulativeSpend: Sendable {
    public let thisMonth: [Int64]
    public let previousMonth: [Int64]
}

public struct MonthTotal: Sendable {
    public let period: MonthPeriod
    public let expense: Int64
}

/// Six months ending with the current one, oldest first.
public struct MonthTrend: Sendable {
    public let months: [MonthTotal]
    /// The mean of the five months before the current one.
    public let fiveMonthAverage: Int64
    /// The current month's spend scaled to the full month at today's pace.
    public let projection: Int64?
}

public struct WeekCategorySpend: Hashable, Sendable {
    public let weekStart: Date
    public let categoryId: UUID?
    public let amount: Int64

    public init(weekStart: Date, categoryId: UUID?, amount: Int64) {
        self.weekStart = weekStart
        self.categoryId = categoryId
        self.amount = amount
    }
}

public enum SpendAnalytics {
    public static func summarize(_ transactions: [Transaction], period: MonthPeriod) -> MonthSummary {
        let inPeriod = transactions.live(in: period)
        return MonthSummary(income: inPeriod.total(of: .income), expense: inPeriod.total(of: .expense))
    }

    /// Newest day first.
    public static func dayTotals(_ transactions: [Transaction], period: MonthPeriod, calendar: Calendar) -> [DayTotal] {
        let counted = transactions.live(in: period).filter { $0.type == .income || $0.type == .expense }
        return Dictionary(grouping: counted) { calendar.startOfDay(for: Date(millis: $0.transactedAt)) }
            .map { DayTotal(date: $0.key, income: $0.value.total(of: .income), expense: $0.value.total(of: .expense)) }
            .sorted { $0.date > $1.date }
    }

    /// Expense by category for the period, largest first; ties keep the order they first appear in.
    public static func spendByCategory(_ transactions: [Transaction], period: MonthPeriod) -> [CategoryTotal] {
        var order: [UUID?] = []
        var totals: [UUID?: Int64] = [:]
        for txn in transactions.live(in: period) where txn.type == .expense {
            if totals[txn.categoryId] == nil { order.append(txn.categoryId) }
            totals[txn.categoryId, default: 0] += txn.amount
        }
        return order.enumerated()
            .map { (index: $0.offset, total: CategoryTotal(categoryId: $0.element, amount: totals[$0.element]!)) }
            .sorted { ($1.total.amount, $0.index) < ($0.total.amount, $1.index) }
            .map(\.total)
    }

    public static func cumulativeSpend(
        _ transactions: [Transaction], period: MonthPeriod, previous: MonthPeriod, calendar: Calendar
    ) -> CumulativeSpend {
        CumulativeSpend(
            thisMonth: runningTotals(transactions, period, calendar),
            previousMonth: runningTotals(transactions, previous, calendar)
        )
    }

    /// The projection uses the days elapsed by `today`. It is nil before the period starts, and equal to
    /// the actual spend once the period is over.
    public static func trend(
        _ transactions: [Transaction], ending: MonthPeriod, today: Date, calendar: Calendar
    ) -> MonthTrend {
        let ending = ending.rebased(to: calendar)
        var periods = [ending]
        while periods.count < 6 { periods.insert(periods[0].previous(calendar: calendar), at: 0) }
        let months = periods.map {
            MonthTotal(period: $0, expense: transactions.live(in: $0).total(of: .expense))
        }
        let earlier = months.dropLast().reduce(0) { $0 + $1.expense }
        let spent = months.last!.expense
        let elapsed = BudgetRules.elapsedDays(ending, today: today, calendar: calendar)
        return MonthTrend(
            months: months,
            fiveMonthAverage: dividedRounding(earlier, by: Int64(months.count - 1)),
            projection: elapsed == 0 ? nil : dividedRounding(spent * Int64(ending.days), by: Int64(elapsed))
        )
    }

    /// Expense per category per week. Weeks start on `weekStart` and are clipped to the period.
    public static func weeklySpendByCategory(
        _ transactions: [Transaction], period: MonthPeriod, weekStart: WeekStart, calendar: Calendar
    ) -> [WeekCategorySpend] {
        struct Key: Hashable {
            let week: Date
            let category: UUID?
        }
        let period = period.rebased(to: calendar)
        // `Calendar` numbers weekdays from 1 for Sunday.
        let first = weekStart == .sunday ? 1 : 2
        let spending = transactions.live(in: period).filter { $0.type == .expense }
        return Dictionary(grouping: spending) { txn in
            let day = calendar.startOfDay(for: Date(millis: txn.transactedAt))
            let back = (calendar.component(.weekday, from: day) - first + 7) % 7
            let begin = calendar.startOfDay(for: calendar.date(byAdding: .day, value: -back, to: day)!)
            return Key(week: max(begin, period.startDate), category: txn.categoryId)
        }
        .map { WeekCategorySpend(weekStart: $0.key.week, categoryId: $0.key.category, amount: $0.value.total) }
        .sorted { ($0.weekStart, $0.categoryId?.uuidString ?? "") < ($1.weekStart, $1.categoryId?.uuidString ?? "") }
    }

    private static func runningTotals(_ transactions: [Transaction], _ period: MonthPeriod, _ calendar: Calendar) -> [Int64] {
        let period = period.rebased(to: calendar)
        var daily = [Int64](repeating: 0, count: period.days)
        for txn in transactions.live(in: period) where txn.type == .expense {
            daily[period.dayIndex(of: Date(millis: txn.transactedAt), calendar: calendar)] += txn.amount
        }
        var running: Int64 = 0
        return daily.map {
            running += $0
            return running
        }
    }

    /// Half-up division of an amount that is not negative.
    private static func dividedRounding(_ amount: Int64, by divisor: Int64) -> Int64 {
        (amount + divisor / 2) / divisor
    }
}

private extension [Transaction] {
    func total(of type: TxnType) -> Int64 { filter { $0.type == type }.total }
}
