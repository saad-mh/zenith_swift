import Foundation
import Observation
import ZenithCore

nonisolated enum PayeeFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case owesYou = "Owes you"
    case youOwe = "You owe"
    case settled = "Settled"

    var id: Self { self }

    var direction: BalanceDirection? {
        switch self {
        case .all: nil
        case .owesYou: .owesYou
        case .youOwe: .youOwe
        case .settled: .settled
        }
    }
}

/// One titled group of the list. `subtotal` is the sum of its balances.
nonisolated struct PayeeSection: Identifiable {
    let title: String
    let subtotal: Int64
    let rows: [PayeeSummary]

    var id: String { title }
}

/// The rows matching `filter` and `query`, grouped by which way the money runs.
nonisolated func payeeSections(_ rows: [PayeeSummary], filter: PayeeFilter, query: String) -> [PayeeSection] {
    let wanted = query.trimmingCharacters(in: .whitespacesAndNewlines)
    let shown = rows.filter {
        (filter.direction == nil || $0.ledger.direction == filter.direction)
            && (wanted.isEmpty || $0.payee.name.range(of: wanted, options: .caseInsensitive) != nil)
    }
    return PayeeFilter.allCases.compactMap { group in
        guard let direction = group.direction else { return nil }
        let rows = shown.filter { $0.ledger.direction == direction }
        guard !rows.isEmpty else { return nil }
        return PayeeSection(title: group.rawValue, subtotal: rows.reduce(0) { $0 + $1.ledger.net }, rows: rows)
    }
}

/// The balance once a settlement is saved. Positive means the person still owes the user.
nonisolated func balanceAfter(_ net: Int64, theyPaidYou: Bool, amount: Int64) -> Int64 {
    theyPaidYou ? net - amount : net + amount
}

nonisolated func balanceWords(_ name: String, _ net: Int64, grouping: NumberFormat = .indian) -> String {
    let amount = MoneyFormatter.format(abs(net), grouping: grouping).text
    return switch BalanceDirection(net: net) {
    case .owesYou: "\(name) owes you \(amount)"
    case .youOwe: "You owe \(name) \(amount)"
    case .settled: "All settled with \(name)"
    }
}

/// A nudge for money coming in; nil when there is none.
nonisolated func reminderText(_ name: String, _ net: Int64, grouping: NumberFormat = .indian) -> String? {
    guard net > 0 else { return nil }
    return "Hi \(name), a quick reminder that \(MoneyFormatter.format(net, grouping: grouping).text) is still outstanding. Thanks!"
}

nonisolated extension LedgerEntry {
    /// Whether this adds to what the person owes the user.
    var addsToTheirDebt: Bool { type == .dueTo || type == .settlementTo }

    func kind(with name: String) -> String {
        switch type {
        case .dueTo: "\(name) owes you"
        case .dueFrom: "You owe \(name)"
        case .settlementFrom: "\(name) paid you"
        default: "You paid \(name)"
        }
    }
}

/// What the add and edit form holds.
nonisolated struct PayeeDraft: Equatable, Sendable {
    var name = ""
    var phone = ""
    var upiID = ""

    init() {}

    init(_ payee: Payee) {
        name = payee.name
        phone = payee.phone ?? ""
        upiID = payee.upiId ?? ""
    }
}

nonisolated struct PayeeDetail: Sendable {
    let payee: Payee
    let ledger: PayeeLedger
    /// Each ledger row's note.
    let notes: [UUID: String]
    let accounts: [Account]
}

nonisolated enum PeopleError: Error, Equatable {
    case personGone
    case notSettled
}

extension ZenithStore {
    /// Nil once the person has been removed.
    func payeeDetail(_ id: UUID) throws -> PayeeDetail? {
        guard let payee = try payees().first(where: { $0.id == id }) else { return nil }
        let rows = try history(payee: id)
        return PayeeDetail(
            payee: payee, ledger: PayeeLedger(rows),
            notes: Dictionary(rows.compactMap { row in row.note.map { (row.id, $0) } }) { first, _ in first },
            accounts: try accounts()
        )
    }

    /// Adds a person, or with `id` changes one. Whatever the form does not hold is kept.
    func savePayee(_ draft: PayeeDraft, replacing id: UUID?, now: Date) throws {
        let clean = { (text: String) in text.trimmingCharacters(in: .whitespacesAndNewlines) }
        let name = clean(draft.name)
        guard !name.isEmpty else { throw UseCaseError.blankName }
        var payee: Payee
        if let id {
            guard let old = try payees().first(where: { $0.id == id }) else { throw PeopleError.personGone }
            payee = old
        } else {
            payee = Payee(name: name, createdAt: now.millis)
        }
        payee.name = name
        payee.phone = clean(draft.phone).isEmpty ? nil : clean(draft.phone)
        payee.upiId = clean(draft.upiID).isEmpty ? nil : clean(draft.upiID)
        try save(payee)
    }

    /// Only a settled person can be removed, so no balance drops out of the totals unnoticed.
    func removeSettledPayee(_ id: UUID) throws {
        guard try PayeeLedger(history(payee: id)).net == 0 else { throw PeopleError.notSettled }
        try archivePayee(id)
    }

    func settle(
        payee: UUID, theyPaidYou: Bool, amount: Int64, on date: Date, accountId: UUID?, note: String, now: Date,
        calendar: Calendar
    ) throws {
        guard try payees().contains(where: { $0.id == payee }) else { throw PeopleError.personGone }
        try recordSettlement(
            payee: payee, theyPaidYou: theyPaidYou, amount: amount,
            transactedAt: entryTime(on: date, keeping: now, calendar: calendar), now: now.millis,
            accountId: try accounts().contains { $0.id == accountId } ? accountId : nil, note: note
        )
    }
}

@Observable
final class PeopleModel {
    private(set) var rows: [PayeeSummary]?
    private(set) var failed = false

    func load(from store: ZenithStore) async {
        do {
            rows = try await store.payeeSummaries()
            failed = false
        } catch {
            failed = true
        }
    }
}

@Observable
final class PayeeModel {
    let id: UUID
    private(set) var detail: PayeeDetail?
    /// The person is no longer there.
    private(set) var gone = false
    private(set) var failed = false
    /// Counts saved settlements, for the haptic.
    private(set) var settlements = 0

    init(_ id: UUID) {
        self.id = id
    }

    func load(from store: ZenithStore) async {
        do {
            let loaded = try await store.payeeDetail(id)
            gone = loaded == nil
            detail = loaded ?? detail
            failed = false
        } catch {
            failed = true
        }
    }

    func remove(from store: ZenithStore) async -> Bool {
        do {
            try await store.removeSettledPayee(id)
            return true
        } catch {
            return false
        }
    }

    func settle(
        theyPaidYou: Bool, amount: Int64, on date: Date, accountId: UUID?, note: String, in store: ZenithStore,
        now: Date = .now
    ) async -> Bool {
        do {
            try await store.settle(
                payee: id, theyPaidYou: theyPaidYou, amount: amount, on: date, accountId: accountId, note: note,
                now: now, calendar: .zenith
            )
            settlements += 1
            return true
        } catch {
            return false
        }
    }
}
