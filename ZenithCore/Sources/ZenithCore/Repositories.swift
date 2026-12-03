import Foundation

// What the app's store does. Reads give values; each write is all or nothing.

public protocol TransactionRepository: Sendable {
    /// Not deleted, newest first.
    func transactions() async throws -> [Transaction]
    /// Not deleted, from `start` up to but not including `end`, newest first.
    func transactions(from start: Int64, to end: Int64) async throws -> [Transaction]
    func transaction(_ id: UUID) async throws -> Transaction?
    /// A payee's dues and settlements.
    func history(payee id: UUID) async throws -> [Transaction]
    /// Matches the note, category name or payee name, literally and ignoring case. Blank matches nothing.
    func search(_ query: String) async throws -> [Transaction]
    /// Inserts or updates by id.
    func save(_ transactions: [Transaction]) async throws
    func deleteTransactions(_ ids: [UUID]) async throws
}

public protocol CategoryRepository: Sendable {
    /// Archived ones included.
    func categories() async throws -> [Category]
    func save(_ category: Category) async throws
    func archiveCategory(_ id: UUID) async throws
    func mergeCategory(_ source: UUID, into target: UUID) async throws
}

public protocol PayeeRepository: Sendable {
    /// Not archived, by name.
    func payees() async throws -> [Payee]
    func save(_ payee: Payee) async throws
    func archivePayee(_ id: UUID) async throws
}

public protocol AccountRepository: Sendable {
    /// Not archived, in the user's order.
    func accounts() async throws -> [Account]
    func save(_ account: Account) async throws
    func archiveAccount(_ id: UUID) async throws
}

public protocol BudgetRepository: Sendable {
    /// The active budgets of the month starting at `startDate`, the overall one first.
    func budgets(startDate: Int64) async throws -> [Budget]
    func save(_ budgets: [Budget]) async throws
    func deactivateBudget(_ id: UUID) async throws
}

public protocol ChangeSource: Sendable {
    /// Yields at once and again after every write: reload on each.
    func changes() async -> AsyncStream<Void>
}

extension TransactionRepository {
    public func transactions(in period: MonthPeriod) async throws -> [Transaction] {
        try await transactions(from: period.startMillis, to: period.endMillis)
    }
}
