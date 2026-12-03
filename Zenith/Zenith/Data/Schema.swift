import Foundation
import SwiftData
import ZenithCore

// The stored schema. Never change a released version in place and never delete the store to get past a
// migration: add SchemaV2 and a stage to the plan. See docs/DATABASE_REFERENCE.md.
//
// CloudKit rules, so sync can be added without a migration: every property has a default or is optional,
// every relationship is optional and has an inverse, nothing is unique, ordered or `deny`.

nonisolated enum SchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [TransactionRecord.self, PayeeRecord.self, CategoryRecord.self, AccountRecord.self, BudgetRecord.self]
    }

    @Model final class TransactionRecord {
        var uuid: UUID = UUID()
        var amount: Int64 = 0
        var typeRaw: String = "EXPENSE"
        var transactedAt: Int64 = 0
        var createdAt: Int64 = 0
        var updatedAt: Int64 = 0
        var category: CategoryRecord?
        var payee: PayeeRecord?
        var account: AccountRecord?
        var note: String?
        var receiptUri: String?
        var currency: String = "INR"
        // Not `isDeleted`: PersistentModel already has one, meaning "removed from the context".
        var archived: Bool = false
        var deletedAt: Int64?

        init() {}
    }

    @Model final class PayeeRecord {
        var uuid: UUID = UUID()
        var name: String = ""
        var avatarUri: String?
        var phone: String?
        var upiId: String?
        var createdAt: Int64 = 0
        var archived: Bool = false
        @Relationship(deleteRule: .nullify, inverse: \TransactionRecord.payee)
        var transactions: [TransactionRecord]?

        init() {}
    }

    @Model final class CategoryRecord {
        var uuid: UUID = UUID()
        var name: String = ""
        var emoji: String = "TAG"
        var colorHex: String = "#9E9E9E"
        var txnTypeRaw: String = "EXPENSE"
        var sortOrder: Int = 0
        var isDefault: Bool = false
        var archived: Bool = false
        @Relationship(deleteRule: .nullify, inverse: \TransactionRecord.category)
        var transactions: [TransactionRecord]?
        @Relationship(deleteRule: .nullify, inverse: \BudgetRecord.category)
        var budgets: [BudgetRecord]?

        init() {}
    }

    @Model final class AccountRecord {
        var uuid: UUID = UUID()
        var name: String = ""
        var typeRaw: String = "CASH"
        var colorHex: String = "#9E9E9E"
        var emoji: String = ""
        var sortOrder: Int = 0
        var archived: Bool = false
        var openingBalance: Int64 = 0
        @Relationship(deleteRule: .nullify, inverse: \TransactionRecord.account)
        var transactions: [TransactionRecord]?

        init() {}
    }

    @Model final class BudgetRecord {
        var uuid: UUID = UUID()
        /// Nil is the overall budget.
        var category: CategoryRecord?
        var limitAmount: Int64 = 0
        var periodTypeRaw: String = "MONTHLY"
        var startDate: Int64?
        var endDate: Int64?
        var currency: String = "INR"
        var isActive: Bool = true

        init() {}
    }
}

nonisolated enum ZenithMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}

typealias TransactionRecord = SchemaV1.TransactionRecord
typealias PayeeRecord = SchemaV1.PayeeRecord
typealias CategoryRecord = SchemaV1.CategoryRecord
typealias AccountRecord = SchemaV1.AccountRecord
typealias BudgetRecord = SchemaV1.BudgetRecord
