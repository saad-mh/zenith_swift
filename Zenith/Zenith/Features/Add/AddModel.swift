import Foundation
import Observation
import ZenithCore

/// What the form chooses from.
nonisolated struct AddOptions: Sendable {
    var categories: [ZenithCore.Category] = []
    var payees: [Payee] = []
    var accounts: [Account] = []
    var history: [ZenithCore.Transaction] = []

    /// Categories of the form's kind, the most recently used first. `kept` is offered even if archived.
    func categories(for form: AddForm, kept: UUID?) -> [ZenithCore.Category] {
        guard let type = form.categoryType else { return [] }
        var lastUsed: [UUID: Int64] = [:]
        for row in history {
            guard let id = row.categoryId else { continue }
            lastUsed[id] = max(lastUsed[id] ?? 0, row.transactedAt)
        }
        return categories
            .filter { $0.txnType == type && (!$0.isDeleted || $0.id == kept) }
            .sorted { (-(lastUsed[$0.id] ?? 0), $0.sortOrder) < (-(lastUsed[$1.id] ?? 0), $1.sortOrder) }
    }
}

/// The default category settings, read before handing a save to the store.
nonisolated struct CategoryDefaults: Sendable {
    var expense: CategoryPreference?
    var income: CategoryPreference?

    func preference(for type: TxnType) -> CategoryPreference? { type == .income ? income : expense }
}

/// The date of `day` at the time of day `keep` had. The same day gives `keep` back to the millisecond.
nonisolated func entryTime(on day: Date, keeping keep: Date, calendar: Calendar) -> Int64 {
    let days = calendar.dateComponents(
        [.day], from: calendar.startOfDay(for: keep), to: calendar.startOfDay(for: day)
    ).day ?? 0
    return (calendar.date(byAdding: .day, value: days, to: keep) ?? day).millis
}

nonisolated enum AddError: Error, Equatable {
    /// The edited entry was removed while the sheet was open.
    case entryGone
    case incomplete(String)
}

extension ZenithStore {
    func addOptions() throws -> AddOptions {
        AddOptions(categories: try categories(), payees: try payees(), accounts: try accounts(), history: try transactions())
    }

    /// Writes the form as a new entry, or over `original`. Checks and writes in one step on the store.
    func saveEntry(
        _ typed: AddForm, replacing original: UUID?, defaults: CategoryDefaults, now: Date, calendar: Calendar
    ) throws {
        let old = try original.map { id in
            guard let row = try transaction(id), !row.isDeleted else { throw AddError.entryGone }
            return row
        }
        // An edited row keeps the ids it already had, even if they have since been removed.
        let form = typed.withKnownIds(
            accounts: Set(try accounts().map(\.id) + [old?.accountId].compactMap(\.self)),
            payees: Set(try payees().map(\.id) + [old?.payeeId].compactMap(\.self))
        )
        guard let amount = form.paise, form.problem == nil else { throw AddError.incomplete(form.problem ?? "") }
        let time = entryTime(
            on: form.date, keeping: old.map { Date(millis: $0.transactedAt) } ?? now, calendar: calendar
        )
        let note = form.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if form.kind == .transfer {
            // The form does not offer Transfer when editing: a transfer is two rows.
            guard old == nil, let source = form.accountId, let destination = form.toAccountId else {
                throw UseCaseError.linkedRow
            }
            return try recordTransfer(
                from: source, to: destination, amount: amount, transactedAt: time, now: now.millis, note: note
            )
        }
        var row = old ?? ZenithCore.Transaction(amount: amount, type: form.type, transactedAt: time, createdAt: now.millis)
        row.amount = amount
        row.type = form.type
        row.transactedAt = time
        row.updatedAt = now.millis
        row.categoryId = try category(for: form, kept: old?.categoryId, defaults: defaults)
        row.payeeId = form.needsPayee ? form.payeeId : nil
        row.accountId = form.needsAccount ? form.accountId : nil
        row.note = note.isEmpty ? nil : note
        try update(row)
    }

    /// Writes the expense with a due for each person's share. Returns the shares written.
    func saveSplitEntry(
        _ form: AddForm, defaults: CategoryDefaults, decimalSeparator: String, now: Date, calendar: Calendar
    ) throws -> [Owed] {
        let known = Dictionary(try payees().map { ($0.id, $0.name) }) { first, _ in first }
        // Dropping someone would quietly change everyone else's share.
        guard form.people.allSatisfy({ known[$0] != nil }) else {
            throw AddError.incomplete("Someone in this split has been removed")
        }
        let form = form.withKnownIds(accounts: Set(try accounts().map(\.id)), payees: Set(known.keys))
        if let problem = form.splitProblem(decimalSeparator: decimalSeparator) { throw AddError.incomplete(problem) }
        guard form.type == .expense, let total = form.paise,
              let shares = form.shares(decimalSeparator: decimalSeparator)?.filter({ $0.value > 0 })
        else { throw UseCaseError.sharesDoNotFit }
        try saveSplit(
            total: total, shares: shares,
            transactedAt: entryTime(on: form.date, keeping: now, calendar: calendar), now: now.millis,
            categoryId: try category(for: form, kept: nil, defaults: defaults), accountId: form.accountId,
            note: form.text
        )
        return form.people.compactMap { id in shares[id].map { Owed(name: known[id] ?? "Someone", amount: $0) } }
    }

    /// The picked category if it still fits the type, else the one the user has set as the default.
    private func category(for form: AddForm, kept: UUID?, defaults: CategoryDefaults) throws -> UUID {
        let all = try categories()
        if let type = form.categoryType {
            if let picked = all.first(where: {
                $0.id == form.categoryId && $0.txnType == type && (!$0.isDeleted || $0.id == kept)
            }) {
                return picked.id
            }
            let usable = all.filter { $0.txnType == type && !$0.isDeleted }
            if let preferred = preferredCategory(
                defaults.preference(for: type), categories: usable, history: try transactions()
            ) {
                return preferred
            }
        }
        // Settlements are filed automatically.
        let type = form.categoryType ?? (form.type == .settlementFrom ? .income : .expense)
        guard let fallback = all.first(where: { $0.isDefault && $0.txnType == type && !$0.isDeleted }) else {
            throw UseCaseError.noDefaultCategory
        }
        return fallback.id
    }
}

/// The Add sheet's state, for a new entry, an edit or a repeat.
@Observable
final class AddModel {
    let request: AddRequest
    private(set) var form: AddForm
    private(set) var options = AddOptions()
    /// False until the options, and the row being edited or repeated, are in.
    private(set) var ready = false
    private(set) var draftHint = false
    /// Set while a save runs, and left set once it has gone through.
    private(set) var saving = false
    private var addingPayee = false
    /// The message to share after a split was saved, when the user asked for one.
    private(set) var shareMessage: String?
    /// Why the last load or save did not go through.
    var failure: String?
    /// The category the edited entry already has.
    private(set) var keptCategory: UUID?
    private var original: ZenithCore.Transaction?
    private var started = false
    /// Hands the unsaved entry to whoever keeps it while the sheet is closed; nil means nothing to keep.
    private let keepDraft: (AddForm?) -> Void
    private let hadDraft: Bool

    init(_ request: AddRequest, draft: AddForm?, today: Date = .now, keepDraft: @escaping (AddForm?) -> Void) {
        self.request = request
        // Only a blank new entry reads and writes the draft.
        let blank = request == .new
        hadDraft = blank && draft != nil
        var start = (blank ? draft : nil) ?? AddForm(date: today)
        if !start.datePicked { start.date = today }
        form = start
        self.keepDraft = blank ? keepDraft : { _ in }
    }

    var isEdit: Bool { if case .edit = request { true } else { false } }

    var kinds: [AddKind] { isEdit ? AddKind.allCases.filter { $0 != .transfer } : AddKind.allCases }

    /// Only a new expense can be split.
    var canSplit: Bool { !isEdit && form.kind == .expense }

    var categories: [ZenithCore.Category] { options.categories(for: form, kept: keptCategory) }

    /// The category the entry will be saved under: the picked one if it fits, else the default.
    func shownCategory(_ preferences: AppPreferences) -> UUID? {
        let offered = categories
        if offered.contains(where: { $0.id == form.categoryId }) { return form.categoryId }
        return preferredCategory(
            form.categoryType.flatMap { Self.categoryDefaults(preferences).preference(for: $0) },
            categories: offered.filter { !$0.isDeleted }, history: options.history
        )
    }

    /// Loads once for the sheet, and again after each write for the lists to choose from.
    func load(from store: ZenithStore, preferences: AppPreferences) async {
        do {
            options = try await store.addOptions()
            guard !started else { return }
            switch request {
            case .new:
                if !hadDraft {
                    form.accountId = preferences.defaultAccountID
                    form.splitMode = preferences.defaultSplitMode
                }
                draftHint = showDraftHint(timesOpened: preferences.addSheetOpens)
                preferences.countAddSheetOpen()
            case .edit(let id), .repeating(let id):
                guard let row = try await store.transaction(id), !row.isDeleted else { throw AddError.entryGone }
                fill(from: row)
                if !isEdit { form.splitMode = preferences.defaultSplitMode }
            }
            // An edit keeps what the row names; anything new can only use what is still there.
            let sharing = form.people.count
            if !isEdit { dropUnknownIds() }
            started = true
            ready = true
            // Everyone else's share changes with one person gone, so say so.
            if form.people.count < sharing { failure = "Someone in your draft split has been removed." }
        } catch {
            failure = error as? AddError == .entryGone ? Self.words(error) : "Couldn't load. Try again."
        }
    }

    private func dropUnknownIds() {
        form = form.withKnownIds(
            accounts: Set(options.accounts.map(\.id) + [original?.accountId].compactMap(\.self)),
            payees: Set(options.payees.map(\.id) + [original?.payeeId].compactMap(\.self))
        )
    }

    private func fill(from row: ZenithCore.Transaction) {
        // A repeat keeps no link to the old row: it is saved as a new one, dated today.
        if isEdit {
            original = row
            keptCategory = row.categoryId
        }
        form = AddForm(
            date: isEdit ? Date(millis: row.transactedAt) : form.date, type: row.type,
            amount: MoneyFormatter.plain(row.amount), categoryId: row.categoryId, accountId: row.accountId,
            payeeId: row.payeeId, text: row.note ?? "", categoryPicked: true
        )
    }

    func change(_ transform: (inout AddForm) -> Void) {
        // Nothing moves while a save is running, or after it: the sheet is on its way out.
        guard !saving else { return }
        transform(&form)
        keepDraft(form.isBlank ? nil : form)
    }

    func setText(_ text: String, preferences: AppPreferences) {
        change { form in
            form.text = text
            guard preferences.fillCategoryFromPayee, !form.categoryPicked else { return }
            let allowed = Set(options.categories(for: form, kept: keptCategory).map(\.id))
            // Nil too: an earlier suggestion goes when the text stops matching.
            form.categoryId = suggestCategory(text, history: options.history, allowed: allowed)
        }
    }

    /// Creates a person, then lets `pick` put them into the form.
    func addPayee(
        _ name: String, to store: ZenithStore,
        pick: (inout AddForm, UUID) -> Void = { $0.payeeId = $1 }
    ) async -> Bool {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, !addingPayee else { return false }
        addingPayee = true
        defer { addingPayee = false }
        let payee = Payee(name: clean, createdAt: Date.now.millis)
        do {
            try await store.save(payee)
            options = try await store.addOptions()
        } catch {
            failure = "Couldn't add \(clean)."
            return false
        }
        change { pick(&$0, payee.id) }
        return true
    }

    /// True once the split is written. `shareMessage` is then set if one was asked for.
    func saveSplit(
        to store: ZenithStore, preferences: AppPreferences,
        decimalSeparator: String = Locale.current.decimalSeparator ?? ".", now: Date = .now
    ) async -> Bool {
        guard ready, !saving, canSplit, form.splitProblem(decimalSeparator: decimalSeparator) == nil else {
            return false
        }
        saving = true
        let typed = form
        do {
            let owed = try await store.saveSplitEntry(
                typed, defaults: Self.categoryDefaults(preferences), decimalSeparator: decimalSeparator,
                now: now, calendar: .zenith
            )
            keepDraft(nil)
            if typed.sendRequest, let total = typed.paise {
                let note = typed.text.trimmingCharacters(in: .whitespacesAndNewlines)
                let grouping = preferences.numberFormat
                shareMessage = paymentRequest(
                    owed, about: note.isEmpty ? "an expense of \(MoneyFormatter.format(total, grouping: grouping).text)" : note,
                    upiId: preferences.upiID, payeeName: preferences.profileName, grouping: grouping
                )
            }
            return true
        } catch {
            await recover(from: error, store: store)
            return false
        }
    }

    private func recover(from error: Error, store: ZenithStore) async {
        failure = Self.words(error)
        // Whatever was chosen may be gone: show the form as it now stands.
        if let fresh = try? await store.addOptions() {
            options = fresh
            dropUnknownIds()
        }
        saving = false
    }

    private static func categoryDefaults(_ preferences: AppPreferences) -> CategoryDefaults {
        CategoryDefaults(expense: preferences.defaultExpenseCategory, income: preferences.defaultIncomeCategory)
    }

    /// True once the entry is written, so the sheet can close.
    func save(to store: ZenithStore, preferences: AppPreferences, now: Date = .now) async -> Bool {
        guard ready, !saving, form.problem == nil else { return false }
        saving = true
        do {
            try await store.saveEntry(
                form, replacing: original?.id,
                defaults: Self.categoryDefaults(preferences),
                now: now, calendar: .zenith
            )
            keepDraft(nil)
            return true
        } catch {
            await recover(from: error, store: store)
            return false
        }
    }

    private static func words(_ error: Error) -> String {
        switch error {
        case AddError.entryGone: "This entry has been removed."
        case AddError.incomplete(let problem): problem
        case UseCaseError.sharesDoNotFit: "This is part of a split: the shares have to fit inside the expense."
        case UseCaseError.linkedRow: "This is part of a split, so its type and date stay as they are."
        default: "Couldn't save. Try again."
        }
    }
}
