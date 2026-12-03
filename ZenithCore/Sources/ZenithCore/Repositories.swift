import Foundation

// What the app's store does. Reads give values; each write is all or nothing. The requirements are synchronous on
// an actor, so a use case that reads, checks and writes cannot be interleaved with another, and its sums run there.

public protocol TransactionRepository: Actor {
    /// Not deleted, newest first.
    func transactions() throws -> [Transaction]
    /// Not deleted, from `start` up to but not including `end`, newest first.
    func transactions(from start: Int64, to end: Int64) throws -> [Transaction]
    func transaction(_ id: UUID) throws -> Transaction?
    /// A payee's dues and settlements.
    func history(payee id: UUID) throws -> [Transaction]
    /// Matches the note, category name or payee name, literally and ignoring case. Blank matches nothing.
    func search(_ query: String) throws -> [Transaction]
    /// Inserts or updates by id.
    func save(_ transactions: [Transaction]) throws
    func deleteTransactions(_ ids: [UUID]) throws
}

public protocol CategoryRepository: Actor {
    /// Archived ones included.
    func categories() throws -> [Category]
    func save(_ category: Category) throws
    func archiveCategory(_ id: UUID) throws
    func mergeCategory(_ source: UUID, into target: UUID) throws
}

public protocol PayeeRepository: Actor {
    /// Not archived, by name.
    func payees() throws -> [Payee]
    func save(_ payee: Payee) throws
    func archivePayee(_ id: UUID) throws
}

public protocol AccountRepository: Actor {
    /// Not archived, in the user's order.
    func accounts() throws -> [Account]
    func save(_ account: Account) throws
    func archiveAccount(_ id: UUID) throws
}

public protocol BudgetRepository: Actor {
    /// The active budgets of the month starting at `startDate`, the overall one first.
    func budgets(startDate: Int64) throws -> [Budget]
    func save(_ budgets: [Budget]) throws
    func deactivateBudget(_ id: UUID) throws
}

public protocol ChangeSource: Actor {
    /// Yields at once and again after every write: reload on each.
    func changes() -> AsyncStream<Void>
}

extension TransactionRepository {
    public func transactions(in period: MonthPeriod) throws -> [Transaction] {
        try transactions(from: period.startMillis, to: period.endMillis)
    }
}
