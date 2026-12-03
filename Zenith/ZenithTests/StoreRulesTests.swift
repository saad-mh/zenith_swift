import Foundation
import SwiftData
import Testing
import ZenithCore
@testable import Zenith

/// The intent of the Android Room tests: queries, boundaries and the rules between tables.
@MainActor
struct StoreRulesTests {
    private let food = DefaultCategories.all[2].id
    private let transport = DefaultCategories.all[3].id

    private func txn(
        _ amount: Int64, _ type: TxnType = .expense, at: Int64 = 1_000, category: UUID? = nil, payee: UUID? = nil,
        account: UUID? = nil, note: String? = nil, deleted: Bool = false
    ) -> ZenithCore.Transaction {
        ZenithCore.Transaction(
            amount: amount, type: type, transactedAt: at, createdAt: at, categoryId: category ?? food, payeeId: payee,
            accountId: account, note: note, isDeleted: deleted
        )
    }

    @Test func firstRunSeedsTheDefaultsOnce() async throws {
        let store = try await seededStore()
        try await store.seedIfNeeded()

        let categories = try await store.categories()
        #expect(categories == DefaultCategories.all)
        #expect(categories.filter(\.isDefault).map(\.txnType) == [.expense, .income])
        #expect(DefaultCategories.uncategorizedExpense.uuidString == "5A4E5448-0000-4000-8000-000000000001")
    }

    @Test func deleteAllLeavesOnlyTheDefaults() async throws {
        let store = try await seededStore()
        try await store.save(Payee(name: "Asha"))
        try await store.save([txn(5)])
        var renamed = DefaultCategories.all[2]
        renamed.name = "Groceries"
        try await store.save(renamed)

        try await store.resetToDefaults()

        #expect(try await store.snapshot() == Snapshot(categories: DefaultCategories.all))
    }

    @Test func periodQueryIncludesTheStartAndExcludesTheEnd() async throws {
        let store = try await seededStore()
        try await store.save([txn(100, at: 10), txn(200, at: 19), txn(400, at: 20), txn(800, at: 9)])

        #expect(try await store.transactions(from: 10, to: 20).map(\.amount) == [200, 100])
    }

    @Test func deletedRowsAreHiddenFromEveryQueryButKeptInTheSnapshot() async throws {
        let store = try await seededStore()
        let asha = Payee(name: "Asha")
        try await store.save(asha)
        try await store.save([
            txn(100, .dueTo, payee: asha.id, note: "kept"),
            txn(999, .dueTo, payee: asha.id, note: "kept but deleted", deleted: true),
        ])

        #expect(try await store.transactions().count == 1)
        #expect(try await store.transactions(from: 0, to: 2_000).count == 1)
        #expect(try await store.search("kept").count == 1)
        #expect(try await store.history(payee: asha.id).count == 1)
        #expect(try await store.snapshot().transactions.count == 2)
    }

    @Test func deletingATransactionRemovesIt() async throws {
        let store = try await seededStore()
        let one = txn(1)
        try await store.save([one, txn(2)])

        try await store.deleteTransactions([one.id])

        #expect(try await store.snapshot().transactions.map(\.amount) == [2])
    }

    @Test func historyIsAPayeesDuesAndSettlements() async throws {
        let store = try await seededStore()
        let asha = Payee(name: "Asha")
        let ravi = Payee(name: "Ravi")
        try await store.save(asha)
        try await store.save(ravi)
        try await store.save([
            txn(1, .dueTo, at: 1, payee: asha.id), txn(2, .settlementFrom, at: 2, payee: asha.id),
            txn(3, .expense, at: 3, payee: asha.id), txn(4, .dueFrom, at: 4, payee: ravi.id),
        ])

        #expect(try await store.history(payee: asha.id).map(\.amount) == [2, 1])
    }

    @Test func searchMatchesNoteCategoryAndPayeeLiterallyIgnoringCase() async throws {
        let store = try await seededStore()
        let asha = Payee(name: "Asha Rao")
        try await store.save(asha)
        try await store.save([
            txn(100, at: 1, note: "Lunch at Sagar"), txn(200, at: 2, category: transport),
            txn(300, .dueFrom, at: 3, payee: asha.id), txn(400, at: 4, note: "50% off"),
            txn(500, at: 5, note: "500 off"),
        ])

        #expect(try await store.search("sagar").map(\.amount) == [100])
        #expect(try await store.search("TRANSPORT").map(\.amount) == [200])
        #expect(try await store.search("asha").map(\.amount) == [300])
        #expect(try await store.search("50%").map(\.amount) == [400])
        #expect(try await store.search("   ").isEmpty)
    }

    @Test func editingAPayeeCategoryOrAccountKeepsItsTransactions() async throws {
        let store = try await seededStore()
        var asha = Payee(name: "Asha")
        var cash = Account(name: "Cash", openingBalance: 100_000)
        var category = DefaultCategories.all[2]
        try await store.save(asha)
        try await store.save(cash)
        try await store.save([txn(20_000, payee: asha.id, account: cash.id)])

        asha.name = "Asha R"
        cash.name = "Wallet"
        category.name = "Groceries"
        try await store.save(asha)
        try await store.save(cash)
        try await store.save(category)

        let saved = try #require(try await store.transactions().first)
        #expect(saved.payeeId == asha.id)
        #expect(saved.accountId == cash.id)
        #expect(saved.categoryId == category.id)
        #expect(try await store.payees() == [asha])
        #expect(try await store.accounts() == [cash])
        #expect(try await store.categories().count == DefaultCategories.all.count)
    }

    @Test func archivingHidesARowAndKeepsItsLinks() async throws {
        let store = try await seededStore()
        let asha = Payee(name: "Asha")
        let cash = Account(name: "Cash")
        try await store.save(asha)
        try await store.save(cash)
        try await store.save([txn(1, payee: asha.id, account: cash.id)])

        try await store.archivePayee(asha.id)
        try await store.archiveAccount(cash.id)
        try await store.archiveCategory(food)

        #expect(try await store.payees().isEmpty)
        #expect(try await store.accounts().isEmpty)
        #expect(try await store.categories().first { $0.id == food }?.isDeleted == true)
        let saved = try #require(try await store.transactions().first)
        #expect(saved.payeeId == asha.id && saved.accountId == cash.id && saved.categoryId == food)
    }

    @Test func deletingAPayeeOrAccountRowClearsTheReference() throws {
        let container = try ZenithContainer.make(inMemory: true)
        let context = container.mainContext
        let payee = PayeeRecord()
        let account = AccountRecord()
        let record = TransactionRecord()
        context.insert(payee)
        context.insert(account)
        context.insert(record)
        record.payee = payee
        record.account = account
        try context.save()

        context.delete(payee)
        context.delete(account)
        try context.save()

        #expect(record.payee == nil)
        #expect(record.account == nil)
    }

    @Test func mergeMovesEntriesAndKeepsTheTargetsBudget() async throws {
        let store = try await seededStore()
        let coffee = ZenithCore.Category(name: "Coffee")
        let cafes = ZenithCore.Category(name: "Cafes")
        try await store.save(coffee)
        try await store.save(cafes)
        try await store.save([txn(100, category: coffee.id)])
        try await store.save([Budget(categoryId: coffee.id, limitAmount: 10, startDate: 1)])
        try await store.save([Budget(categoryId: cafes.id, limitAmount: 20, startDate: 1)])
        try await store.save([Budget(categoryId: coffee.id, limitAmount: 30, startDate: 2)])

        try await store.mergeCategory(coffee.id, into: cafes.id)

        #expect(try await store.transactions().map(\.categoryId) == [cafes.id])
        #expect(try await store.budgets(startDate: 1).map(\.limitAmount) == [20])
        #expect(try await store.budgets(startDate: 2).map(\.categoryId) == [cafes.id])
        #expect(try await store.categories().first { $0.id == coffee.id }?.isDeleted == true)
    }

    @Test func builtInCategoriesStayAndTypesDoNotMix() async throws {
        let store = try await seededStore()
        let builtIn = DefaultCategories.uncategorizedExpense
        let salary = DefaultCategories.all[6].id

        await #expect(throws: StoreError.builtInCategory(builtIn)) { try await store.archiveCategory(builtIn) }
        await #expect(throws: StoreError.builtInCategory(builtIn)) {
            try await store.mergeCategory(builtIn, into: food)
        }
        await #expect(throws: StoreError.mixedCategoryTypes) { try await store.mergeCategory(food, into: salary) }
        #expect(try await store.categories() == DefaultCategories.all)

        // Merging into a built-in one is fine.
        try await store.mergeCategory(food, into: builtIn)
    }

    @Test func budgetsAreScopedToTheirMonthWithTheOverallOneFirst() async throws {
        let store = try await seededStore()
        let hidden = Budget(categoryId: transport, limitAmount: 3, startDate: 1)
        try await store.save([Budget(categoryId: DefaultCategories.all[4].id, limitAmount: 700, startDate: 1)])
        try await store.save([Budget(categoryId: food, limitAmount: 500, startDate: 1)])
        try await store.save([Budget(limitAmount: 10_000, startDate: 1)])
        try await store.save([Budget(categoryId: food, limitAmount: 2_000, startDate: 2)])
        try await store.save([hidden])

        try await store.deactivateBudget(hidden.id)

        #expect(try await store.budgets(startDate: 1).map(\.categoryId) == [nil, food, DefaultCategories.all[4].id])
        #expect(try await store.budgets(startDate: 2).map(\.limitAmount) == [2_000])
    }

    @Test func balancesCountCashMovementsOnStoredRows() async throws {
        let store = try await seededStore()
        let cash = Account(name: "Cash", sortOrder: 0, openingBalance: 100_000)
        let upi = Account(name: "UPI", type: .upi, sortOrder: 1)
        try await store.save(cash)
        try await store.save(upi)
        try await store.save([
            txn(50_000, .income, account: cash.id), txn(20_000, account: cash.id),
            txn(9_999, .dueTo, account: cash.id), txn(7_777, account: cash.id, deleted: true),
            txn(30_000, .transferOut, account: cash.id), txn(30_000, .transferIn, account: upi.id),
        ])

        let balances = AccountBalance.of(try await store.accounts(), transactions: try await store.transactions())

        #expect(balances.map(\.balance) == [100_000, 30_000])
    }
}
