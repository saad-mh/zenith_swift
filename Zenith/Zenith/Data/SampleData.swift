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
            var date = calendar.date(byAdding: .day, value: -daysAgo, to: now)!
            // The last week's entries stay in this month even in its first days, so lists open on them.
            if daysAgo <= 6 {
                let start = MonthPeriod.containing(now, calendar: calendar).startDate
                date = max(date, start.addingTimeInterval(Double(6 - daysAgo) * 60))
            }
            let at = date.millis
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
        try add(260_000, .expense, daysAgo: 20, DefaultCategories.all[4], "Electricity", account: cash)
        try add(140_000, .expense, daysAgo: 64, transport, "Train", account: cash)
        let period = MonthPeriod.containing(now, calendar: calendar)
        for (value, limit) in [(nil, 2_000_000), (food, 150_000)] as [(ZenithCore.Category?, Int64)] {
            let budget = BudgetRecord()
            context.insert(budget)
            budget.apply(
                Budget(limitAmount: limit, startDate: period.startMillis, endDate: period.endMillis),
                category: try value.flatMap { try category($0) }
            )
        }
        try context.save()
    }
}
#endif
