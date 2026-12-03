import Foundation
import Observation
import ZenithCore

extension BudgetStatus {
    nonisolated var tone: StatusTone {
        switch self {
        case .onTrack: .positive
        case .nearing: .caution
        case .over: .negative
        }
    }
}

extension BudgetLine {
    /// The status in words, which carry it without the colour.
    nonisolated func words(grouping: NumberFormat) -> String {
        let amount = MoneyFormatter.format(abs(left), grouping: grouping).text
        return switch status {
        case .onTrack: "On track · \(amount) left"
        case .nearing: "Nearing · \(amount) left"
        case .over: "\(amount) over"
        }
    }
}

extension BudgetSummary {
    /// How the whole month is doing: over its limit, ahead of an even pace, or fine.
    nonisolated var health: BudgetStatus {
        if spent > limit { return .over }
        return underPace < 0 ? .nearing : .onTrack
    }
}

nonisolated struct BudgetsState: Sendable {
    static let historyMonths = 6
    static let suggestionsShown = 3

    let today: Date
    let isCurrentMonth: Bool
    let month: MonthBudgets
    /// Newest first, starting at the current month.
    let history: [MonthBudgets]
    /// Every category, so names resolve.
    let categories: [ZenithCore.Category]
    /// Suggested limits, largest first; only while the month shown can be changed and has no budgets.
    let suggestions: [(categoryId: UUID, limit: Int64)]

    var summary: BudgetSummary? { BudgetSummary(month) }

    /// Over and nearly over first.
    var lines: [BudgetLine] {
        month.categories.filter { $0.status != .onTrack } + month.categories.filter { $0.status == .onTrack }
    }

    /// Expense categories that have no budget this month.
    var unbudgeted: [ZenithCore.Category] {
        let taken = Set(month.categories.compactMap(\.categoryId))
        return categories.filter { $0.txnType == .expense && !$0.isDeleted && !taken.contains($0.id) }
    }

    var canCopyLastMonth: Bool {
        isCurrentMonth && history.count > 1 && BudgetSummary(history[1]) != nil
    }

    var daysLeft: Int {
        max(month.period.days - month.elapsedDays + 1, 0)
    }

    func category(_ id: UUID?) -> ZenithCore.Category? { categories.first { $0.id == id } }
    func name(_ id: UUID?) -> String { id == nil ? "Overall" : category(id)?.name ?? "Uncategorized" }
}

extension ZenithStore {
    func budgetsState(monthsBack: Int, monthStartDay: Int, today: Date, calendar: Calendar) throws -> BudgetsState {
        var periods = [MonthPeriod.containing(today, startDay: monthStartDay, calendar: calendar)]
        while periods.count < BudgetsState.historyMonths {
            periods.append(periods[periods.count - 1].previous(calendar: calendar))
        }
        let history = try periods.map { try monthBudgets($0, today: today, calendar: calendar) }
        let back = min(max(monthsBack, 0), history.count - 1)
        let month = history[back]
        let categories = try categories()
        var suggestions: [(categoryId: UUID, limit: Int64)] = []
        if month.editable, BudgetSummary(month) == nil {
            let usable = Set(categories.filter { !$0.isDeleted }.map(\.id))
            suggestions = try suggestedBudgets(for: month.period, calendar: calendar)
                .filter { usable.contains($0.key) }
                .sorted { ($1.value, $0.key.uuidString) < ($0.value, $1.key.uuidString) }
                .map { (categoryId: $0.key, limit: $0.value) }
        }
        return BudgetsState(
            today: today, isCurrentMonth: back == 0, month: month, history: history, categories: categories,
            suggestions: suggestions
        )
    }
}

@Observable
final class BudgetsModel {
    private(set) var state: BudgetsState?
    private(set) var failed = false
    private(set) var monthsBack = 0
    /// Counts successful saves, for the haptic.
    private(set) var saves = 0

    func showMonth(_ back: Int) {
        monthsBack = min(max(back, 0), BudgetsState.historyMonths - 1)
    }

    func load(from store: ZenithStore, monthStartDay: Int) async {
        let asked = monthsBack
        do {
            let loaded = try await store.budgetsState(
                monthsBack: asked, monthStartDay: monthStartDay, today: .now, calendar: .zenith
            )
            guard asked == monthsBack else { return }
            state = loaded
            failed = false
        } catch {
            guard asked == monthsBack else { return }
            failed = true
        }
    }

    // The month is passed in, not read from `state`: a sheet left open over midnight must not move to the new one.

    func save(_ limits: [(categoryId: UUID?, limit: Int64)], in period: MonthPeriod, to store: ZenithStore) async -> Bool {
        await write { try await store.saveBudgets(period, limits: limits, today: .now, calendar: .zenith) }
    }

    func remove(_ categoryId: UUID?, in period: MonthPeriod, from store: ZenithStore) async -> Bool {
        await write { try await store.removeBudget(categoryId, in: period, today: .now, calendar: .zenith) }
    }

    func copyLastMonth(into period: MonthPeriod, in store: ZenithStore) async -> Bool {
        await write { _ = try await store.copyBudgetsFromPreviousMonth(period, today: .now, calendar: .zenith) }
    }

    private func write(_ change: () async throws -> Void) async -> Bool {
        do {
            try await change()
            saves += 1
            return true
        } catch {
            return false
        }
    }
}
