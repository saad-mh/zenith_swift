import Foundation
import SwiftData
import ZenithCore

// Records to and from the ZenithCore values. A raw value this build does not know (written by a newer one)
// reads as the property's default instead of failing the whole fetch.
// shortcut: saving such a row writes the default over the unknown value, keep the raw string once sync (#32) lets
// two builds share a store.

/// What the store needs to look up and upsert a row by its UUID.
nonisolated protocol StoredRecord: PersistentModel {
    init()
    var uuid: UUID { get set }
    static func matching(_ id: UUID) -> Predicate<Self>
}

nonisolated extension SchemaV1.TransactionRecord: StoredRecord {
    static func matching(_ id: UUID) -> Predicate<TransactionRecord> { #Predicate { $0.uuid == id } }

    var value: ZenithCore.Transaction {
        ZenithCore.Transaction(
            id: uuid, amount: amount, type: TxnType(rawValue: typeRaw) ?? .expense, transactedAt: transactedAt,
            createdAt: createdAt, updatedAt: updatedAt, categoryId: category?.uuid, payeeId: payee?.uuid,
            accountId: account?.uuid, note: note, receiptUri: receiptUri, currency: currency, isDeleted: archived,
            deletedAt: deletedAt
        )
    }

    /// The references are passed as records: the caller resolves the value's ids.
    func apply(
        _ value: ZenithCore.Transaction, category: CategoryRecord?, payee: PayeeRecord?, account: AccountRecord?
    ) {
        uuid = value.id
        amount = value.amount
        typeRaw = value.type.rawValue
        transactedAt = value.transactedAt
        createdAt = value.createdAt
        updatedAt = value.updatedAt
        self.category = category
        self.payee = payee
        self.account = account
        note = value.note
        receiptUri = value.receiptUri
        currency = value.currency
        archived = value.isDeleted
        deletedAt = value.deletedAt
    }
}

nonisolated extension SchemaV1.PayeeRecord: StoredRecord {
    static func matching(_ id: UUID) -> Predicate<PayeeRecord> { #Predicate { $0.uuid == id } }

    var value: Payee {
        Payee(
            id: uuid, name: name, avatarUri: avatarUri, phone: phone, upiId: upiId, createdAt: createdAt,
            isDeleted: archived
        )
    }

    func apply(_ value: Payee) {
        uuid = value.id
        name = value.name
        avatarUri = value.avatarUri
        phone = value.phone
        upiId = value.upiId
        createdAt = value.createdAt
        archived = value.isDeleted
    }
}

nonisolated extension SchemaV1.CategoryRecord: StoredRecord {
    static func matching(_ id: UUID) -> Predicate<CategoryRecord> { #Predicate { $0.uuid == id } }

    var value: ZenithCore.Category {
        ZenithCore.Category(
            id: uuid, name: name, emoji: emoji, colorHex: colorHex, txnType: TxnType(rawValue: txnTypeRaw) ?? .expense,
            sortOrder: sortOrder, isDefault: isDefault, isDeleted: archived
        )
    }

    func apply(_ value: ZenithCore.Category) {
        uuid = value.id
        name = value.name
        emoji = value.emoji
        colorHex = value.colorHex
        txnTypeRaw = value.txnType.rawValue
        sortOrder = value.sortOrder
        isDefault = value.isDefault
        archived = value.isDeleted
    }
}

nonisolated extension SchemaV1.AccountRecord: StoredRecord {
    static func matching(_ id: UUID) -> Predicate<AccountRecord> { #Predicate { $0.uuid == id } }

    var value: Account {
        Account(
            id: uuid, name: name, type: AccountType(rawValue: typeRaw) ?? .cash, colorHex: colorHex, emoji: emoji,
            sortOrder: sortOrder, isDeleted: archived, openingBalance: openingBalance
        )
    }

    func apply(_ value: Account) {
        uuid = value.id
        name = value.name
        typeRaw = value.type.rawValue
        colorHex = value.colorHex
        emoji = value.emoji
        sortOrder = value.sortOrder
        archived = value.isDeleted
        openingBalance = value.openingBalance
    }
}

nonisolated extension SchemaV1.BudgetRecord: StoredRecord {
    static func matching(_ id: UUID) -> Predicate<BudgetRecord> { #Predicate { $0.uuid == id } }

    var value: Budget {
        Budget(
            id: uuid, categoryId: category?.uuid, limitAmount: limitAmount,
            periodType: BudgetPeriod(rawValue: periodTypeRaw) ?? .monthly, startDate: startDate, endDate: endDate,
            currency: currency, isActive: isActive
        )
    }

    func apply(_ value: Budget, category: CategoryRecord?) {
        uuid = value.id
        self.category = category
        limitAmount = value.limitAmount
        periodTypeRaw = value.periodType.rawValue
        startDate = value.startDate
        endDate = value.endDate
        currency = value.currency
        isActive = value.isActive
    }
}
