import Foundation

/// One payee's position, for the summary lists.
public struct PayeeBalanceLine: Identifiable, Hashable, Sendable {
    public var payeeId: UUID
    public var name: String
    public var net: Int64
    public var oldestOpenAt: Int64?

    public var id: UUID { payeeId }
    public var direction: BalanceDirection { BalanceDirection(net: net) }

    public init(payeeId: UUID, name: String, net: Int64, oldestOpenAt: Int64?) {
        self.payeeId = payeeId
        self.name = name
        self.net = net
        self.oldestOpenAt = oldestOpenAt
    }
}

/// Across everyone: what is owed to you, what you owe, the net, how many people sit on each side,
/// and the open balances oldest first.
public struct SharedBalanceSummary: Sendable {
    public let owedToYou: Int64
    public let youOwe: Int64
    public let net: Int64
    public let peopleOwingYou: Int
    public let peopleYouOwe: Int
    public let oldestFirst: [PayeeBalanceLine]
}

public enum SharedBalances {
    public static func summarize(_ lines: [PayeeBalanceLine]) -> SharedBalanceSummary {
        let owing = lines.filter { $0.direction == .owesYou }
        let owed = lines.filter { $0.direction == .youOwe }
        return SharedBalanceSummary(
            owedToYou: owing.reduce(0) { $0 + $1.net },
            youOwe: owed.reduce(0) { $0 - $1.net },
            net: lines.reduce(0) { $0 + $1.net },
            peopleOwingYou: owing.count,
            peopleYouOwe: owed.count,
            oldestFirst: (owing + owed).sorted {
                ($0.oldestOpenAt ?? .max, $0.name) < ($1.oldestOpenAt ?? .max, $1.name)
            }
        )
    }
}

/// A plain reminder for someone who owes the user. No network and nothing is sent.
public enum PayeeReminder {
    /// Nil unless the payee owes the user: the reminder is only for money coming in.
    public static func text(for name: String, net: Int64, grouping: NumberFormat = .indian) -> String? {
        guard net > 0 else { return nil }
        let amount = MoneyFormatter.format(net, grouping: grouping).text
        return "Hi \(name), a quick reminder that \(amount) is still outstanding. Thanks!"
    }
}
