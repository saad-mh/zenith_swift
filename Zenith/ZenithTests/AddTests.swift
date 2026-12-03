import Foundation
import Testing
import ZenithCore
@testable import Zenith

private let today = Calendar.zenith.date(from: DateComponents(year: 2026, month: 10, day: 20, hour: 15))!

private func day(_ number: Int) -> Date {
    Calendar.zenith.date(from: DateComponents(year: 2026, month: 10, day: number, hour: 9))!
}

/// Ports of AddFormTest and AddSheetTest (keypad and category preference are tested in ZenithCore).
struct AddFormTests {
    private let form = AddForm(date: today)

    private func with(_ change: (inout AddForm) -> Void) -> AddForm {
        var next = form
        change(&next)
        return next
    }

    @Test func saysWhatStopsASave() {
        #expect(form.problem == "Enter an amount")
        #expect(with { $0.amount = "10" }.problem == nil)
        #expect(with { $0.amount = "10"; $0.type = .dueTo }.problem == "Choose a person")
        let account = UUID()
        let transfer = with { $0.amount = "10"; $0.type = .transferOut; $0.accountId = account }
        #expect(transfer.problem == "Choose both accounts")
        var same = transfer
        same.toAccountId = account
        #expect(same.problem == "Choose two different accounts")
    }

    @Test func dropsIdsThatNoLongerExist() {
        let known = UUID()
        let stale = with { $0.accountId = UUID(); $0.toAccountId = known; $0.payeeId = UUID() }
        let checked = stale.withKnownIds(accounts: [known], payees: [])
        #expect(checked.accountId == nil && checked.payeeId == nil && checked.toAccountId == known)
    }

    @Test func suggestsTheLatestCategoryForAMerchant() {
        let (one, two, three) = (UUID(), UUID(), UUID())
        func row(_ note: String, _ category: UUID, _ time: Int64) -> ZenithCore.Transaction {
            ZenithCore.Transaction(
                amount: 1, type: .expense, transactedAt: time, createdAt: time, categoryId: category, note: note
            )
        }
        let history = [row("Third Wave", one, 10), row("third wave coffee", two, 20), row("Metro", three, 30)]
        #expect(suggestCategory("Thi", history: history, allowed: [one, two, three]) == two)
        #expect(suggestCategory("Th", history: history, allowed: [one, two, three]) == nil)
        #expect(suggestCategory("Wave", history: history, allowed: [one, two, three]) == nil)
        #expect(suggestCategory("Metro", history: history, allowed: [one]) == nil)
    }

    @Test func draftHintShowsFiveTimesThenRarely() {
        #expect((0...45).filter { showDraftHint(timesOpened: $0) } == [0, 1, 2, 3, 4, 20, 40])
    }

    @Test func keepsTheTimeOfDayWhenTheDateMoves() {
        let kept = Date(millis: today.millis + 123)
        #expect(entryTime(on: day(20), keeping: kept, calendar: .zenith) == kept.millis)
        let moved = entryTime(on: day(18), keeping: kept, calendar: .zenith)
        #expect(moved == kept.millis - 2 * 86_400_000)
    }
}

struct SplitFormTests {
    private let asha = UUID()
    private let ravi = UUID()

    private func form(_ mode: SplitMode, _ amount: String = "100") -> AddForm {
        var form = AddForm(date: today)
        form.amount = amount
        form.people = [asha, ravi]
        form.splitMode = mode
        return form
    }

    private func shares(_ form: AddForm) -> [UUID: Int64]? { form.shares(decimalSeparator: ".") }
    private func problem(_ form: AddForm) -> String? { form.splitProblem(decimalSeparator: ".") }

    @Test func equalSharesLeaveOddPaiseWithTheUser() {
        #expect(shares(form(.equal)) == [asha: 3333, ravi: 3333])
        #expect(problem(form(.equal)) == nil)
        #expect(problem(form(.equal, "0.02")) == "Nobody owes anything yet")
        var alone = form(.equal)
        alone.people = []
        #expect(problem(alone) == "Choose who shares this")
    }

    @Test func customFiguresMustFitAndBeReadable() {
        var split = form(.custom)
        split.custom = [asha: "60", ravi: "40"]
        #expect(shares(split) == [asha: 6000, ravi: 4000] && problem(split) == nil)
        split.custom[ravi] = "40.01"
        #expect(problem(split) == "These add up to more than the total")
        split.custom[ravi] = "4o"
        #expect(problem(split) == "Check the amounts")
        split.custom[ravi] = "0"
        #expect(problem(split) == nil)
        split.custom[ravi] = ".."
        #expect(problem(split) == "Check the amounts")
        split.custom = [asha: "60,5"]
        #expect(split.shares(decimalSeparator: ",")?[asha] == 6050)
    }

    @Test func itemsShareTheirAmountAndTheRestIsShared() {
        var split = form(.byItems)
        split.items = [DraftItem(amount: "40", includesYou: false, others: [asha])]
        #expect(shares(split) == [asha: 6000, ravi: 2000] && problem(split) == nil)
        split.items = [DraftItem(amount: "1.01", includesYou: false, others: [ravi, asha])]
        #expect(shares(split)?[ravi] == (shares(split)?[asha] ?? 0) + 1)
        split.items.append(DraftItem(amount: "1", includesYou: false))
        #expect(problem(split) == "Choose who shares item 2")
    }
}

@MainActor
struct AddModelTests {
    private let preferences: AppPreferences
    private let cash = Account(name: "Cash")
    private let bank = Account(name: "Bank", type: .bankTransfer, sortOrder: 1)

    init() {
        let suite = "add-tests-\(UUID().uuidString)"
        preferences = AppPreferences(defaults: UserDefaults(suiteName: suite)!)
        UserDefaults.standard.removePersistentDomain(forName: suite)
    }

    private final class Drafts { var kept: AddForm? }

    private func store() async throws -> ZenithStore {
        let store = try await seededStore()
        try await store.save(cash)
        try await store.save(bank)
        return store
    }

    private func open(_ request: AddRequest, in store: ZenithStore, drafts: Drafts = Drafts()) async -> AddModel {
        let model = AddModel(request, draft: drafts.kept, today: today) { drafts.kept = $0 }
        await model.load(from: store, preferences: preferences)
        return model
    }

    private func save(_ model: AddModel, to store: ZenithStore) async -> Bool {
        await model.save(to: store, preferences: preferences, now: today)
    }

    @Test func savesANewExpenseWithTheDefaults() async throws {
        let store = try await store()
        preferences.defaultAccountID = cash.id
        let drafts = Drafts()
        let model = await open(.new, in: store, drafts: drafts)
        model.change { $0.amount = "120+45.50-10" }
        model.setText("  Lunch ", preferences: preferences)
        #expect(drafts.kept != nil)
        #expect(await save(model, to: store))
        #expect(drafts.kept == nil)
        let row = try #require(try await store.transactions().first)
        #expect(row.amount == 15_550 && row.type == .expense && row.accountId == cash.id && row.note == "Lunch")
        #expect(row.categoryId == DefaultCategories.uncategorizedExpense)
        #expect(row.transactedAt == today.millis && row.createdAt == today.millis)
    }

    @Test func savesIncomeDuesAndSettlements() async throws {
        let store = try await store()
        let model = await open(.new, in: store)
        model.change { $0.choose(.income); $0.amount = "5"; $0.accountId = bank.id }
        #expect(await save(model, to: store))

        let due = await open(.new, in: store)
        due.change { $0.choose(.owed); $0.type = .dueFrom; $0.amount = "6"; $0.accountId = bank.id }
        #expect(!(await save(due, to: store)))
        #expect(await due.addPayee(" Asha ", to: store))
        #expect(await save(due, to: store))

        let paid = await open(.new, in: store)
        paid.change { $0.choose(.paid); $0.type = .settlementFrom; $0.amount = "7"; $0.payeeId = due.form.payeeId }
        #expect(await save(paid, to: store))

        let rows = Dictionary(uniqueKeysWithValues: try await store.transactions().map { ($0.amount, $0) })
        #expect(rows[500]?.type == .income && rows[500]?.categoryId == DefaultCategories.uncategorizedIncome)
        // A due moves no money, so no account is written.
        #expect(rows[600]?.type == .dueFrom && rows[600]?.accountId == nil && rows[600]?.payeeId != nil)
        #expect(rows[700]?.categoryId == DefaultCategories.uncategorizedIncome && rows[700]?.payeeId == rows[600]?.payeeId)
        #expect(try await store.payees().map(\.name) == ["Asha"])
    }

    @Test func savesATransferAsTwoRows() async throws {
        let store = try await store()
        let model = await open(.new, in: store)
        model.change { $0.choose(.transfer); $0.amount = "100"; $0.accountId = cash.id; $0.toAccountId = bank.id }
        #expect(await save(model, to: store))
        let rows = try await store.transactions()
        #expect(Set(rows.map(\.type)) == [.transferOut, .transferIn])
        #expect(rows.first { $0.type == .transferOut }?.accountId == cash.id)
    }

    @Test func editingKeepsTheRowAndLeavesTheDraftAlone() async throws {
        let store = try await store()
        let old = ZenithCore.Transaction(
            amount: 100, type: .expense, transactedAt: day(18).millis, createdAt: 5,
            categoryId: DefaultCategories.uncategorizedExpense, note: "Tea", receiptUri: "receipt"
        )
        try await store.save([old])
        let drafts = Drafts()
        drafts.kept = AddForm(date: today, amount: "9")
        let model = await open(.edit(old.id), in: store, drafts: drafts)
        #expect(model.form.amount == "1" && model.form.text == "Tea" && !model.kinds.contains(.transfer))
        model.change { $0.amount = "2" }
        #expect(await save(model, to: store))
        let rows = try await store.transactions()
        #expect(rows.count == 1 && rows[0].id == old.id && rows[0].amount == 200)
        #expect(rows[0].transactedAt == old.transactedAt && rows[0].createdAt == 5 && rows[0].receiptUri == "receipt")
        #expect(drafts.kept?.amount == "9")
    }

    @Test func repeatingCopiesAsANewEntryDatedToday() async throws {
        let store = try await store()
        let old = ZenithCore.Transaction(
            amount: 12_050, type: .expense, transactedAt: day(2).millis, createdAt: 5, accountId: cash.id
        )
        try await store.save([old])
        let model = await open(.repeating(old.id), in: store)
        #expect(model.form.amount == "120.50")
        #expect(await save(model, to: store))
        let rows = try await store.transactions()
        #expect(rows.count == 2)
        let copy = try #require(rows.first { $0.id != old.id })
        #expect(copy.transactedAt == today.millis && copy.accountId == cash.id)
    }

    @Test func saysSoWhenTheEditedEntryIsGone() async throws {
        let store = try await store()
        let model = await open(.edit(UUID()), in: store)
        #expect(!model.ready && model.failure == "This entry has been removed.")
        #expect(!(await save(model, to: store)))
    }

    @Test func refusesASplitEditThatBreaksTheShares() async throws {
        let store = try await store()
        let asha = Payee(name: "Asha")
        try await store.save(asha)
        try await store.saveSplit(
            total: 1000, shares: [asha.id: 600], transactedAt: day(18).millis, now: day(18).millis, categoryId: nil
        )
        let expense = try #require(try await store.transactions().first { $0.type == .expense })
        let model = await open(.edit(expense.id), in: store)
        model.change { $0.amount = "5" }
        #expect(!(await save(model, to: store)))
        #expect(model.failure?.contains("split") == true)
        #expect(try await store.transaction(expense.id)?.amount == 1000)
    }

    @Test func aRemovedPersonStopsTheSave() async throws {
        let store = try await store()
        let model = await open(.new, in: store)
        model.change { $0.choose(.owed); $0.amount = "5" }
        #expect(await model.addPayee("Ravi", to: store))
        try await store.archivePayee(try #require(model.form.payeeId))
        #expect(!(await save(model, to: store)))
        #expect(model.form.payeeId == nil && model.failure == "Choose a person")
        #expect(try await store.transactions().isEmpty)
    }

    @Test func fillsTheCategoryFromTheMerchantUnlessPicked() async throws {
        let store = try await store()
        let food = DefaultCategories.all[2].id
        try await store.save([
            ZenithCore.Transaction(
                amount: 1, type: .expense, transactedAt: 1, createdAt: 1, categoryId: food, note: "Third Wave"
            )
        ])
        let model = await open(.new, in: store)
        model.setText("Thi", preferences: preferences)
        #expect(model.form.categoryId == food)
        model.change { $0.categoryId = DefaultCategories.uncategorizedExpense; $0.categoryPicked = true }
        model.setText("Third", preferences: preferences)
        #expect(model.form.categoryId == DefaultCategories.uncategorizedExpense)
        let cleared = await open(.new, in: store)
        cleared.setText("Thi", preferences: preferences)
        cleared.setText("Thief", preferences: preferences)
        #expect(cleared.form.categoryId == nil)
        preferences.fillCategoryFromPayee = false
        let off = await open(.new, in: store)
        off.setText("Thi", preferences: preferences)
        #expect(off.form.categoryId == nil)
    }

    @Test func onlyAPickedDateStaysWithADraft() async throws {
        let store = try await store()
        let drafts = Drafts()
        let first = await open(.new, in: store, drafts: drafts)
        first.change { $0.choose(.income) }
        #expect(drafts.kept == nil)
        first.change { $0.amount = "1"; $0.date = day(2) }
        #expect(AddModel(.new, draft: drafts.kept, today: today) { _ in }.form.date == today)
        first.change { $0.datePicked = true }
        #expect(AddModel(.new, draft: drafts.kept, today: today) { _ in }.form.date == day(2))
    }

    @Test func aSavedEntryCannotBeSavedAgain() async throws {
        let store = try await store()
        let drafts = Drafts()
        let model = await open(.new, in: store, drafts: drafts)
        model.change { $0.amount = "1" }
        #expect(await save(model, to: store))
        model.change { $0.amount = "2" }
        #expect(!(await save(model, to: store)))
        #expect(drafts.kept == nil)
        #expect(try await store.transactions().count == 1)
    }

    @Test func aRepeatDropsWhatHasBeenRemoved() async throws {
        let store = try await store()
        let old = ZenithCore.Transaction(
            amount: 100, type: .expense, transactedAt: day(2).millis, createdAt: 5, accountId: cash.id
        )
        try await store.save([old])
        try await store.archiveAccount(cash.id)
        #expect(await open(.repeating(old.id), in: store).form.accountId == nil)
        #expect(await open(.edit(old.id), in: store).form.accountId == cash.id)
    }

    @Test func savesASplitWithItsRequest() async throws {
        let store = try await store()
        preferences.defaultSplitMode = .custom
        preferences.upiID = "me@upi"
        let drafts = Drafts()
        let model = await open(.new, in: store, drafts: drafts)
        #expect(model.form.splitMode == .custom)
        model.change { $0.amount = "10"; $0.accountId = cash.id; $0.text = "Pizza"; $0.sendRequest = true }
        #expect(await model.addPayee("Asha", to: store) { $0.people.append($1) })
        let asha = try #require(model.form.people.first)
        model.change { $0.custom[asha] = "4" }
        #expect(await model.saveSplit(to: store, preferences: preferences, decimalSeparator: ".", now: today))
        #expect(drafts.kept == nil)
        let rows = try await store.transactions()
        #expect(rows.count == 2)
        let expense = try #require(rows.first { $0.type == .expense })
        let due = try #require(rows.first { $0.type == .dueTo })
        #expect(expense.amount == 1000 && expense.accountId == cash.id && due.amount == 400 && due.payeeId == asha)
        #expect(due.accountId == nil && due.note == "Pizza" && due.createdAt == expense.createdAt)
        #expect(model.shareMessage?.contains("Your share of Pizza:\nAsha: ₹4") == true)
        #expect(model.shareMessage?.contains("upi://pay?pa=me%40upi") == true)
        #expect(!(await model.saveSplit(to: store, preferences: preferences, decimalSeparator: ".", now: today)))
    }

    @Test func aRemovedPersonStopsTheSplit() async throws {
        let store = try await store()
        let model = await open(.new, in: store)
        model.change { $0.amount = "10" }
        #expect(await model.addPayee("Asha", to: store) { $0.people.append($1) })
        #expect(await model.addPayee("Ravi", to: store) { $0.people.append($1) })
        try await store.archivePayee(model.form.people[0])
        #expect(!(await model.saveSplit(to: store, preferences: preferences, decimalSeparator: ".", now: today)))
        #expect(model.failure == "Someone in this split has been removed" && model.form.people.count == 1)
        #expect(try await store.transactions().isEmpty)
    }

    @Test func aDraftSplitSaysWhenSomeoneIsGone() async throws {
        let store = try await store()
        let drafts = Drafts()
        let first = await open(.new, in: store, drafts: drafts)
        first.change { $0.amount = "9" }
        #expect(await first.addPayee("Asha", to: store) { $0.people.append($1) })
        try await store.archivePayee(first.form.people[0])
        let second = await open(.new, in: store, drafts: drafts)
        #expect(second.ready && second.form.people.isEmpty)
        #expect(second.failure == "Someone in your draft split has been removed.")
    }

    @Test func aDraftComesBackAsItWas() async throws {
        let store = try await store()
        preferences.defaultAccountID = cash.id
        let drafts = Drafts()
        let first = await open(.new, in: store, drafts: drafts)
        first.change { $0.amount = "42"; $0.accountId = nil }
        let second = await open(.new, in: store, drafts: drafts)
        #expect(second.form.amount == "42" && second.form.accountId == nil)
        #expect(preferences.addSheetOpens == 2)
    }
}
