import Foundation
import Observation
import ZenithCore

nonisolated struct CategoryRow: Identifiable, Sendable {
    let category: ZenithCore.Category
    let total: Int64

    var id: UUID { category.id }
}

/// Each active category of `type` with what the month put in it, largest first.
nonisolated func categoryRows(
    _ categories: [ZenithCore.Category], transactions: [ZenithCore.Transaction], period: MonthPeriod, type: TxnType
) -> [CategoryRow] {
    var totals: [UUID: Int64] = [:]
    for row in transactions where !row.isDeleted && row.type == type && period.contains(row.transactedAt) {
        if let id = row.categoryId { totals[id, default: 0] += row.amount }
    }
    return categories
        .filter { $0.txnType == type && !$0.isDeleted }
        .map { CategoryRow(category: $0, total: totals[$0.id] ?? 0) }
        .sorted { (-$0.total, $0.category.sortOrder) < (-$1.total, $1.category.sortOrder) }
}

/// Why `name` cannot be used, or nil if it can. `selfId` is the category being renamed.
nonisolated func nameProblem(_ name: String, existing: [ZenithCore.Category], selfId: UUID?) -> String? {
    let wanted = name.trimmingCharacters(in: .whitespacesAndNewlines)
    if wanted.isEmpty { return "Enter a name" }
    let used = existing.contains { $0.id != selfId && $0.name.caseInsensitiveCompare(wanted) == .orderedSame }
    return used ? "That name is already used" : nil
}

/// The colours a category can have, as stored.
nonisolated let categoryColors: [(hex: String, name: String)] = [
    ("#777FCF", "Periwinkle"), ("#FF7043", "Orange"), ("#42A5F5", "Blue"), ("#7E57C2", "Purple"),
    ("#66BB6A", "Green"), ("#FF9800", "Amber"), ("#EC407A", "Pink"), ("#9E9E9E", "Grey"),
]

nonisolated struct CategoryDraft: Equatable, Sendable {
    var name = ""
    var icon = "TAG"
    var colorHex = categoryColors[0].hex

    init() {}

    /// Starts as whatever is stored, so saving without picking never loses an unknown key or colour.
    init(_ category: ZenithCore.Category) {
        name = category.name
        icon = category.emoji
        colorHex = category.colorHex
    }
}

nonisolated enum CategoryError: Error, Equatable {
    case gone
    case name(String)
}

extension ZenithStore {
    /// Adds a category of `type`, or with `id` changes one.
    func saveCategory(_ draft: CategoryDraft, type: TxnType, replacing id: UUID?) throws {
        let all = try categories()
        let old = id.flatMap { id in all.first { $0.id == id && !$0.isDeleted } }
        if id != nil && old == nil { throw CategoryError.gone }
        let peers = all.filter { $0.txnType == old?.txnType ?? type && !$0.isDeleted }
        if let problem = nameProblem(draft.name, existing: peers, selfId: id) { throw CategoryError.name(problem) }
        var category = old ?? ZenithCore.Category(
            name: "", txnType: type, sortOrder: (peers.map(\.sortOrder).max() ?? 0) + 1
        )
        category.name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        category.emoji = draft.icon
        category.colorHex = draft.colorHex
        try save(category)
    }
}

nonisolated struct CategoriesState: Sendable {
    let period: MonthPeriod
    let categories: [ZenithCore.Category]
    let transactions: [ZenithCore.Transaction]

    func rows(_ type: TxnType) -> [CategoryRow] {
        categoryRows(categories, transactions: transactions, period: period, type: type)
    }
}

extension ZenithStore {
    func categoriesState(monthsBack: Int, monthStartDay: Int, today: Date, calendar: Calendar) throws -> CategoriesState {
        var period = MonthPeriod.containing(today, startDay: monthStartDay, calendar: calendar)
        for _ in 0..<monthsBack { period = period.previous(calendar: calendar) }
        return CategoriesState(
            period: period, categories: try categories(),
            transactions: try transactions(from: period.startMillis, to: period.endMillis)
        )
    }
}

@Observable
final class CategoriesModel {
    private(set) var state: CategoriesState?
    private(set) var failed = false
    private(set) var monthsBack = 0
    var type = TxnType.expense

    func showMonth(_ back: Int) {
        monthsBack = max(back, 0)
    }

    func load(from store: ZenithStore, monthStartDay: Int) async {
        let asked = monthsBack
        do {
            let loaded = try await store.categoriesState(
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
}
