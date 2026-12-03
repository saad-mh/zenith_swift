import Foundation

/// An account with its balance: the opening balance plus every cash movement on it. Never stored.
public struct AccountBalance: Identifiable, Hashable, Sendable {
    public let account: Account
    public let balance: Int64

    public var id: UUID { account.id }

    public init(account: Account, balance: Int64) {
        self.account = account
        self.balance = balance
    }

    /// Active accounts in their sort order. Dues move no money, so they are not counted.
    public static func of(_ accounts: [Account], transactions: [Transaction]) -> [AccountBalance] {
        var movement: [UUID: Int64] = [:]
        for txn in transactions where !txn.isDeleted {
            guard let account = txn.accountId else { continue }
            switch txn.type {
            case .income, .settlementFrom, .transferIn: movement[account, default: 0] += txn.amount
            case .expense, .settlementTo, .transferOut: movement[account, default: 0] -= txn.amount
            case .dueTo, .dueFrom: break
            }
        }
        return accounts
            .filter { !$0.isDeleted }
            .sorted { ($0.sortOrder, $0.name, $0.id.uuidString) < ($1.sortOrder, $1.name, $1.id.uuidString) }
            .map { AccountBalance(account: $0, balance: $0.openingBalance + movement[$0.id, default: 0]) }
    }
}

/// What you are worth on paper: the sum of your accounts, plus the net of what friends owe you
/// and what you owe them.
public struct NetPosition: Sendable {
    public let accountsTotal: Int64
    public let accountCount: Int
    public let friendsNet: Int64

    public var net: Int64 { accountsTotal + friendsNet }

    public init(accountsTotal: Int64, accountCount: Int, friendsNet: Int64) {
        self.accountsTotal = accountsTotal
        self.accountCount = accountCount
        self.friendsNet = friendsNet
    }

    /// `accounts` are the active ones: archived accounts are out of the figure.
    public init(accounts: [AccountBalance], shared: SharedBalanceSummary) {
        self.init(
            accountsTotal: accounts.reduce(0) { $0 + $1.balance }, accountCount: accounts.count, friendsNet: shared.net
        )
    }

    /// "₹1,02,340 in 4 accounts + ₹4,730 from friends", or "− ₹420 owed to friends" when that net is negative.
    public func subtitle(grouping: NumberFormat = .indian) -> String {
        func money(_ paise: Int64) -> String { MoneyFormatter.format(paise, grouping: grouping).text }
        let accounts = "\(money(accountsTotal)) in \(accountCount) \(accountCount == 1 ? "account" : "accounts")"
        if friendsNet > 0 { return "\(accounts) + \(money(friendsNet)) from friends" }
        if friendsNet < 0 { return "\(accounts) − \(money(abs(friendsNet))) owed to friends" }
        return "\(accounts), friends settled"
    }
}
