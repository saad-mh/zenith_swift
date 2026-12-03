#if DEBUG
import Foundation
import SwiftData
import ZenithCore

/// A small made-up history around today, for UI tests and screenshots.
enum SampleData {
    static func insert(into context: ModelContext, now: Date = .now, calendar: Calendar = .zenith) throws {
        let food = DefaultCategories.all[2]
        let transport = DefaultCategories.all[3]
        let salary = DefaultCategories.all[6]
        func category(_ value: ZenithCore.Category) throws -> CategoryRecord? {
            let id = value.id
            return try context.fetch(FetchDescriptor(predicate: CategoryRecord.matching(id))).first
        }

        let cash = AccountRecord()
        context.insert(cash)
        cash.apply(Account(name: "Cash", openingBalance: 500_000))
        let asha = PayeeRecord()
        context.insert(asha)
        asha.apply(Payee(name: "Asha", createdAt: now.millis))

        func add(
            _ amount: Int64, _ type: TxnType, daysAgo: Int, _ value: ZenithCore.Category, _ note: String,
            payee: PayeeRecord? = nil, account: AccountRecord? = nil, createdAt: Int64? = nil
        ) throws {
            let at = calendar.date(byAdding: .day, value: -daysAgo, to: now)!.millis
            let record = TransactionRecord()
            context.insert(record)
            record.apply(
                ZenithCore.Transaction(
                    amount: amount, type: type, transactedAt: at, createdAt: createdAt ?? at, note: note
                ),
                category: try category(value), payee: payee, account: account
            )
        }

        try add(8_000_000, .income, daysAgo: 6, salary, "Salary", account: cash)
        try add(42_000, .expense, daysAgo: 0, food, "Third Wave Coffee", account: cash)
        try add(120_000, .expense, daysAgo: 1, food, "Dinner", account: cash, createdAt: 1)
        try add(60_000, .dueTo, daysAgo: 1, food, "Dinner", payee: asha, createdAt: 1)
        try add(18_000, .expense, daysAgo: 2, transport, "Metro card", account: cash)
        try add(95_000, .expense, daysAgo: 35, food, "Groceries", account: cash)
        try context.save()
    }
}
#endif
