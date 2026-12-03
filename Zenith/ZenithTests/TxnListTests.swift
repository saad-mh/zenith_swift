import Foundation
import Testing
import ZenithCore
@testable import Zenith

private let kolkata: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Asia/Kolkata")!
    return calendar
}()

private func at(_ month: Int, _ date: Int) -> Int64 {
    kolkata.date(from: DateComponents(year: 2026, month: month, day: date, hour: 12))!.millis
}

/// Port of TxnListStateTest, plus the other filters and delete.
@MainActor
struct TxnListTests {
    private let asha = UUID()
    private let cash = UUID()
    private let food = UUID()
    private let period = MonthPeriod.containing(Date(millis: at(10, 20)), calendar: kolkata)

    private func txn(
        _ type: TxnType, _ amount: Int64, _ time: Int64, created: Int64? = nil, payee: UUID? = nil,
        account: UUID? = nil, category: UUID? = nil
    ) -> ZenithCore.Transaction {
        ZenithCore.Transaction(
            amount: amount, type: type, transactedAt: time, createdAt: created ?? amount, categoryId: category,
            payeeId: payee, accountId: account
        )
    }

    private func sample() -> (rows: [ZenithCore.Transaction], items: [TxnItem]) {
        let rows = [
            txn(.expense, 100, at(10, 5), created: 9, account: cash, category: food),
            txn(.dueTo, 40, at(10, 5), created: 9, payee: asha),
            txn(.settlementFrom, 41, at(10, 4), payee: asha),
            txn(.expense, 10, at(9, 30)),
        ]
        return (rows, TxnItems.of(rows, names: TxnNames()))
    }

    private func days(_ query: TxnQuery, matches: Set<UUID>? = nil) -> [TxnDay] {
        TxnDay.grouping(sample().items, period: period, query: query, matches: matches, calendar: kolkata)
    }

    @Test func groupsTheMonthByDayWithSpendingTotals() {
        let days = days(TxnQuery())

        #expect(days.map { kolkata.component(.day, from: $0.date) } == [5, 4])
        #expect(days.map(\.total) == [-100, nil])
    }

    @Test func totalsMatchTheMonthSummaryAndLeaveOutDebts() {
        let all = TxnTotals(days(TxnQuery()))
        #expect(all.spent == 100 && all.income == 0)
        #expect(all.spent == SpendAnalytics.summarize(sample().rows, period: period).expense)
        let settlements = TxnTotals(days(TxnQuery(filter: .settlements)))
        #expect(settlements.spent == 0 && settlements.income == 0)
    }

    @Test func theyOweFindsASplitByItsShare() {
        #expect(days(TxnQuery(filter: .owesYou)).flatMap(\.items).map(\.txn.amount) == [100])
    }

    @Test func categoryAndAccountNarrowToo() {
        let (rows, items) = sample()
        func shown(_ query: TxnQuery) -> [Int64] {
            TxnDay.grouping(items, period: period, query: query, matches: nil, calendar: kolkata)
                .flatMap(\.items).map(\.txn.amount)
        }
        #expect(shown(TxnQuery(categoryID: rows[0].categoryId)) == [100])
        #expect(shown(TxnQuery(accountID: rows[0].accountId)) == [100])
        #expect(shown(TxnQuery(accountID: UUID())) == [])
    }

    @Test func searchStaysInTheMonthUntilAskedForAll() {
        let (_, items) = sample()
        // The share and last month's expense.
        let found: Set<UUID> = [items[0].shares[0].id, items[2].id]
        func count(_ query: TxnQuery) -> Int {
            TxnDay.grouping(items, period: period, query: query, matches: found, calendar: kolkata).count
        }
        #expect(count(TxnQuery(search: "x")) == 1)
        #expect(count(TxnQuery(search: "x", allMonths: true)) == 2)
    }

    @Test func clearingTheSearchEndsAllMonthsAndKeepsTheMonth() {
        let model = TxnListModel()
        model.query = TxnQuery(monthsBack: 2, filter: .income, search: "a", allMonths: true)
        model.query.search = " "

        #expect(!model.query.allMonths)
        #expect(model.query.cleared == TxnQuery(monthsBack: 2))
    }

    @Test func deletingASplitRemovesItsDuesAndSplitsAreNotEditable() async throws {
        let store = try await seededStore()
        let friend = Payee(name: "Asha")
        try await store.save(friend)
        try await store.saveSplit(total: 900, shares: [friend.id: 300], transactedAt: at(10, 5), now: 1, categoryId: nil)

        let state = try await store.txnList(
            TxnQuery(search: "asha"), monthStartDay: 1, today: Date(millis: at(10, 6)), calendar: kolkata,
            grouping: .indian
        )
        let item = try #require(state.days.first?.items.first)
        #expect(!item.canEdit)

        #expect(await TxnListModel().delete(item.id, from: store))

        #expect(try await store.transactions().isEmpty)
    }
}
