import Foundation
import Testing
import ZenithCore
@testable import Zenith

private let kolkata: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Asia/Kolkata")!
    return calendar
}()

private func day(_ year: Int, _ month: Int, _ date: Int) -> Date {
    kolkata.date(from: DateComponents(year: year, month: month, day: date, hour: 12))!
}

private let food = DefaultCategories.all[2].id
private let transport = DefaultCategories.all[3].id
private let january = MonthPeriod.containing(day(2026, 1, 10), calendar: kolkata)
private let february = MonthPeriod.containing(day(2026, 2, 10), calendar: kolkata)
private let today = day(2026, 2, 14)

private func txn(
    _ amount: Int64, _ type: TxnType = .expense, at: Int64, category: UUID = food, payee: UUID? = nil
) -> ZenithCore.Transaction {
    ZenithCore.Transaction(amount: amount, type: type, transactedAt: at, createdAt: at, categoryId: category, payeeId: payee)
}

/// Port of BudgetUseCasesTest.
@MainActor
struct BudgetUseCaseTests {
    @Test func saveRejectsPastMonthsAndNonPositiveLimits() async throws {
        let store = try await seededStore()

        await #expect(throws: UseCaseError.pastMonthReadOnly) {
            try await store.saveBudget(january, categoryId: food, limit: 10_000, today: today, calendar: kolkata)
        }
        await #expect(throws: UseCaseError.amountNotPositive) {
            try await store.saveBudget(february, categoryId: food, limit: 0, today: today, calendar: kolkata)
        }
        #expect(try await store.snapshot().budgets.isEmpty)
    }

    @Test func savingTheSameCategoryTwiceUpdatesOneRow() async throws {
        let store = try await seededStore()
        try await store.saveBudget(february, categoryId: food, limit: 50_000, today: today, calendar: kolkata)
        try await store.saveBudget(february, categoryId: food, limit: 80_000, today: today, calendar: kolkata)

        #expect(try await store.snapshot().budgets.map(\.limitAmount) == [80_000])
    }

    @Test func copyFillsAnEmptyMonthFromLastMonthOnly() async throws {
        let store = try await seededStore()
        let then = day(2026, 1, 10)
        try await store.saveBudget(january, categoryId: nil, limit: 2_000_000, today: then, calendar: kolkata)
        try await store.saveBudget(january, categoryId: food, limit: 400_000, today: then, calendar: kolkata)

        #expect(try await store.copyBudgetsFromPreviousMonth(february, today: today, calendar: kolkata) == 2)
        #expect(try await store.copyBudgetsFromPreviousMonth(february, today: today, calendar: kolkata) == 0)
        #expect(try await store.budgets(startDate: february.startMillis).map(\.limitAmount) == [2_000_000, 400_000])
        #expect(try await store.budgets(startDate: january.startMillis).count == 2)
        await #expect(throws: UseCaseError.pastMonthReadOnly) {
            try await store.copyBudgetsFromPreviousMonth(january, today: today, calendar: kolkata)
        }
    }

    @Test func budgetsDoNotCarryOverAndPastMonthsAreClosed() async throws {
        let store = try await seededStore()
        try await store.saveBudget(february, categoryId: nil, limit: 1_000_000, today: today, calendar: kolkata)
        let march = february.next(calendar: kolkata)

        let next = try await store.monthBudgets(march, today: day(2026, 3, 2), calendar: kolkata)
        let open = try await store.monthBudgets(february, today: today, calendar: kolkata)
        let closed = try await store.monthBudgets(february, today: day(2026, 3, 5), calendar: kolkata)

        #expect(next.overall == nil && next.leftToSpend == nil)
        #expect(open.editable)
        #expect(!closed.editable)
    }

    @Test func hiddenBudgetsDropOutOfTheMonth() async throws {
        let store = try await seededStore()
        try await store.saveBudget(february, categoryId: food, limit: 50_000, today: today, calendar: kolkata)
        let id = try #require(try await store.budgets(startDate: february.startMillis).first?.id)

        try await store.hideBudget(id, in: february, today: today, calendar: kolkata)

        #expect(try await store.monthBudgets(february, today: today, calendar: kolkata).categories.isEmpty)
    }

    @Test func suggestionsAverageThreeMonthsPerCategory() async throws {
        let store = try await seededStore()
        try await store.save([
            txn(300_000, at: day(2025, 11, 5).millis), txn(600_000, at: day(2025, 12, 5).millis),
            txn(900_000, at: day(2026, 1, 5).millis),
            txn(4_500, at: day(2026, 1, 6).millis, category: transport),
            // Income and anything in the month itself never count.
            txn(9_900_000, .income, at: day(2026, 1, 7).millis), txn(5_000_000, at: day(2026, 2, 2).millis),
        ])

        let suggestions = try await store.suggestedBudgets(for: february, calendar: kolkata)

        #expect(suggestions == [food: 600_000, transport: 2_000])
    }
}

/// Port of PayeeBalancesRoomTest and PayeeRepoTest, plus the account operations.
@MainActor
struct LedgerUseCaseTests {
    private func storeWithAsha() async throws -> (ZenithStore, Payee) {
        let store = try await seededStore()
        let asha = Payee(name: "Asha")
        try await store.save(asha)
        return (store, asha)
    }

    @Test func settlementsNetAgainstDuesAndOverpaymentFlipsTheSide() async throws {
        let (store, asha) = try await storeWithAsha()
        try await store.save([txn(5_000, .dueTo, at: 100, payee: asha.id)])

        try await store.recordSettlement(payee: asha.id, theyPaidYou: true, amount: 8_000, transactedAt: 200, now: 200)

        let summary = try #require(try await store.payeeSummaries().first)
        #expect(summary.ledger.net == -3_000)
        #expect(summary.transactionCount == 2)
        #expect(summary.lastInteractionAt == 200)
        let settlement = try #require(try await store.transactions().first)
        #expect(settlement.type == .settlementFrom)
        #expect(settlement.categoryId == DefaultCategories.uncategorizedIncome)
    }

    @Test func payingThemReducesWhatYouOweAndFilesUnderTheExpenseDefault() async throws {
        let (store, asha) = try await storeWithAsha()
        try await store.save([txn(2_000, .dueFrom, at: 100, payee: asha.id)])

        try await store.recordSettlement(
            payee: asha.id, theyPaidYou: false, amount: 500, transactedAt: 200, now: 200, note: "  "
        )

        #expect(try await store.payeeSummaries().first?.ledger.net == -1_500)
        let settlement = try #require(try await store.transactions().first)
        #expect(settlement.categoryId == DefaultCategories.uncategorizedExpense)
        #expect(settlement.note == nil)
        await #expect(throws: UseCaseError.amountNotPositive) {
            try await store.recordSettlement(payee: asha.id, theyPaidYou: true, amount: 0, transactedAt: 1, now: 1)
        }
    }

    @Test func sharedBalancesCoverActivePayeesOldestFirst() async throws {
        let (store, asha) = try await storeWithAsha()
        let bilal = Payee(name: "Bilal")
        let gone = Payee(name: "Gone")
        try await store.save(bilal)
        try await store.save(gone)
        try await store.save([
            txn(6_000, .dueTo, at: 100, payee: asha.id), txn(3_000, .dueFrom, at: 50, payee: bilal.id),
            txn(9_000, .dueTo, at: 10, payee: gone.id),
        ])
        try await store.archivePayee(gone.id)

        let summary = try await store.sharedBalances()

        #expect(summary.owedToYou == 6_000)
        #expect(summary.youOwe == 3_000)
        #expect(summary.oldestFirst.map(\.name) == ["Bilal", "Asha"])
        #expect(try await store.transactionNames().payees[gone.id] == nil)
    }

    @Test func transfersMoveMoneyAndNetPositionAddsFriends() async throws {
        let (store, asha) = try await storeWithAsha()
        let cash = Account(name: "Cash", openingBalance: 100_000)
        let upi = Account(name: "UPI", sortOrder: 1)
        try await store.saveAccount(cash)
        try await store.saveAccount(upi)
        try await store.save([txn(5_000, .dueTo, at: 1, payee: asha.id)])

        try await store.recordTransfer(from: cash.id, to: upi.id, amount: 30_000, transactedAt: 2, now: 2)

        #expect(try await store.accountBalances().map(\.balance) == [70_000, 30_000])
        #expect(try await store.netPosition().net == 105_000)
        await #expect(throws: UseCaseError.sameAccount) {
            try await store.recordTransfer(from: cash.id, to: cash.id, amount: 1, transactedAt: 1, now: 1)
        }
        await #expect(throws: UseCaseError.blankName) { try await store.saveAccount(Account(name: "  ")) }
    }

    @Test func aSplitIsSavedEditedAndDeletedAsOne() async throws {
        let (store, asha) = try await storeWithAsha()
        try await store.saveSplit(
            total: 900, shares: [asha.id: 300], transactedAt: 50, now: 60, categoryId: food, note: "Lunch"
        )
        let rows = try await store.transactions()
        let expense = try #require(rows.first { $0.type == .expense })
        let due = try #require(rows.first { $0.type == .dueTo })
        #expect(due.createdAt == expense.createdAt && due.transactedAt == expense.transactedAt)

        var edited = expense
        edited.transactedAt = 70
        edited.note = "Dinner"
        edited.categoryId = transport
        try await store.update(edited)

        let moved = try #require(try await store.transaction(due.id))
        #expect(moved.transactedAt == 70 && moved.note == "Dinner" && moved.categoryId == transport)
        #expect(moved.amount == 300)
        #expect(TxnItems.of(try await store.transactions(), names: TxnNames()).map(\.yourShare) == [600])

        edited.amount = 200
        await #expect(throws: UseCaseError.sharesDoNotFit) { try await store.update(edited) }
        var detached = moved
        detached.transactedAt = 80
        await #expect(throws: UseCaseError.linkedRow) { try await store.update(detached) }

        for amount in [0, -500, 901, Int64.max] {
            var due = moved
            due.amount = amount
            await #expect(throws: UseCaseError.sharesDoNotFit) { try await store.update(due) }
        }
        var nobody = moved
        nobody.payeeId = nil
        await #expect(throws: UseCaseError.linkedRow) { try await store.update(nobody) }
        await #expect(throws: UseCaseError.timesTaken) {
            try await store.saveSplit(total: 9, shares: [asha.id: 1], transactedAt: 70, now: 60, categoryId: nil)
        }

        try await store.delete(expense.id)
        #expect(try await store.transactions().isEmpty)
    }

    @Test func aTransferKeepsBothSidesInStep() async throws {
        let store = try await seededStore()
        let cash = Account(name: "Cash")
        let upi = Account(name: "UPI", sortOrder: 1)
        try await store.save(cash)
        try await store.save(upi)
        try await store.recordTransfer(from: cash.id, to: upi.id, amount: 300, transactedAt: 2, now: 2)
        let out = try #require(try await store.transactions().first { $0.type == .transferOut })

        var changed = out
        changed.amount = 200
        await #expect(throws: UseCaseError.linkedRow) { try await store.update(changed) }
        try await store.delete(out.id)

        #expect(try await store.transactions().isEmpty)
    }

    @Test func aSplitThatDoesNotFitWritesNothing() async throws {
        let (store, asha) = try await storeWithAsha()

        for shares in [[:], [asha.id: 0], [asha.id: 901], [asha.id: .max, UUID(): 1]] as [[UUID: Int64]] {
            await #expect(throws: UseCaseError.sharesDoNotFit) {
                try await store.saveSplit(total: 900, shares: shares, transactedAt: 1, now: 1, categoryId: nil)
            }
        }
        #expect(try await store.transactions().isEmpty)
    }

    @Test func everyWriteIsAnnounced() async throws {
        let store = try await seededStore()
        var changes = await store.changes().makeAsyncIterator()
        await changes.next()

        try await store.save(Payee(name: "Asha"))

        await changes.next()
    }

    @Test func seedingAnEmptyStoreIsAnnounced() async throws {
        let store = ZenithStore(modelContainer: try ZenithContainer.make(inMemory: true))
        var changes = await store.changes().makeAsyncIterator()
        await changes.next()

        try await store.seedIfNeeded()

        await changes.next()
    }

    @Test func anOpenedStoreWritesOffTheMainThread() async throws {
        let store = await ZenithStore.open(try ZenithContainer.make(inMemory: true))

        #expect(await store.runsOnMainThread() == false)
    }
}

extension ZenithStore {
    func runsOnMainThread() -> Bool { Thread.isMainThread }
}
