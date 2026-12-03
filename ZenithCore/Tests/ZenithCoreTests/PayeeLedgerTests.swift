import Foundation
import Testing
import ZenithCore

private func item(_ type: TxnType, _ amount: Int64, at: Int64, deleted: Bool = false) -> ZenithCore.Transaction {
    .init(amount: amount, type: type, transactedAt: at, createdAt: at, isDeleted: deleted)
}

/// Port of the Android `PayeeLedgerTest`.
struct PayeeLedgerTests {
    @Test func partialSettlementLeavesTheRemainderOpen() {
        let ledger = PayeeLedger([item(.dueTo, 10_000, at: 100), item(.settlementFrom, 4_000, at: 200)])
        #expect(ledger.net == 6_000)
        #expect(ledger.direction == .owesYou)
        #expect(ledger.oldestOpenAt == 100)
        #expect(ledger.openDueCount == 1)
    }

    @Test func overpaymentFlipsTheDirection() {
        let ledger = PayeeLedger([item(.dueTo, 5_000, at: 100), item(.settlementFrom, 8_000, at: 200)])
        #expect(ledger.net == -3_000)
        #expect(ledger.direction == .youOwe)
        #expect(ledger.oldestOpenAt == 100)
    }

    @Test func settlingToZeroClosesTheBalance() {
        let ledger = PayeeLedger([item(.dueTo, 10_000, at: 100), item(.settlementFrom, 10_000, at: 200)])
        #expect(ledger.direction == .settled)
        #expect(ledger.oldestOpenAt == nil)
        #expect(ledger.openDueCount == 0)
        #expect(ledger.history.map(\.runningBalance) == [10_000, 0])
    }

    @Test func bothDirectionsRunAsOneBalance() {
        let ledger = PayeeLedger([
            item(.dueTo, 10_000, at: 100), item(.dueFrom, 3_000, at: 200),
            item(.settlementFrom, 5_000, at: 300), item(.dueTo, 2_000, at: 400),
        ])
        #expect(ledger.history.map(\.runningBalance) == [10_000, 7_000, 2_000, 4_000])
        #expect(ledger.openDueCount == 3)
    }

    @Test func aReopenedDebtDatesFromTheReopening() {
        let ledger = PayeeLedger([
            item(.dueTo, 1_000, at: 100), item(.settlementFrom, 1_000, at: 200), item(.dueFrom, 500, at: 300),
        ])
        #expect(ledger.net == -500)
        #expect(ledger.oldestOpenAt == 300)
        #expect(ledger.openDueCount == 1)
    }

    @Test func itemsAreReadInTimeOrder() {
        let ledger = PayeeLedger([item(.settlementFrom, 400, at: 200), item(.dueTo, 1_000, at: 100)])
        #expect(ledger.history.map(\.runningBalance) == [1_000, 600])
    }

    @Test(arguments: 0..<8)
    func aDueAndASettlementAtOneInstantKeepTheBalanceOpen(_ attempt: Int) {
        // Random ids each time: the order must not depend on them.
        let ledger = PayeeLedger([
            item(.dueTo, 100, at: 1), item(.settlementFrom, 100, at: 2), item(.dueTo, 50, at: 2),
        ])
        #expect(ledger.oldestOpenAt == 1)
    }

    @Test func deletedRowsAndOtherTypesAreIgnored() {
        let ledger = PayeeLedger([
            item(.dueTo, 1_000, at: 100), item(.dueTo, 9_999, at: 150, deleted: true), item(.expense, 9_999, at: 160),
        ])
        #expect(ledger.net == 1_000)
        #expect(ledger.history.count == 1)
    }

    @Test func reminderOnlyAsksForMoneyComingIn() {
        #expect(PayeeReminder.text(for: "Asha", net: 6_000)
            == "Hi Asha, a quick reminder that ₹60 is still outstanding. Thanks!")
        #expect(PayeeReminder.text(for: "Asha", net: 0) == nil)
        #expect(PayeeReminder.text(for: "Asha", net: -3_000) == nil)
    }

    @Test func sharedSummaryCountsBothSidesAndSortsOldestFirst() {
        let summary = SharedBalances.summarize([
            PayeeBalanceLine(payeeId: UUID(), name: "Asha", net: 6_000, oldestOpenAt: 500),
            PayeeBalanceLine(payeeId: UUID(), name: "Bilal", net: -3_000, oldestOpenAt: 100),
            PayeeBalanceLine(payeeId: UUID(), name: "Chitra", net: 0, oldestOpenAt: nil),
        ])
        #expect(summary.owedToYou == 6_000)
        #expect(summary.youOwe == 3_000)
        #expect(summary.net == 3_000)
        #expect(summary.peopleOwingYou == 1)
        #expect(summary.peopleYouOwe == 1)
        #expect(summary.oldestFirst.map(\.name) == ["Bilal", "Asha"])
    }
}

/// Port of the Android `StatementTest`.
struct StatementTests {
    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func row(_ day: Int64, _ type: TxnType, _ amount: Int64) -> ZenithCore.Transaction {
        .init(amount: amount, type: type, transactedAt: day * 86_400_000, createdAt: day)
    }

    private func statement(_ rows: [ZenithCore.Transaction], notes: [UUID: String] = [:], bold: Bool = false) -> String {
        balanceStatement("Dev", ledger: PayeeLedger(rows), notes: notes, calendar: utc, bold: bold)
    }

    @Test func saysWhoOwesWhom() {
        let due = row(1, .dueTo, 32_000)
        #expect(statement([due], notes: [due.id: " Cab "]) == "Hi Dev,\nYou owe me ₹320.\n\nRecent:\n2 Jan 1970 · You owe ₹320 · Cab")
        #expect(statement([row(1, .dueFrom, 500)]).hasPrefix("Hi Dev,\nI owe you ₹5."))
    }

    @Test func settledAndEmptyHistories() {
        #expect(statement([]) == "Hi Dev,\nWe're all settled.")
        let settled = statement([row(1, .dueTo, 500), row(2, .settlementFrom, 500)])
        #expect(settled.contains("We're all settled."))
        #expect(settled.contains("You paid ₹5"))
    }

    @Test func keepsTheTenNewestAndCountsTheRest() {
        let text = statement((1...12).map { row($0, .dueTo, 100) })
        #expect(text.contains("You owe me ₹12."))
        #expect(text.contains("13 Jan 1970"))
        #expect(!text.split(separator: "\n").contains { $0.hasPrefix("3 Jan 1970") })
        #expect(text.split(separator: "\n").count { $0.contains(" · You owe ") } == 10)
        #expect(text.hasSuffix("(2 earlier not shown)"))
    }

    @Test func boldMarksOnlyTheBalanceAndTheHeading() {
        let due = row(1, .dueTo, 32_000)
        #expect(statement([due], notes: [due.id: "Cab"], bold: true)
            == "Hi Dev,\n*You owe me ₹320.*\n\n*Recent:*\n2 Jan 1970 · You owe ₹320 · Cab")
        #expect(statement([row(1, .dueFrom, 500)], bold: true).hasPrefix("Hi Dev,\n*I owe you ₹5.*\n"))
        #expect(statement([], bold: true) == "Hi Dev,\n*We're all settled.*")
    }
}

/// Port of the Android `NetPositionTest` and the balance rule of `AccountsRoomTest`.
struct NetPositionTests {
    private func shared(_ net: Int64) -> SharedBalanceSummary {
        SharedBalances.summarize([PayeeBalanceLine(payeeId: UUID(), name: "a", net: net, oldestOpenAt: 1)])
    }

    @Test func netIsAccountsPlusFriends() {
        let balances = [10_234_000, 500_000].map { AccountBalance(account: Account(name: "a"), balance: $0) }
        let position = NetPosition(accounts: balances, shared: shared(473_000))
        #expect(position.accountsTotal == 10_734_000)
        #expect(position.accountCount == 2)
        #expect(position.net == 11_207_000)
    }

    @Test(arguments: [
        (10_234_000, 4, 473_000, "₹1,02,340 in 4 accounts + ₹4,730 from friends"),
        (100_000, 1, -42_000, "₹1,000 in 1 account − ₹420 owed to friends"),
        (50_000, 2, 0, "₹500 in 2 accounts, friends settled"),
    ] as [(Int64, Int, Int64, String)])
    func subtitleNamesBothParts(total: Int64, count: Int, friends: Int64, text: String) {
        #expect(NetPosition(accountsTotal: total, accountCount: count, friendsNet: friends).subtitle() == text)
    }

    @Test func balancesAreOpeningPlusCashMovementsOnly() {
        let cash = Account(name: "Cash", sortOrder: 0, openingBalance: 100_000)
        let upi = Account(name: "UPI", sortOrder: 1)
        let gone = Account(name: "Old", isDeleted: true, openingBalance: 9)
        func move(_ type: TxnType, _ amount: Int64, _ account: Account, deleted: Bool = false) -> ZenithCore.Transaction {
            .init(amount: amount, type: type, transactedAt: 1, createdAt: 1, accountId: account.id, isDeleted: deleted)
        }
        let balances = AccountBalance.of([upi, gone, cash], transactions: [
            move(.income, 50_000, cash), move(.expense, 20_000, cash), move(.dueTo, 9_999, cash),
            move(.expense, 7_777, cash, deleted: true), move(.transferOut, 30_000, cash), move(.transferIn, 30_000, upi),
            move(.settlementFrom, 500, upi), move(.settlementTo, 200, upi),
        ])
        #expect(balances.map(\.account.name) == ["Cash", "UPI"])
        #expect(balances.map(\.balance) == [100_000, 30_300])
    }
}
