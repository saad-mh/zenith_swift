import Foundation
import ZenithCore

/// The kinds of entry. Two of them have a direction: the first type is the default.
nonisolated enum AddKind: String, CaseIterable, Identifiable {
    case expense = "Expense"
    case income = "Income"
    case owed = "Owed"
    case paid = "Paid"
    case transfer = "Transfer"

    var id: Self { self }

    var types: [TxnType] {
        switch self {
        case .expense: [.expense]
        case .income: [.income]
        case .owed: [.dueTo, .dueFrom]
        case .paid: [.settlementTo, .settlementFrom]
        case .transfer: [.transferOut]
        }
    }

    /// What the direction toggle calls each of `types`.
    var directions: [String] {
        switch self {
        case .owed: ["They owe me", "I owe them"]
        case .paid: ["I paid", "They paid"]
        default: []
        }
    }

    init(_ type: TxnType) {
        self = Self.allCases.first { $0.types.contains(type) } ?? .transfer
    }
}

/// Everything typed so far. `text` is the merchant or note; the table has one column for both.
nonisolated struct AddForm: Equatable, Sendable {
    var date: Date
    /// False while the date is just the day the entry was started.
    var datePicked = false
    var type = TxnType.expense
    var amount = ""
    var categoryId: UUID?
    /// Where the money moves; the source of a transfer.
    var accountId: UUID?
    var toAccountId: UUID?
    var payeeId: UUID?
    var text = ""
    /// True once the user picks a category, so a suggestion never overrides the choice.
    var categoryPicked = false

    var kind: AddKind { AddKind(type) }

    /// The typed sum in paise, or nil while it can't be saved.
    var paise: Int64? { AmountExpression.evaluate(amount) }

    /// Dues and settlements are between you and one person.
    var needsPayee: Bool { kind == .owed || kind == .paid }

    /// A due moves no money, so it has no account.
    var needsAccount: Bool { kind != .owed }

    /// Which categories apply, or nil where the entry is not filed under a chosen one.
    var categoryType: TxnType? {
        switch type {
        case .income: .income
        case .expense, .dueTo, .dueFrom: .expense
        default: nil
        }
    }

    /// What still stops a save, or nil when it can go ahead.
    var problem: String? {
        if paise == nil { return AmountExpression.problem(amount) }
        if needsPayee && payeeId == nil { return "Choose a person" }
        if kind == .transfer {
            if accountId == nil || toAccountId == nil { return "Choose both accounts" }
            if accountId == toAccountId { return "Choose two different accounts" }
        }
        return nil
    }

    var saveLabel: String {
        switch kind {
        case .expense: "Save expense"
        case .income: "Save income"
        case .owed: "Save due"
        case .paid: "Save payment"
        case .transfer: "Save transfer"
        }
    }

    /// Whether there is anything worth keeping for later: picking a type alone is not.
    var isBlank: Bool { amount.isEmpty && text.isEmpty && payeeId == nil }

    /// Switching kind forgets the category, which may not fit the new one.
    mutating func choose(_ next: AddKind) {
        guard next != kind else { return }
        type = next.types[0]
        categoryId = nil
        categoryPicked = false
    }

    /// Drops ids that no longer exist, so a draft or a saved default that outlived a restore, delete-all or
    /// archive can't break a save.
    func withKnownIds(accounts: Set<UUID>, payees: Set<UUID>) -> AddForm {
        var form = self
        form.accountId = accountId.flatMap { accounts.contains($0) ? $0 : nil }
        form.toAccountId = toAccountId.flatMap { accounts.contains($0) ? $0 : nil }
        form.payeeId = payeeId.flatMap { payees.contains($0) ? $0 : nil }
        return form
    }
}

/// The category last used for this merchant or note, if there is one.
nonisolated func suggestCategory(_ text: String, history: [ZenithCore.Transaction], allowed: Set<UUID>) -> UUID? {
    let wanted = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard wanted.count >= 3 else { return nil }
    return history
        .filter {
            $0.categoryId.map(allowed.contains) == true
                && $0.note?.range(of: wanted, options: [.caseInsensitive, .anchored]) != nil
        }
        .max { $0.transactedAt < $1.transactedAt }?.categoryId
}

/// The "closing keeps a draft" reminder: the first few times the sheet opens, then only now and then.
nonisolated func showDraftHint(timesOpened: Int) -> Bool {
    timesOpened < 5 || timesOpened % 20 == 0
}
