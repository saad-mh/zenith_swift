import Foundation

public enum BudgetStatus: CaseIterable, Sendable {
    case onTrack, nearing, over
}

/// One budget against its spend for the month. `categoryId` is nil for the overall budget.
public struct BudgetLine: Hashable, Sendable {
    public var categoryId: UUID?
    public var limit: Int64
    public var spent: Int64
    public var status: BudgetStatus { BudgetRules.status(spent: spent, limit: limit) }

    public var left: Int64 { limit - spent }

    public init(categoryId: UUID?, limit: Int64, spent: Int64) {
        self.categoryId = categoryId
        self.limit = limit
        self.spent = spent
    }
}

/// A month of budgets.
public struct MonthBudgets: Sendable {
    public var period: MonthPeriod
    public var overall: BudgetLine?
    public var categories: [BudgetLine]
    /// Days of the period that have begun, from 0 before the month to all of them after it.
    public var elapsedDays: Int
    /// What is left spread over the days still to come, or nil once the month is over or with no overall budget.
    public var perDayAllowance: Int64?
    public var editable: Bool

    /// The even-pace marker: the share of the month that has passed.
    public var pace: Double { Double(elapsedDays) / Double(period.days) }
    public var leftToSpend: Int64? { overall?.left }

    public init(
        period: MonthPeriod, overall: BudgetLine?, categories: [BudgetLine], elapsedDays: Int,
        perDayAllowance: Int64? = nil, editable: Bool = true
    ) {
        self.period = period
        self.overall = overall
        self.categories = categories
        self.elapsedDays = elapsedDays
        self.perDayAllowance = perDayAllowance
        self.editable = editable
    }
}

/// The month as one figure: the overall budget if there is one, else the category budgets added up.
public struct BudgetSummary: Sendable {
    public let limit: Int64
    public let spent: Int64
    /// Positive while spending is behind an even pace.
    public let underPace: Int64

    public var left: Int64 { limit - spent }

    public var status: String {
        if spent > limit { return "Over budget" }
        return underPace < 0 ? "Ahead of pace" : "On pace"
    }

    public init?(_ month: MonthBudgets) {
        if month.overall == nil && month.categories.isEmpty { return nil }
        limit = month.overall?.limit ?? month.categories.reduce(0) { $0 + $1.limit }
        spent = month.overall?.spent ?? month.categories.reduce(0) { $0 + $1.spent }
        underPace = Int64(Int128(limit) * Int128(month.elapsedDays) / Int128(month.period.days)) - spent
    }
}

/// Budget rules as pure functions. Amounts are paise.
public enum BudgetRules {
    /// Under 85% of the limit is on track; 85% to 100% is nearing; above 100% is over.
    public static func status(spent: Int64, limit: Int64) -> BudgetStatus {
        if spent > limit { return .over }
        return Int128(spent) * 100 >= Int128(limit) * 85 ? .nearing : .onTrack
    }

    /// Days of the period that have begun by `today`, counting today.
    public static func elapsedDays(_ period: MonthPeriod, today: Date, calendar: Calendar) -> Int {
        min(max(period.dayIndex(of: today, calendar: calendar) + 1, 0), period.days)
    }

    /// Past months are read-only. The current and future months can be changed.
    public static func isEditable(_ period: MonthPeriod, today: Date, calendar: Calendar) -> Bool {
        period.dayIndex(of: today, calendar: calendar) < period.days
    }

    /// What is left, spread over the days still to come, counting today. Nil once the month is over.
    public static func perDayAllowance(left: Int64, period: MonthPeriod, today: Date, calendar: Calendar) -> Int64? {
        let remaining = period.days - min(max(period.dayIndex(of: today, calendar: calendar), 0), period.days)
        if remaining == 0 { return nil }
        return left <= 0 ? 0 : left / Int64(remaining)
    }

    /// A suggested limit from an average spend. Rounds to the nearest ₹100 from ₹1,000 up, and to the
    /// nearest ₹10 below that. Zero stays zero.
    public static func roundSuggestion(_ amount: Int64) -> Int64 {
        if amount <= 0 { return 0 }
        let step: Int64 = amount >= 100_000 ? 10_000 : 1_000
        return (amount + step / 2) / step * step
    }

    /// One month's budgets from its rows and its transactions. Only real spending counts.
    public static func summarize(
        _ period: MonthPeriod, budgets: [Budget], transactions: [Transaction], today: Date, calendar: Calendar
    ) -> MonthBudgets {
        let spending = transactions.live(in: period).filter { $0.type == .expense }
        let total = spending.total
        let byCategory = Dictionary(grouping: spending, by: \.categoryId).mapValues(\.total)
        let lines = budgets.map { budget in
            BudgetLine(
                categoryId: budget.categoryId, limit: budget.limitAmount,
                spent: budget.categoryId == nil ? total : byCategory[budget.categoryId] ?? 0
            )
        }
        let overall = lines.first { $0.categoryId == nil }
        return MonthBudgets(
            period: period,
            overall: overall,
            categories: lines.filter { $0.categoryId != nil },
            elapsedDays: elapsedDays(period, today: today, calendar: calendar),
            perDayAllowance: overall.flatMap {
                perDayAllowance(left: $0.left, period: period, today: today, calendar: calendar)
            },
            editable: isEditable(period, today: today, calendar: calendar)
        )
    }
}

extension MonthPeriod {
    /// Whole calendar days from the first day of the period to `date`; negative before it.
    func dayIndex(of date: Date, calendar: Calendar) -> Int {
        // Compared at noon, so a day that daylight saving shortens still counts as one.
        func noon(_ date: Date) -> Date {
            calendar.date(bySettingHour: 12, minute: 0, second: 0, of: date)!
        }
        return calendar.dateComponents([.day], from: noon(rebased(to: calendar).startDate), to: noon(date)).day!
    }
}

extension [Transaction] {
    /// Rows that count towards a period.
    func live(in period: MonthPeriod) -> [Transaction] {
        filter { !$0.isDeleted && period.contains($0.transactedAt) }
    }

    var total: Int64 { reduce(0) { $0 + $1.amount } }
}
