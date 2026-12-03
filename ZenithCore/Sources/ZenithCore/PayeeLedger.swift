import Foundation

public enum BalanceDirection: Sendable {
    case owesYou, youOwe, settled

    /// A positive balance means the payee owes the user.
    public init(net: Int64) {
        self = net > 0 ? .owesYou : (net < 0 ? .youOwe : .settled)
    }
}

/// One dues or settlement item, and the balance after it.
public struct LedgerEntry: Hashable, Sendable {
    public let transactionId: UUID
    public let type: TxnType
    public let amount: Int64
    public let at: Int64
    public let runningBalance: Int64
}

/// A payee's rolling balance, with its history. It is always derived from transactions; nothing is stored.
///
/// A due to the user and a settlement you paid move the balance up; a due from the user and a
/// settlement they paid move it down.
public struct PayeeLedger: Sendable {
    public let net: Int64
    /// Oldest first.
    public let history: [LedgerEntry]
    /// The first item since the balance last sat at zero, so a debt that was settled and then
    /// reopened counts from the reopening.
    public let oldestOpenAt: Int64?
    /// The dues in that open run.
    public let openDueCount: Int

    public var direction: BalanceDirection { BalanceDirection(net: net) }

    public init(_ transactions: [Transaction]) {
        let items = transactions
            .filter { !$0.isDeleted && Self.effect(of: $0) != nil }
            .sorted { Self.order($0) < Self.order($1) }
        var running: Int64 = 0
        var runStart = 0
        var history: [LedgerEntry] = []
        for (index, txn) in items.enumerated() {
            running += Self.effect(of: txn)!
            if running == 0 { runStart = index + 1 }
            history.append(LedgerEntry(
                transactionId: txn.id, type: txn.type, amount: txn.amount, at: txn.transactedAt, runningBalance: running
            ))
        }
        let open = items.dropFirst(runStart)
        net = running
        self.history = history
        oldestOpenAt = running == 0 ? nil : open.first?.transactedAt
        openDueCount = open.count { $0.type == .dueTo || $0.type == .dueFrom }
    }

    /// Ids carry no order, so ties on time fall back to when each was written, then dues before settlements,
    /// so that identical timestamps never close a balance that a due keeps open.
    private static func order(_ txn: Transaction) -> (Int64, Int64, Int, String) {
        let settles = txn.type == .settlementFrom || txn.type == .settlementTo
        return (txn.transactedAt, txn.createdAt, settles ? 1 : 0, txn.id.uuidString)
    }

    /// How a transaction moves the balance with its payee; nil if it does not.
    private static func effect(of txn: Transaction) -> Int64? {
        switch txn.type {
        case .dueTo, .settlementTo: txn.amount
        case .dueFrom, .settlementFrom: -txn.amount
        case .income, .expense, .transferIn, .transferOut: nil
        }
    }
}
