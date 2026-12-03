import Foundation
import SwiftData
import ZenithCore

nonisolated enum StoreError: Error, Equatable {
    /// A row points at a category, payee or account that is not stored.
    case missingReference(UUID)
    case duplicateID(UUID)
    /// A built-in category cannot be archived or merged away.
    case builtInCategory(UUID)
    /// Income and expense categories do not merge into each other.
    case mixedCategoryTypes
}

nonisolated enum ZenithContainer {
    /// Sync is off in 1.0. A failure to open is the caller's to report: the store is never deleted to recover.
    static func make(
        inMemory: Bool = false, url: URL? = nil, cloudKit: ModelConfiguration.CloudKitDatabase = .none
    ) throws -> ModelContainer {
        let schema = Schema(versionedSchema: SchemaV1.self)
        let configuration = if let url {
            ModelConfiguration(schema: schema, url: url, cloudKitDatabase: cloudKit)
        } else {
            ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory, cloudKitDatabase: cloudKit)
        }
        return try ModelContainer(for: schema, migrationPlan: ZenithMigrationPlan.self, configurations: configuration)
    }
}

/// The only way to the stored rows. Reads return ZenithCore values; every write is one save, or nothing.
@ModelActor
actor ZenithStore: TransactionRepository, CategoryRepository, PayeeRepository, AccountRepository, BudgetRepository,
    ChangeSource {
    private var watchers: [UUID: AsyncStream<Void>.Continuation] = [:]

    /// Made away from the main actor, because a model actor works on the thread that created its context.
    @concurrent static func open(_ container: ModelContainer) async -> ZenithStore {
        ZenithStore(modelContainer: container)
    }

    func changes() -> AsyncStream<Void> {
        let id = UUID()
        let (stream, continuation) = AsyncStream.makeStream(of: Void.self, bufferingPolicy: .bufferingNewest(1))
        watchers[id] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { await self?.stopWatching(id) }
        }
        continuation.yield()
        return stream
    }

    private func stopWatching(_ id: UUID) {
        watchers[id] = nil
    }

    // MARK: Transactions

    /// Not deleted, newest first.
    func transactions() throws -> [ZenithCore.Transaction] {
        try transactions(matching: #Predicate { !$0.archived })
    }

    /// Not deleted, from `start` up to but not including `end`.
    func transactions(from start: Int64, to end: Int64) throws -> [ZenithCore.Transaction] {
        try transactions(matching: #Predicate { !$0.archived && $0.transactedAt >= start && $0.transactedAt < end })
    }

    func transaction(_ id: UUID) throws -> ZenithCore.Transaction? {
        try find(TransactionRecord.self, id)?.value
    }

    /// A payee's dues and settlements.
    func history(payee id: UUID) throws -> [ZenithCore.Transaction] {
        let shared: Set<TxnType> = [.dueTo, .dueFrom, .settlementFrom, .settlementTo]
        return try transactions(matching: #Predicate { !$0.archived && $0.payee?.uuid == id })
            .filter { shared.contains($0.type) }
    }

    /// Matches the note, category name or payee name, literally and ignoring case. Blank matches nothing.
    // shortcut: scans every transaction in memory, move into a predicate if search gets slow.
    func search(_ query: String) throws -> [ZenithCore.Transaction] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return [] }
        return newestFirst(
            try fetch(#Predicate<TransactionRecord> { !$0.archived })
                .filter { record in
                    [record.note, record.category?.name, record.payee?.name].contains {
                        $0?.range(of: term, options: .caseInsensitive) != nil
                    }
                }
                .map(\.value)
        )
    }

    /// Inserts or updates by id, all or none.
    func save(_ transactions: [ZenithCore.Transaction]) throws {
        try write {
            for value in transactions {
                let category = try reference(CategoryRecord.self, value.categoryId)
                let payee = try reference(PayeeRecord.self, value.payeeId)
                let account = try reference(AccountRecord.self, value.accountId)
                try upsert(TransactionRecord.self, value.id)
                    .apply(value, category: category, payee: payee, account: account)
            }
        }
    }

    /// Transactions are removed for good.
    func deleteTransactions(_ ids: [UUID]) throws {
        try write {
            for id in ids {
                if let record = try find(TransactionRecord.self, id) { modelContext.delete(record) }
            }
        }
    }

    // MARK: Categories

    /// Archived ones included, so old transactions keep their name.
    func categories() throws -> [ZenithCore.Category] {
        try fetch(CategoryRecord.self).map(\.value)
            .sorted { ($0.sortOrder, $0.id.uuidString) < ($1.sortOrder, $1.id.uuidString) }
    }

    func save(_ category: ZenithCore.Category) throws {
        try write { try upsert(CategoryRecord.self, category.id).apply(category) }
    }

    /// There is no category delete: transactions must always be able to name theirs.
    func archiveCategory(_ id: UUID) throws {
        try write {
            guard let record = try find(CategoryRecord.self, id) else { return }
            guard !record.isDefault else { throw StoreError.builtInCategory(id) }
            record.archived = true
        }
    }

    /// Moves everything from one category into another and archives the source.
    func mergeCategory(_ source: UUID, into target: UUID) throws {
        guard source != target else { return }
        try write {
            guard let from = try find(CategoryRecord.self, source) else { throw StoreError.missingReference(source) }
            guard let into = try find(CategoryRecord.self, target) else { throw StoreError.missingReference(target) }
            guard !from.isDefault else { throw StoreError.builtInCategory(source) }
            guard from.txnTypeRaw == into.txnTypeRaw else { throw StoreError.mixedCategoryTypes }
            for record in from.transactions ?? [] { record.category = into }
            // A month keeps one budget per category, so the source's gives way where the target has one.
            let taken = Set((into.budgets ?? []).filter(\.isActive).map(\.startDate))
            for budget in from.budgets ?? [] {
                if taken.contains(budget.startDate) { budget.isActive = false }
                budget.category = into
            }
            from.archived = true
        }
    }

    // MARK: Payees

    /// Not archived, by name.
    func payees() throws -> [Payee] {
        sorted(try fetch(#Predicate<PayeeRecord> { !$0.archived }).map(\.value))
    }

    func save(_ payee: Payee) throws {
        try write { try upsert(PayeeRecord.self, payee.id).apply(payee) }
    }

    func archivePayee(_ id: UUID) throws {
        try write { try find(PayeeRecord.self, id)?.archived = true }
    }

    // MARK: Accounts

    /// Not archived, in the user's order.
    func accounts() throws -> [Account] {
        sorted(try fetch(#Predicate<AccountRecord> { !$0.archived }).map(\.value))
    }

    func save(_ account: Account) throws {
        try write { try upsert(AccountRecord.self, account.id).apply(account) }
    }

    func archiveAccount(_ id: UUID) throws {
        try write { try find(AccountRecord.self, id)?.archived = true }
    }

    // MARK: Budgets

    /// The active budgets of the month starting at `startDate`: the overall one, then in category order.
    func budgets(startDate: Int64) throws -> [Budget] {
        sorted(try fetch(#Predicate<BudgetRecord> { $0.isActive && $0.startDate == startDate }))
    }

    func save(_ budgets: [Budget]) throws {
        try write {
            for budget in budgets {
                let category = try reference(CategoryRecord.self, budget.categoryId)
                try upsert(BudgetRecord.self, budget.id).apply(budget, category: category)
            }
        }
    }

    func deactivateBudget(_ id: UUID) throws {
        try write { try find(BudgetRecord.self, id)?.isActive = false }
    }

    // MARK: Everything

    /// Everything but the transactions.
    func tables() throws -> Snapshot {
        Snapshot(
            payees: sorted(try fetch(PayeeRecord.self).map(\.value)),
            categories: try categories(),
            accounts: sorted(try fetch(AccountRecord.self).map(\.value)),
            budgets: sorted(try fetch(BudgetRecord.self))
        )
    }

    /// Every row, deleted ones included.
    func snapshot() throws -> Snapshot {
        var snapshot = try tables()
        snapshot.transactions = newestFirst(try fetch(TransactionRecord.self).map(\.value))
        return snapshot
    }

    /// Wipes the store and loads `snapshot` in one save, so a failure leaves the old data.
    func replaceAll(with snapshot: Snapshot) throws {
        try write {
            try removeAll(TransactionRecord.self)
            try removeAll(BudgetRecord.self)
            try removeAll(PayeeRecord.self)
            try removeAll(CategoryRecord.self)
            try removeAll(AccountRecord.self)

            let categories = try insert(snapshot.categories, id: \.id) { CategoryRecord.init() } apply: { $0.apply($1) }
            let payees = try insert(snapshot.payees, id: \.id) { PayeeRecord.init() } apply: { $0.apply($1) }
            let accounts = try insert(snapshot.accounts, id: \.id) { AccountRecord.init() } apply: { $0.apply($1) }

            func link<Record>(_ records: [UUID: Record], _ id: UUID?) throws -> Record? {
                guard let id else { return nil }
                guard let record = records[id] else { throw StoreError.missingReference(id) }
                return record
            }

            _ = try insert(snapshot.transactions, id: \.id) { TransactionRecord.init() } apply: {
                $0.apply(
                    $1, category: try link(categories, $1.categoryId), payee: try link(payees, $1.payeeId),
                    account: try link(accounts, $1.accountId)
                )
            }
            _ = try insert(snapshot.budgets, id: \.id) { BudgetRecord.init() } apply: {
                $0.apply($1, category: try link(categories, $1.categoryId))
            }
        }
    }

    /// Delete-all: nothing but the default categories.
    func resetToDefaults() throws {
        try replaceAll(with: Snapshot(categories: DefaultCategories.all))
    }

    /// First run. Does nothing once any category exists.
    func seedIfNeeded() throws {
        if try Self.seedIfNeeded(modelContext) { announce() }
    }

    /// Also for launch, which seeds before the first screen reads. True if it added them.
    @discardableResult
    static func seedIfNeeded(_ context: ModelContext) throws -> Bool {
        guard try context.fetchCount(FetchDescriptor<CategoryRecord>()) == 0 else { return false }
        for category in DefaultCategories.all {
            let record = CategoryRecord()
            context.insert(record)
            record.apply(category)
        }
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        return true
    }

    // MARK: Plumbing

    private func announce() {
        for watcher in watchers.values { watcher.yield() }
    }

    private func write<T>(_ body: () throws -> T) throws -> T {
        modelContext.autosaveEnabled = false
        do {
            let result = try body()
            try modelContext.save()
            announce()
            return result
        } catch {
            modelContext.rollback()
            throw error
        }
    }

    private func fetch<R: PersistentModel>(_ predicate: Predicate<R>) throws -> [R] {
        try modelContext.fetch(FetchDescriptor(predicate: predicate))
    }

    private func fetch<R: PersistentModel>(_: R.Type) throws -> [R] {
        try modelContext.fetch(FetchDescriptor<R>())
    }

    private func transactions(matching predicate: Predicate<TransactionRecord>) throws -> [ZenithCore.Transaction] {
        newestFirst(try fetch(predicate).map(\.value))
    }

    private func newestFirst(_ transactions: [ZenithCore.Transaction]) -> [ZenithCore.Transaction] {
        transactions.sorted {
            ($0.transactedAt, $0.createdAt, $0.id.uuidString) > ($1.transactedAt, $1.createdAt, $1.id.uuidString)
        }
    }

    private func sorted(_ payees: [Payee]) -> [Payee] {
        payees.sorted { ($0.name.lowercased(), $0.id.uuidString) < ($1.name.lowercased(), $1.id.uuidString) }
    }

    private func sorted(_ accounts: [Account]) -> [Account] {
        accounts.sorted { ($0.sortOrder, $0.name, $0.id.uuidString) < ($1.sortOrder, $1.name, $1.id.uuidString) }
    }

    // By month, then the overall budget (it has no category) before the categories in their order.
    private func sorted(_ budgets: [BudgetRecord]) -> [Budget] {
        func key(_ record: BudgetRecord) -> (Int64, Int, String) {
            (record.startDate ?? 0, record.category?.sortOrder ?? Int.min, record.uuid.uuidString)
        }
        return budgets.sorted { key($0) < key($1) }.map(\.value)
    }

    private func find<R: StoredRecord>(_: R.Type, _ id: UUID) throws -> R? {
        try fetch(R.matching(id)).first
    }

    private func reference<R: StoredRecord>(_ type: R.Type, _ id: UUID?) throws -> R? {
        guard let id else { return nil }
        guard let record = try find(type, id) else { throw StoreError.missingReference(id) }
        return record
    }

    private func upsert<R: StoredRecord>(_ type: R.Type, _ id: UUID) throws -> R {
        if let record = try find(type, id) { return record }
        let record = R()
        record.uuid = id
        modelContext.insert(record)
        return record
    }

    // Object by object: a batch delete skips the relationship rules and cannot be rolled back.
    private func removeAll<R: PersistentModel>(_ type: R.Type) throws {
        for record in try fetch(type) { modelContext.delete(record) }
    }

    private func insert<Value, R: PersistentModel>(
        _ values: [Value], id: KeyPath<Value, UUID>, make: () -> R, apply: (R, Value) throws -> Void
    ) throws -> [UUID: R] {
        var records: [UUID: R] = [:]
        for value in values {
            let record = make()
            guard records.updateValue(record, forKey: value[keyPath: id]) == nil else {
                throw StoreError.duplicateID(value[keyPath: id])
            }
            modelContext.insert(record)
            try apply(record, value)
        }
        return records
    }
}
