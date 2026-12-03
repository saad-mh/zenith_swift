import Foundation

/// Every stored row, deleted ones included: what delete-all, import and restore replace.
public struct Snapshot: Equatable, Sendable {
    public var transactions: [Transaction]
    public var payees: [Payee]
    public var categories: [Category]
    public var accounts: [Account]
    public var budgets: [Budget]

    public init(
        transactions: [Transaction] = [], payees: [Payee] = [], categories: [Category] = [],
        accounts: [Account] = [], budgets: [Budget] = []
    ) {
        self.transactions = transactions
        self.payees = payees
        self.categories = categories
        self.accounts = accounts
        self.budgets = budgets
    }
}
