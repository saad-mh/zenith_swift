import Foundation

/// Names for the ids a transaction carries.
public struct TxnNames: Sendable {
    public var categories: [UUID: String]
    public var payees: [UUID: String]
    public var accounts: [UUID: String]
    /// Category id to its stored icon key.
    public var categoryIcons: [UUID: String]

    public init(
        categories: [UUID: String] = [:], payees: [UUID: String] = [:], accounts: [UUID: String] = [:],
        categoryIcons: [UUID: String] = [:]
    ) {
        self.categories = categories
        self.payees = payees
        self.accounts = accounts
        self.categoryIcons = categoryIcons
    }
}

/// The word that says what kind of row this is, so colour is never the only signal.
public enum TxnTag: String, Sendable {
    case shared = "Shared"
    case owesYou = "Owes you"
    case youOwe = "You owe"
    case settled = "Settled"
}

/// One row as the lists show it. A shared expense is one item: `txn` is the whole amount paid and
/// `shares` are the dues saved with it.
public struct TxnItem: Identifiable, Hashable, Sendable {
    public let txn: Transaction
    public let shares: [Transaction]
    public let title: String
    public let tag: TxnTag?
    public let detail: String
    /// Negative for money out or owed by you.
    public let signedAmount: Int64
    public let people: [String]
    public let category: String
    public let categoryIcon: String?

    public var id: UUID { txn.id }
    public var yourShare: Int64 { txn.amount - shares.reduce(0) { $0 + $1.amount } }
}

public enum TxnItems {
    private struct Moment: Hashable {
        let createdAt, transactedAt: Int64
    }

    /// Folds a split (one expense and its dues, written together and so sharing both timestamps) into
    /// one item. Input order is kept.
    public static func of(_ transactions: [Transaction], names: TxnNames, grouping: NumberFormat = .indian) -> [TxnItem] {
        let groups = Dictionary(grouping: transactions.filter { $0.type == .expense || $0.type == .dueTo }) {
            Moment(createdAt: $0.createdAt, transactedAt: $0.transactedAt)
        }
        var sharesByExpense: [UUID: [Transaction]] = [:]
        for group in groups.values {
            let expenses = group.filter { $0.type == .expense }
            let dues = group.filter { $0.type == .dueTo && $0.payeeId != nil }
            if expenses.count == 1, !dues.isEmpty { sharesByExpense[expenses[0].id] = dues }
        }
        let folded = Set(sharesByExpense.values.joined().map(\.id))
        return transactions
            .filter { !folded.contains($0.id) }
            .map { item($0, shares: sharesByExpense[$0.id] ?? [], names: names, grouping: grouping) }
    }

    private static func item(
        _ txn: Transaction, shares: [Transaction], names: TxnNames, grouping: NumberFormat
    ) -> TxnItem {
        let payee = txn.payeeId.flatMap { names.payees[$0] }
        let category = txn.categoryId.flatMap { names.categories[$0] } ?? "Uncategorized"
        let account = txn.accountId.flatMap { names.accounts[$0] }
        let note = txn.note.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 }
        func name(of id: UUID?) -> String { id.flatMap { names.payees[$0] } ?? "Someone" }
        func money(_ paise: Int64) -> String { MoneyFormatter.format(paise, grouping: grouping).text }
        var people: [String] = []
        for person in shares.compactMap({ $0.payeeId.flatMap { names.payees[$0] } }) + [payee].compactMap({ $0 })
        where !people.contains(person) {
            people.append(person)
        }
        let who = payee ?? "Someone"

        var title = note ?? payee ?? category
        var tag: TxnTag?
        var detail: [String?] = [category, account]
        var sign: Int64 = -1
        switch txn.type {
        case .expense:
            if !shares.isEmpty {
                title = note ?? category
                tag = .shared
                let total = shares.reduce(0) { $0 + $1.amount }
                // Who owes what, in words. Past two people the row only counts them.
                let owed = shares.count <= 2
                    ? shares.map { "\(name(of: $0.payeeId)) owes \(money($0.amount))" }
                    : ["\(shares.count) people owe \(money(total))"]
                detail = [account, "your share \(money(txn.amount - total))"] + owed
            }
        case .income:
            detail = ["Income", account]
            sign = 1
        case .dueTo:
            title = note ?? who
            tag = .owesYou
            detail = [who]
            sign = 1
        case .dueFrom:
            title = note ?? who
            tag = .youOwe
            detail = [who]
        case .settlementFrom:
            title = "\(who) paid you"
            tag = .settled
            detail = [account, note]
            sign = 1
        case .settlementTo:
            title = "You paid \(who)"
            tag = .settled
            detail = [account, note]
        case .transferIn, .transferOut:
            title = note ?? "Transfer"
            detail = ["Transfer", account]
            if txn.type == .transferIn { sign = 1 }
        }
        return TxnItem(
            txn: txn, shares: shares, title: title, tag: tag,
            detail: detail.compactMap { $0 }.joined(separator: " · "),
            signedAmount: sign * txn.amount, people: people, category: category,
            categoryIcon: txn.categoryId.flatMap { names.categoryIcons[$0] }
        )
    }
}

/// "Today", "Yesterday", "19 Oct", with the year only once it differs. Only `calendar`'s time zone is used.
public func dayLabel(_ date: Date, today: Date, calendar: Calendar) -> String {
    let calendar = gregorian(calendar.timeZone)
    if calendar.isDate(date, inSameDayAs: today) { return "Today" }
    if let yesterday = calendar.date(byAdding: .day, value: -1, to: today),
       calendar.isDate(date, inSameDayAs: yesterday) {
        return "Yesterday"
    }
    let sameYear = calendar.component(.year, from: date) == calendar.component(.year, from: today)
    return formatDate(date, sameYear ? "d MMM" : "d MMM yyyy", calendar: calendar)
}

/// English month names whatever the device language, like the rest of the app's text.
public func formatDate(_ date: Date, _ format: String, calendar: Calendar) -> String {
    dateFormatter(format, calendar: calendar).string(from: date)
}

func dateFormatter(_ format: String, calendar: Calendar) -> DateFormatter {
    let calendar = gregorian(calendar.timeZone)
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.calendar = calendar
    formatter.timeZone = calendar.timeZone
    formatter.dateFormat = format
    return formatter
}

/// Dates are written in the Gregorian calendar even where the device uses another, such as the Buddhist one.
private func gregorian(_ timeZone: TimeZone) -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    return calendar
}
