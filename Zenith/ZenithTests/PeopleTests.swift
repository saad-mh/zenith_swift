import Foundation
import Testing
import ZenithCore
@testable import Zenith

private let now = Calendar.zenith.date(from: DateComponents(year: 2026, month: 10, day: 20, hour: 15))!

private func row(_ name: String, _ net: Int64) -> PayeeSummary {
    let payee = Payee(name: name)
    let type: TxnType = net > 0 ? .dueTo : .dueFrom
    let rows = net == 0 ? [] : [
        ZenithCore.Transaction(amount: abs(net), type: type, transactedAt: 1, createdAt: 1, payeeId: payee.id)
    ]
    return PayeeSummary(payee: payee, ledger: PayeeLedger(rows), transactionCount: rows.count, lastInteractionAt: nil)
}

/// Port of PayeeSectionsTest (ledger and statement text are tested in ZenithCore).
struct PayeeSectionsTests {
    private let rows = [row("Dev", 100), row("Kabir", 50), row("Isha", -30), row("Anu", 0)]

    @Test func groupsByDirectionWithSubtotals() {
        let sections = payeeSections(rows, filter: .all, query: "")
        #expect(sections.map(\.title) == ["Owes you", "You owe", "Settled"])
        #expect(sections.map(\.subtotal) == [150, -30, 0])
    }

    @Test func filtersAndSearches() {
        #expect(payeeSections(rows, filter: .youOwe, query: "").map(\.title) == ["You owe"])
        #expect(payeeSections(rows, filter: .all, query: " kab ").flatMap(\.rows).map(\.payee.name) == ["Kabir"])
        #expect(payeeSections(rows, filter: .settled, query: "dev").isEmpty)
    }

    @Test func settlementMovesTheBalanceTowardsZero() {
        #expect(balanceAfter(100, theyPaidYou: true, amount: 80) == 20)
        #expect(balanceAfter(-30, theyPaidYou: false, amount: 30) == 0)
    }

    @Test func wordsAndReminder() {
        #expect(balanceWords("Dev", 15_000) == "Dev owes you ₹150")
        #expect(balanceWords("Dev", -15_000) == "You owe Dev ₹150")
        #expect(balanceWords("Dev", 0) == "All settled with Dev")
        #expect(reminderText("Dev", 15_000) == "Hi Dev, a quick reminder that ₹150 is still outstanding. Thanks!")
        #expect(reminderText("Dev", -1) == nil)
    }
}

@MainActor
struct PayeeStoreTests {
    @Test func addsEditsSettlesAndRemoves() async throws {
        let store = try await seededStore()
        var draft = PayeeDraft()
        draft.name = "  "
        await #expect(throws: UseCaseError.blankName) { try await store.savePayee(draft, replacing: nil, now: now) }
        draft.name = " Asha "
        draft.phone = " 99 "
        try await store.savePayee(draft, replacing: nil, now: now)
        var asha = try #require(try await store.payees().first)
        #expect(asha.name == "Asha" && asha.phone == "99" && asha.upiId == nil)
        asha.avatarUri = "kept"
        try await store.save(asha)
        var edited = PayeeDraft(asha)
        edited.phone = ""
        edited.upiID = "asha@upi"
        try await store.savePayee(edited, replacing: asha.id, now: .now)
        let after = try #require(try await store.payees().first)
        #expect(after.phone == nil && after.upiId == "asha@upi" && after.avatarUri == "kept")
        #expect(after.createdAt == now.millis)

        try await store.save([
            ZenithCore.Transaction(
                amount: 500, type: .dueTo, transactedAt: 1, createdAt: 1, payeeId: asha.id, note: "Cab"
            )
        ])
        await #expect(throws: PeopleError.notSettled) { try await store.removeSettledPayee(asha.id) }

        let model = PayeeModel(asha.id)
        await model.load(from: store)
        #expect(model.detail?.ledger.net == 500 && model.detail?.notes.values.first == "Cab")
        #expect(await model.settle(
            theyPaidYou: true, amount: 200, on: now, accountId: UUID(), note: "", in: store, now: now
        ))
        await model.load(from: store)
        #expect(model.detail?.ledger.net == 300 && model.settlements == 1)
        let paid = try #require(try await store.transactions().first { $0.type == .settlementFrom })
        // An account that is not there is not written.
        #expect(paid.transactedAt == now.millis && paid.accountId == nil && paid.payeeId == asha.id)
        #expect(await model.settle(
            theyPaidYou: true, amount: 300, on: now, accountId: nil, note: "", in: store, now: now
        ))
        #expect(await model.remove(from: store))
        await model.load(from: store)
        #expect(model.gone)
        #expect(!(await model.settle(
            theyPaidYou: true, amount: 1, on: now, accountId: nil, note: "", in: store, now: now
        )))
        #expect(try await store.transactions().count == 3)
    }
}
