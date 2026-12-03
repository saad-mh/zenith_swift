import Foundation
import Observation
import ZenithCore

extension TxnFilter {
    nonisolated var title: String {
        switch self {
        case .all: "All types"
        case .income: "Income"
        case .expense: "Expense"
        case .youOwe: "You owe"
        case .owesYou: "They owe"
        case .settlements: "Settlements"
        }
    }

    /// A split matches when the expense or any of its shares does.
    nonisolated func matches(_ item: TxnItem) -> Bool { matches(item.txn) || item.shares.contains(where: matches) }
}

/// What the user has asked to see.
nonisolated struct TxnQuery: Hashable, Sendable {
    var monthsBack = 0
    var filter = TxnFilter.all
    var categoryID: UUID?
    var accountID: UUID?
    var search = ""
    var allMonths = false

    var searchText: String { search.trimmingCharacters(in: .whitespacesAndNewlines) }
    var filtered: Bool { filter != .all || categoryID != nil || accountID != nil || !searchText.isEmpty }

    /// Drops the filters and search text. The month stays.
    var cleared: TxnQuery { TxnQuery(monthsBack: monthsBack) }
}

nonisolated struct TxnDay: Identifiable, Sendable {
    let date: Date
    /// The day's income minus spending, or nil when it has neither.
    let total: Int64?
    let items: [TxnItem]
    var id: Date { date }

    /// Narrows `items` (newest first) and groups them by day. `matches` are the rows the search found, nil when
    /// there is no search text.
    static func grouping(
        _ items: [TxnItem], period: MonthPeriod, query: TxnQuery, matches: Set<UUID>?, calendar: Calendar
    ) -> [TxnDay] {
        let everyMonth = matches != nil && query.allMonths
        let shown = items.filter { item in
            (everyMonth || period.contains(item.txn.transactedAt))
                && query.filter.matches(item)
                && (query.categoryID == nil || item.txn.categoryId == query.categoryID)
                && (query.accountID == nil || item.txn.accountId == query.accountID)
                && (matches.map { found in found.contains(item.id) || item.shares.contains { found.contains($0.id) } } ?? true)
        }
        return Dictionary(grouping: shown) { calendar.startOfDay(for: Date(millis: $0.txn.transactedAt)) }
            .map { date, onDay in
                // Dues, settlements and transfers move balances but are not income or spending.
                let money = onDay.filter { $0.txn.type == .income || $0.txn.type == .expense }
                return TxnDay(
                    date: date, total: money.isEmpty ? nil : money.reduce(0) { $0 + $1.signedAmount }, items: onDay
                )
            }
            .sorted { $0.date > $1.date }
    }
}

/// Spending and income across the rows on show. Dues, settlements and transfers count as neither.
nonisolated struct TxnTotals: Equatable, Sendable {
    let spent: Int64
    let income: Int64

    init(_ days: [TxnDay]) {
        let rows = days.flatMap(\.items).map(\.txn)
        spent = rows.filter { $0.type == .expense }.reduce(0) { $0 + $1.amount }
        income = rows.filter { $0.type == .income }.reduce(0) { $0 + $1.amount }
    }
}

extension TxnItem {
    nonisolated var isTransfer: Bool { txn.type == .transferIn || txn.type == .transferOut }
    /// Transfers are two linked rows and splits carry shares, so neither is edited or repeated from here.
    nonisolated var canEdit: Bool { !isTransfer && shares.isEmpty }

    nonisolated var deletionWarning: String {
        if !shares.isEmpty { return "The expense and what others owe for it are removed for good." }
        return isTransfer ? "Both sides of the transfer are removed for good." : "It is removed for good."
    }
}

nonisolated struct TxnListState: Sendable {
    let today: Date
    let period: MonthPeriod
    let query: TxnQuery
    let days: [TxnDay]
    let names: TxnNames
    /// The ones that can be filtered on.
    let categories: [ZenithCore.Category]
    let accounts: [Account]
    /// False only when nothing has ever been recorded.
    let hasAnyEntry: Bool

    var count: Int { days.reduce(0) { $0 + $1.items.count } }
    var totals: TxnTotals { TxnTotals(days) }
    func item(_ id: UUID) -> TxnItem? { days.lazy.flatMap(\.items).first { $0.id == id } }
}

extension ZenithStore {
    func txnList(_ query: TxnQuery, monthStartDay: Int, today: Date, calendar: Calendar, grouping: NumberFormat)
        throws -> TxnListState
    {
        var period = MonthPeriod.containing(today, startDay: monthStartDay, calendar: calendar)
        for _ in 0..<max(query.monthsBack, 0) { period = period.previous(calendar: calendar) }
        let all = try transactions()
        let names = try transactionNames()
        let matches = query.searchText.isEmpty ? nil : Set(try search(query.searchText).map(\.id))
        let items = TxnItems.of(all, names: names, grouping: grouping)
        return TxnListState(
            today: today, period: period, query: query,
            days: TxnDay.grouping(items, period: period, query: query, matches: matches, calendar: calendar),
            names: names, categories: try categories().filter { !$0.isDeleted }, accounts: try accounts(),
            hasAnyEntry: !all.isEmpty
        )
    }
}

@Observable
final class TxnListModel {
    var query = TxnQuery() {
        // "All months" belongs to one search.
        didSet { if query.searchText.isEmpty, query.allMonths { query.allMonths = false } }
    }
    private(set) var state: TxnListState?
    private(set) var failed = false

    func load(from store: ZenithStore, monthStartDay: Int, grouping: NumberFormat) async {
        let asked = query
        do {
            let loaded = try await store.txnList(
                asked, monthStartDay: monthStartDay, today: .now, calendar: .zenith, grouping: grouping
            )
            guard asked == query else { return }
            state = loaded
            failed = false
        } catch {
            guard asked == query else { return }
            failed = true
        }
    }

    /// Permanent. A split goes with all of its shares, a transfer with its other side.
    func delete(_ id: UUID, from store: ZenithStore) async -> Bool {
        do {
            try await store.delete(id)
            return true
        } catch {
            return false
        }
    }
}
