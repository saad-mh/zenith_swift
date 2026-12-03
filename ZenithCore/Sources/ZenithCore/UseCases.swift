import Foundation

// The operations that need more than one repository call or have rules of their own. Plain reads and the
// month analytics are a repository call followed by the pure function (SpendAnalytics, PayeeLedger).

public enum UseCaseError: Error, Equatable {
    case pastMonthReadOnly
    case amountNotPositive
    case sameAccount
    case blankName
    /// No shares, a share of zero or less, or shares that add up to more than the expense.
    case sharesDoNotFit
    /// A split's dues keep their type and time: change the expense instead.
    case partOfSplit
    case noDefaultCategory
}

// MARK: Budgets

extension BudgetRepository {
    /// Creates or changes a month's budget. A nil category is the overall one.
    public func saveBudget(
        _ period: MonthPeriod, categoryId: UUID?, limit: Int64, today: Date, calendar: Calendar
    ) async throws {
        try requireEditable(period, today: today, calendar: calendar)
        guard limit > 0 else { throw UseCaseError.amountNotPositive }
        let existing = try await budgets(startDate: period.startMillis).first { $0.categoryId == categoryId }
        try await save([
            Budget(
                id: existing?.id ?? UUID(), categoryId: categoryId, limitAmount: limit,
                startDate: period.startMillis, endDate: period.endMillis
            )
        ])
    }

    /// Copies last month's limits into a month that has none. Returns how many.
    public func copyBudgetsFromPreviousMonth(_ period: MonthPeriod, today: Date, calendar: Calendar) async throws -> Int {
        try requireEditable(period, today: today, calendar: calendar)
        guard try await budgets(startDate: period.startMillis).isEmpty else { return 0 }
        let copies = try await budgets(startDate: period.previous(calendar: calendar).startMillis).map {
            Budget(
                categoryId: $0.categoryId, limitAmount: $0.limitAmount, periodType: $0.periodType,
                startDate: period.startMillis, endDate: period.endMillis, currency: $0.currency
            )
        }
        try await save(copies)
        return copies.count
    }

    public func hideBudget(_ id: UUID, in period: MonthPeriod, today: Date, calendar: Calendar) async throws {
        try requireEditable(period, today: today, calendar: calendar)
        try await deactivateBudget(id)
    }

    private func requireEditable(_ period: MonthPeriod, today: Date, calendar: Calendar) throws {
        guard BudgetRules.isEditable(period, today: today, calendar: calendar) else {
            throw UseCaseError.pastMonthReadOnly
        }
    }
}

extension BudgetRepository where Self: TransactionRepository {
    public func monthBudgets(_ period: MonthPeriod, today: Date, calendar: Calendar) async throws -> MonthBudgets {
        BudgetRules.summarize(
            period, budgets: try await budgets(startDate: period.startMillis),
            transactions: try await transactions(in: period), today: today, calendar: calendar
        )
    }
}

extension TransactionRepository {
    /// A limit per category: the average monthly spend over the three months before `period`, rounded.
    /// Categories with nothing to suggest are left out.
    public func suggestedBudgets(for period: MonthPeriod, calendar: Calendar) async throws -> [UUID: Int64] {
        var months = [period.previous(calendar: calendar)]
        while months.count < 3 { months.append(months[months.count - 1].previous(calendar: calendar)) }
        let history = try await transactions(from: months[2].startMillis, to: period.startMillis)
        var totals: [UUID: Int64] = [:]
        for month in months {
            for total in SpendAnalytics.spendByCategory(history, period: month) {
                guard let category = total.categoryId else { continue }
                totals[category, default: 0] += total.amount
            }
        }
        return totals.mapValues { BudgetRules.roundSuggestion($0 / Int64(months.count)) }.filter { $0.value > 0 }
    }
}

// MARK: Splits

extension TransactionRepository {
    /// Writes the expense and a due for each person's share together. The shared times mark them as one split.
    public func saveSplit(
        total: Int64, shares: [UUID: Int64], transactedAt: Int64, now: Int64, categoryId: UUID?,
        accountId: UUID? = nil, note: String? = nil
    ) async throws {
        guard !shares.isEmpty, shares.values.allSatisfy({ $0 > 0 }), shares.values.reduce(0, +) <= total else {
            throw UseCaseError.sharesDoNotFit
        }
        func row(_ amount: Int64, _ type: TxnType, payee: UUID?, account: UUID?) -> Transaction {
            Transaction(
                amount: amount, type: type, transactedAt: transactedAt, createdAt: now, categoryId: categoryId,
                payeeId: payee, accountId: account, note: clean(note)
            )
        }
        try await save(
            [row(total, .expense, payee: nil, account: accountId)]
                + shares.sorted { $0.key.uuidString < $1.key.uuidString }
                    .map { row($0.value, .dueTo, payee: $0.key, account: nil) }
        )
    }

    /// Saves an edit. Editing a split's expense carries its time, category and note to the dues.
    public func update(_ edited: Transaction) async throws {
        guard let original = try await transaction(edited.id), let split = try await split(containing: original) else {
            return try await save([edited])
        }
        var edited = edited
        edited.createdAt = original.createdAt
        if split.txn.id == edited.id {
            guard edited.type == .expense, split.shares.reduce(0, { $0 + $1.amount }) <= edited.amount else {
                throw UseCaseError.sharesDoNotFit
            }
            let dues = split.shares.map { share in
                var share = share
                share.transactedAt = edited.transactedAt
                share.categoryId = edited.categoryId
                share.note = edited.note
                share.updatedAt = edited.updatedAt
                return share
            }
            try await save([edited] + dues)
        } else {
            guard edited.type == original.type, edited.transactedAt == original.transactedAt else {
                throw UseCaseError.partOfSplit
            }
            let others = split.shares.reduce(0) { $0 + ($1.id == edited.id ? 0 : $1.amount) }
            guard others + edited.amount <= split.txn.amount else { throw UseCaseError.sharesDoNotFit }
            try await save([edited])
        }
    }

    /// Removes a transaction; a split's expense takes its dues with it.
    public func delete(_ id: UUID) async throws {
        guard let original = try await transaction(id) else { return }
        let split = try await split(containing: original)
        let dues = split?.txn.id == id ? split?.shares.map(\.id) ?? [] : []
        try await deleteTransactions([id] + dues)
    }

    private func split(containing txn: Transaction) async throws -> TxnItem? {
        let moment = try await transactions(from: txn.transactedAt, to: txn.transactedAt + 1)
        return TxnItems.of(moment, names: TxnNames()).first { item in
            !item.shares.isEmpty && (item.id == txn.id || item.shares.contains { $0.id == txn.id })
        }
    }
}

// MARK: Money between people and accounts

extension TransactionRepository where Self: CategoryRepository {
    /// Money moved to or from a payee. Any positive amount is valid, over-payment included: the balance follows
    /// from the rows.
    public func recordSettlement(
        payee: UUID, theyPaidYou: Bool, amount: Int64, transactedAt: Int64, now: Int64, accountId: UUID? = nil,
        note: String? = nil
    ) async throws {
        guard amount > 0 else { throw UseCaseError.amountNotPositive }
        let category = try await defaultCategory(theyPaidYou ? .income : .expense)
        try await save([
            Transaction(
                amount: amount, type: theyPaidYou ? .settlementFrom : .settlementTo, transactedAt: transactedAt,
                createdAt: now, categoryId: category, payeeId: payee, accountId: accountId, note: clean(note)
            )
        ])
    }

    /// A pair of rows written together. Transfers are neither income nor spending.
    public func recordTransfer(
        from source: UUID, to destination: UUID, amount: Int64, transactedAt: Int64, now: Int64, note: String? = nil
    ) async throws {
        guard amount > 0 else { throw UseCaseError.amountNotPositive }
        guard source != destination else { throw UseCaseError.sameAccount }
        func row(_ type: TxnType, account: UUID, category: UUID) -> Transaction {
            Transaction(
                amount: amount, type: type, transactedAt: transactedAt, createdAt: now, categoryId: category,
                accountId: account, note: clean(note)
            )
        }
        try await save([
            row(.transferOut, account: source, category: try await defaultCategory(.expense)),
            row(.transferIn, account: destination, category: try await defaultCategory(.income)),
        ])
    }

    private func defaultCategory(_ type: TxnType) async throws -> UUID {
        let found = try await categories().first { $0.isDefault && $0.txnType == type && !$0.isDeleted }
        guard let found else { throw UseCaseError.noDefaultCategory }
        return found.id
    }
}

extension AccountRepository {
    public func saveAccount(_ account: Account) async throws {
        var account = account
        account.name = account.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !account.name.isEmpty else { throw UseCaseError.blankName }
        try await save(account)
    }
}

// MARK: Derived views

/// A payee with what their transactions add up to.
public struct PayeeSummary: Identifiable, Sendable {
    public let payee: Payee
    public let ledger: PayeeLedger
    /// Every transaction naming them, and the time of the latest.
    public let transactionCount: Int
    public let lastInteractionAt: Int64?

    public var id: UUID { payee.id }
}

extension PayeeRepository where Self: TransactionRepository {
    /// Active payees, by name.
    public func payeeSummaries() async throws -> [PayeeSummary] {
        let byPayee = Dictionary(grouping: try await transactions(), by: \.payeeId)
        return try await payees().map { payee in
            let own = byPayee[payee.id] ?? []
            return PayeeSummary(
                payee: payee, ledger: PayeeLedger(own), transactionCount: own.count,
                lastInteractionAt: own.map(\.transactedAt).max()
            )
        }
    }

    /// Across active payees only: removing someone takes their balance out.
    public func sharedBalances() async throws -> SharedBalanceSummary {
        SharedBalances.summarize(
            try await payeeSummaries().map {
                PayeeBalanceLine(
                    payeeId: $0.id, name: $0.payee.name, net: $0.ledger.net, oldestOpenAt: $0.ledger.oldestOpenAt
                )
            }
        )
    }
}

extension AccountRepository where Self: TransactionRepository {
    public func accountBalances() async throws -> [AccountBalance] {
        AccountBalance.of(try await accounts(), transactions: try await transactions())
    }
}

extension AccountRepository where Self: TransactionRepository & PayeeRepository {
    public func netPosition() async throws -> NetPosition {
        NetPosition(accounts: try await accountBalances(), shared: try await sharedBalances())
    }
}

extension CategoryRepository where Self: PayeeRepository & AccountRepository {
    /// Archived categories keep naming their old transactions; removed payees and accounts do not.
    public func transactionNames() async throws -> TxnNames {
        let categories = try await categories()
        return TxnNames(
            categories: Dictionary(categories.map { ($0.id, $0.name) }) { first, _ in first },
            payees: Dictionary(try await payees().map { ($0.id, $0.name) }) { first, _ in first },
            accounts: Dictionary(try await accounts().map { ($0.id, $0.name) }) { first, _ in first },
            categoryIcons: Dictionary(categories.map { ($0.id, $0.emoji) }) { first, _ in first }
        )
    }
}

private func clean(_ note: String?) -> String? {
    let trimmed = note?.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed?.isEmpty == false ? trimmed : nil
}
