import Foundation

// The stored rows as plain values. Fields match the Android entities, except that ids are UUIDs; export
// numbers them. Times are epoch millis and amounts paise. Raw values are the names Android writes to files.

public enum TxnType: String, CaseIterable, Sendable {
    case income = "INCOME"
    case expense = "EXPENSE"
    case dueTo = "DUE_TO"
    case dueFrom = "DUE_FROM"
    case settlementFrom = "SETTLEMENT_FROM"
    case settlementTo = "SETTLEMENT_TO"
    case transferIn = "TRANSFER_IN"
    case transferOut = "TRANSFER_OUT"
}

public enum AccountType: String, CaseIterable, Sendable {
    case cash = "CASH"
    case upi = "UPI"
    case debitCard = "DEBIT_CARD"
    case creditCard = "CREDIT_CARD"
    case bankTransfer = "BANK_TRANSFER"
}

public enum BudgetPeriod: String, CaseIterable, Sendable {
    case monthly = "MONTHLY"
    case weekly = "WEEKLY"
    case daily = "DAILY"
    case custom = "CUSTOM"
}

public struct Transaction: Identifiable, Hashable, Sendable {
    public var id: UUID
    public var amount: Int64
    public var type: TxnType
    public var transactedAt: Int64
    public var createdAt: Int64
    public var updatedAt: Int64
    /// Android requires one; it is optional here because CloudKit relationships must be.
    public var categoryId: UUID?
    public var payeeId: UUID?
    public var accountId: UUID?
    public var note: String?
    public var receiptUri: String?
    public var currency: String
    public var isDeleted: Bool
    public var deletedAt: Int64?

    public init(
        id: UUID = UUID(), amount: Int64, type: TxnType, transactedAt: Int64, createdAt: Int64,
        updatedAt: Int64? = nil, categoryId: UUID? = nil, payeeId: UUID? = nil, accountId: UUID? = nil,
        note: String? = nil, receiptUri: String? = nil, currency: String = "INR", isDeleted: Bool = false,
        deletedAt: Int64? = nil
    ) {
        self.id = id
        self.amount = amount
        self.type = type
        self.transactedAt = transactedAt
        self.createdAt = createdAt
        self.updatedAt = updatedAt ?? createdAt
        self.categoryId = categoryId
        self.payeeId = payeeId
        self.accountId = accountId
        self.note = note
        self.receiptUri = receiptUri
        self.currency = currency
        self.isDeleted = isDeleted
        self.deletedAt = deletedAt
    }
}

public struct Category: Identifiable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    /// The stored icon key, or an emoji.
    public var emoji: String
    public var colorHex: String
    public var txnType: TxnType
    public var sortOrder: Int
    public var isDefault: Bool
    public var isDeleted: Bool

    public init(
        id: UUID = UUID(), name: String, emoji: String = "TAG", colorHex: String = "#9E9E9E",
        txnType: TxnType = .expense, sortOrder: Int = 0, isDefault: Bool = false, isDeleted: Bool = false
    ) {
        self.id = id
        self.name = name
        self.emoji = emoji
        self.colorHex = colorHex
        self.txnType = txnType
        self.sortOrder = sortOrder
        self.isDefault = isDefault
        self.isDeleted = isDeleted
    }
}

public struct Account: Identifiable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var type: AccountType
    public var colorHex: String
    public var emoji: String
    public var sortOrder: Int
    public var isDeleted: Bool
    /// Balance before the first recorded transaction.
    public var openingBalance: Int64

    public init(
        id: UUID = UUID(), name: String, type: AccountType = .cash, colorHex: String = "#9E9E9E", emoji: String = "",
        sortOrder: Int = 0, isDeleted: Bool = false, openingBalance: Int64 = 0
    ) {
        self.id = id
        self.name = name
        self.type = type
        self.colorHex = colorHex
        self.emoji = emoji
        self.sortOrder = sortOrder
        self.isDeleted = isDeleted
        self.openingBalance = openingBalance
    }
}

public struct Payee: Identifiable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var avatarUri: String?
    public var phone: String?
    public var upiId: String?
    public var createdAt: Int64
    public var isDeleted: Bool

    public init(
        id: UUID = UUID(), name: String, avatarUri: String? = nil, phone: String? = nil, upiId: String? = nil,
        createdAt: Int64 = 0, isDeleted: Bool = false
    ) {
        self.id = id
        self.name = name
        self.avatarUri = avatarUri
        self.phone = phone
        self.upiId = upiId
        self.createdAt = createdAt
        self.isDeleted = isDeleted
    }
}

public struct Budget: Identifiable, Hashable, Sendable {
    public var id: UUID
    /// Nil is the overall budget.
    public var categoryId: UUID?
    public var limitAmount: Int64
    public var periodType: BudgetPeriod
    /// The first millisecond of the month the budget belongs to.
    public var startDate: Int64?
    public var endDate: Int64?
    public var currency: String
    public var isActive: Bool

    public init(
        id: UUID = UUID(), categoryId: UUID? = nil, limitAmount: Int64, periodType: BudgetPeriod = .monthly,
        startDate: Int64? = nil, endDate: Int64? = nil, currency: String = "INR", isActive: Bool = true
    ) {
        self.id = id
        self.categoryId = categoryId
        self.limitAmount = limitAmount
        self.periodType = periodType
        self.startDate = startDate
        self.endDate = endDate
        self.currency = currency
        self.isActive = isActive
    }
}
