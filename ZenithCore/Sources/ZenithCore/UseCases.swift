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
    /// A split's due keeps its person, type and time, and a transfer's side its amount, type and time.
    case linkedRow
    /// Another expense or due already has these exact times, which would blur the two splits.
    case timesTaken
    case noDefaultCategory
}

// MARK: Budgets

extension BudgetRepository {
    /// Creates or changes a month's budget. A nil category is the overall one.
    public func saveBudget(
        _ period: MonthPeriod, categoryId: UUID?, limit: Int64, today: Date, calendar: Calendar
    ) throws {
        try saveBudgets(period, limits: [(categoryId, limit)], today: today, calendar: calendar)
    }

    /// Several limits for a month, all or none.
    public func saveBudgets(
        _ period: MonthPeriod, limits: [(categoryId: UUID?, limit: Int64)], today: Date, calendar: Calendar
    ) throws {
        try requireEditable(period, today: today, calendar: calendar)
        guard limits.allSatisfy({ $0.limit > 0 }) else { throw UseCaseError.amountNotPositive }
        let existing = try budgets(startDate: period.startMillis)
        try save(
            limits.map { categoryId, limit in
                Budget(
                    id: existing.first { $0.categoryId == categoryId }?.id ?? UUID(), categoryId: categoryId,
                    limitAmount: limit, startDate: period.startMillis, endDate: period.endMillis
                )
            }
        )
    }

    /// Takes a category's budget (nil: the overall one) out of the month.
    public func removeBudget(_ categoryId: UUID?, in period: MonthPeriod, today: Date, calendar: Calendar) throws {
        try requireEditable(period, today: today, calendar: calendar)
        for budget in try budgets(startDate: period.startMillis) where budget.categoryId == categoryId {
            try deactivateBudget(budget.id)
        }
    }

    /// Copies last month's limits into a month that has none. Returns how many.
    public func copyBudgetsFromPreviousMonth(_ period: MonthPeriod, today: Date, calendar: Calendar) throws -> Int {
        try requireEditable(period, today: today, calendar: calendar)
        guard try budgets(startDate: period.startMillis).isEmpty else { return 0 }
        let copies = try budgets(startDate: period.previous(calendar: calendar).startMillis).map {
            Budget(
                categoryId: $0.categoryId, limitAmount: $0.limitAmount, periodType: $0.periodType,
                startDate: period.startMillis, endDate: period.endMillis, currency: $0.currency
            )
        }
        try save(copies)
        return copies.count
    }

    public func hideBudget(_ id: UUID, in period: MonthPeriod, today: Date, calendar: Calendar) throws {
        try requireEditable(period, today: today, calendar: calendar)
        try deactivateBudget(id)
    }

    private func requireEditable(_ period: MonthPeriod, today: Date, calendar: Calendar) throws {
        guard BudgetRules.isEditable(period, today: today, calendar: calendar) else {
            throw UseCaseError.pastMonthReadOnly
        }
    }
}

extension BudgetRepository where Self: TransactionRepository {
    public func monthBudgets(_ period: MonthPeriod, today: Date, calendar: Calendar) throws -> MonthBudgets {
        BudgetRules.summarize(
            period, budgets: try budgets(startDate: period.startMillis),
            transactions: try transactions(in: period), today: today, calendar: calendar
        )
    }
}

extension TransactionRepository {
    /// A limit per category: the average monthly spend over the three months before `period`, rounded.
    /// Categories with nothing to suggest are left out.
    public func suggestedBudgets(for period: MonthPeriod, calendar: Calendar) throws -> [UUID: Int64] {
        var months = [period.previous(calendar: calendar)]
        while months.count < 3 { months.append(months[months.count - 1].previous(calendar: calendar)) }
        let history = try transactions(from: months[2].startMillis, to: period.startMillis)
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
    ) throws {
        guard !shares.isEmpty, shares.values.allSatisfy({ $0 > 0 }), Split.custom(total, amounts: shares) != nil else {
            throw UseCaseError.sharesDoNotFit
        }
        let taken = try transactions(from: transactedAt, to: transactedAt + 1)
            .contains { $0.createdAt == now && ($0.type == .expense || $0.type == .dueTo) }
        guard !taken else { throw UseCaseError.timesTaken }
        func row(_ amount: Int64, _ type: TxnType, payee: UUID?, account: UUID?) -> Transaction {
            Transaction(
                amount: amount, type: type, transactedAt: transactedAt, createdAt: now, categoryId: categoryId,
                payeeId: payee, accountId: account, note: clean(note)
            )
        }
        try save(
            [row(total, .expense, payee: nil, account: accountId)]
                + shares.sorted { $0.key.uuidString < $1.key.uuidString }
                    .map { row($0.value, .dueTo, payee: $0.key, account: nil) }
        )
    }

    /// Saves an edit. Editing a split's expense carries its time, category and note to the dues.
    public func update(_ edited: Transaction) throws {
        guard let original = try transaction(edited.id) else { return try save([edited]) }
        var edited = edited
        let keepsPlace = edited.type == original.type && edited.transactedAt == original.transactedAt
        if original.type == .transferIn || original.type == .transferOut {
            guard keepsPlace, edited.amount == original.amount else { throw UseCaseError.linkedRow }
            return try save([edited])
        }
        guard let split = try split(containing: original) else { return try save([edited]) }
        edited.createdAt = original.createdAt
        if split.txn.id == edited.id {
            guard edited.type == .expense, Split.custom(edited.amount, amounts: amounts(split.shares)) != nil else {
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
            try save([edited] + dues)
        } else {
            guard keepsPlace, edited.payeeId != nil else { throw UseCaseError.linkedRow }
            let shares = split.shares.map { $0.id == edited.id ? edited : $0 }
            guard edited.amount > 0, Split.custom(split.txn.amount, amounts: amounts(shares)) != nil else {
                throw UseCaseError.sharesDoNotFit
            }
            try save([edited])
        }
    }

    /// Removes a transaction. A split's expense takes its dues with it, and one side of a transfer the other.
    public func delete(_ id: UUID) throws {
        guard let original = try transaction(id) else { return }
        var linked: [UUID] = []
        if original.type == .transferIn || original.type == .transferOut {
            let opposite: TxnType = original.type == .transferIn ? .transferOut : .transferIn
            let other = try transactions(from: original.transactedAt, to: original.transactedAt + 1).first {
                $0.type == opposite && $0.createdAt == original.createdAt && $0.amount == original.amount
            }
            linked = other.map { [$0.id] } ?? []
        } else if let split = try split(containing: original), split.id == id {
            linked = split.shares.map(\.id)
        }
        try deleteTransactions([id] + linked)
    }

    // By row, not payee, so two dues of one person both count.
    private func amounts(_ shares: [Transaction]) -> [UUID: Int64] {
        Dictionary(uniqueKeysWithValues: shares.map { ($0.id, $0.amount) })
    }

    private func split(containing txn: Transaction) throws -> TxnItem? {
        let moment = try transactions(from: txn.transactedAt, to: txn.transactedAt + 1)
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
    ) throws {
        guard amount > 0 else { throw UseCaseError.amountNotPositive }
        let category = try defaultCategory(theyPaidYou ? .income : .expense)
        try save([
            Transaction(
                amount: amount, type: theyPaidYou ? .settlementFrom : .settlementTo, transactedAt: transactedAt,
                createdAt: now, categoryId: category, payeeId: payee, accountId: accountId, note: clean(note)
            )
        ])
    }

    /// A pair of rows written together. Transfers are neither income nor spending.
    public func recordTransfer(
        from source: UUID, to destination: UUID, amount: Int64, transactedAt: Int64, now: Int64, note: String? = nil
    ) throws {
        guard amount > 0 else { throw UseCaseError.amountNotPositive }
        guard source != destination else { throw UseCaseError.sameAccount }
        func row(_ type: TxnType, account: UUID, category: UUID) -> Transaction {
            Transaction(
                amount: amount, type: type, transactedAt: transactedAt, createdAt: now, categoryId: category,
                accountId: account, note: clean(note)
            )
        }
        try save([
            row(.transferOut, account: source, category: try defaultCategory(.expense)),
            row(.transferIn, account: destination, category: try defaultCategory(.income)),
        ])
    }

    private func defaultCategory(_ type: TxnType) throws -> UUID {
        let found = try categories().first { $0.isDefault && $0.txnType == type && !$0.isDeleted }
        guard let found else { throw UseCaseError.noDefaultCategory }
        return found.id
    }
}

extension AccountRepository {
    public func saveAccount(_ account: Account) throws {
        var account = account
        account.name = account.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !account.name.isEmpty else { throw UseCaseError.blankName }
        try save(account)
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

    public init(payee: Payee, ledger: PayeeLedger, transactionCount: Int, lastInteractionAt: Int64?) {
        self.payee = payee
        self.ledger = ledger
        self.transactionCount = transactionCount
        self.lastInteractionAt = lastInteractionAt
    }
}

extension PayeeRepository where Self: TransactionRepository {
    /// Active payees, by name.
    public func payeeSummaries() throws -> [PayeeSummary] {
        let byPayee = Dictionary(grouping: try transactions(), by: \.payeeId)
        return try payees().map { payee in
            let own = byPayee[payee.id] ?? []
            return PayeeSummary(
                payee: payee, ledger: PayeeLedger(own), transactionCount: own.count,
                lastInteractionAt: own.map(\.transactedAt).max()
            )
        }
    }

    /// Across active payees only: removing someone takes their balance out.
    public func sharedBalances() throws -> SharedBalanceSummary {
        SharedBalances.summarize(
            try payeeSummaries().map {
                PayeeBalanceLine(
                    payeeId: $0.id, name: $0.payee.name, net: $0.ledger.net, oldestOpenAt: $0.ledger.oldestOpenAt
                )
            }
        )
    }
}

extension AccountRepository where Self: TransactionRepository {
    public func accountBalances() throws -> [AccountBalance] {
        AccountBalance.of(try accounts(), transactions: try transactions())
    }
}

extension AccountRepository where Self: TransactionRepository & PayeeRepository {
    public func netPosition() throws -> NetPosition {
        NetPosition(accounts: try accountBalances(), shared: try sharedBalances())
    }
}

extension CategoryRepository where Self: PayeeRepository & AccountRepository {
    /// Archived categories keep naming their old transactions; removed payees and accounts do not.
    public func transactionNames() throws -> TxnNames {
        let categories = try categories()
        return TxnNames(
            categories: Dictionary(categories.map { ($0.id, $0.name) }) { first, _ in first },
            payees: Dictionary(try payees().map { ($0.id, $0.name) }) { first, _ in first },
            accounts: Dictionary(try accounts().map { ($0.id, $0.name) }) { first, _ in first },
            categoryIcons: Dictionary(categories.map { ($0.id, $0.emoji) }) { first, _ in first }
        )
    }
}

private func clean(_ note: String?) -> String? {
    let trimmed = note?.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed?.isEmpty == false ? trimmed : nil
}
