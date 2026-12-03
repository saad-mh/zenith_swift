import SwiftUI
import ZenithCore

/// Add or edit an entry: the amount on a keypad, the rest one screen further in.
struct AddSheet: View {
    @State private var model: AddModel
    @State private var showingDetails = false
    @State private var showingSplit = false
    @State private var confirmingNoSplit = false
    @State private var keyPresses = 0
    @Environment(Router.self) private var router
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.zenithStore) private var store
    @Environment(\.numberGrouping) private var grouping
    @Environment(\.zenithColors) private var colors
    @Environment(\.dismiss) private var dismiss

    init(request: AddRequest, router: Router) {
        _model = State(
            initialValue: AddModel(request, draft: router.draft) { router.draft = $0 }
        )
    }

    private var form: AddForm { model.form }
    private var canSave: Bool { model.ready && !model.saving && form.problem == nil }

    private var saveLabel: String {
        form.saveLabel + (form.paise.map { " · \(MoneyFormatter.format($0, grouping: grouping).text)" } ?? "")
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: ZenithSpacing.space3) {
                    kindPickers
                    amount
                    choices
                }
                // A choice made before the row is in would be overwritten by it.
                .disabled(!model.ready)
                .padding(ZenithSpacing.space4)
            }
            .background(colors.surface)
            // Pinned, so the keys stay under the thumb however large the text above grows.
            .safeAreaInset(edge: .bottom) {
                NumberPad(saveLabel: saveLabel, canSave: canSave) { key in
                    keyPresses += 1
                    model.change { $0.amount = AmountExpression.typeKey($0.amount, key) }
                } onSave: {
                    save()
                }
                .disabled(!model.ready)
            }
            .navigationTitle(model.request.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
            }
            .navigationDestination(isPresented: $showingDetails) {
                AddDetails(model: model, canSave: canSave, saveLabel: saveLabel, onSave: save, onSaved: finish)
            }
            .navigationDestination(isPresented: $showingSplit) { SplitScreen(model: model, onSaved: finish) }
        }
        .presentationDetents([.large])
        .sensoryFeedback(.impact(weight: .light), trigger: keyPresses) { _, _ in preferences.hapticsEnabled }
        .reloadsFromStore { await model.load(from: $0, preferences: preferences) }
        .alert("Save without splitting?", isPresented: $confirmingNoSplit) {
            Button("Save without splitting", action: write)
            Button("Keep editing", role: .cancel) {}
        } message: {
            Text("You've chosen people to share this with. To save their shares too, use Split with others.")
        }
        .alert(model.failure ?? "", isPresented: failed) {
            // Nothing to show if the entry never loaded.
            Button("OK", role: .cancel) { if !model.ready { dismiss() } }
        }
    }

    private var failed: Binding<Bool> {
        Binding(get: { model.failure != nil }, set: { if !$0 { model.failure = nil } })
    }

    @ViewBuilder private var kindPickers: some View {
        Picker("Type", selection: Binding(get: { form.kind }, set: { kind in model.change { $0.choose(kind) } })) {
            ForEach(model.kinds) { Text($0.rawValue).tag($0) }
        }
        .pickerStyle(.segmented)
        if !form.kind.directions.isEmpty {
            Picker("Direction", selection: Binding(get: { form.type }, set: { type in model.change { $0.type = type } })) {
                ForEach(Array(zip(form.kind.types, form.kind.directions)), id: \.0) { Text($0.1).tag($0.0) }
            }
            .pickerStyle(.segmented)
        }
    }

    private var amount: some View {
        VStack(spacing: ZenithSpacing.space1) {
            let shown = AmountExpression.display(form.amount, grouping: grouping)
            Text("₹ \(shown)")
                .zenithStyle(.display)
                .foregroundStyle(form.amount.isEmpty ? colors.inkMuted : colors.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .accessibilityLabel("\(shown) rupees")
                .accessibilityIdentifier("amount")
            if AmountExpression.isSum(form.amount), let sum = form.paise {
                Text("= \(MoneyFormatter.format(sum, grouping: grouping).text)").zenithStyle(.bodyStrong)
            }
            // Nothing is told off before anything is typed.
            if !form.amount.isEmpty, let problem = form.problem {
                Text(problem).zenithStyle(.caption).foregroundStyle(colors.inkMuted)
            }
            if !form.amount.isEmpty && model.draftHint {
                Text("Closing keeps this as a draft").zenithStyle(.caption).foregroundStyle(colors.inkMuted)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }

    private var choices: some View {
        VStack(spacing: ZenithSpacing.space2) {
            if !model.categories.isEmpty { AddCategoryPicker(model: model) }
            Button {
                showingDetails = true
            } label: {
                HStack {
                    Image(systemName: "square.and.pencil")
                    Text(summary).multilineTextAlignment(.leading)
                    Spacer()
                    Image(systemName: "chevron.right")
                }
                .frame(minHeight: 28)
            }
            .buttonStyle(.bordered)
            .accessibilityLabel("Details: \(summary)")
            .disabled(!model.ready)
            if model.canSplit {
                Button("Split with others", systemImage: "person.2") { showingSplit = true }
                    .disabled(form.paise == nil)
            }
        }
    }

    /// What the details screen holds, in one line.
    private var summary: String {
        // A set id with no name belongs to something removed since.
        let account = { (id: UUID?) in id.map { id in model.options.accounts.first { $0.id == id }?.name ?? "Removed" } }
        var parts = [dayLabel(form.date, today: .now, calendar: .zenith)]
        if form.needsPayee {
            let person = form.payeeId.map { id in model.options.payees.first { $0.id == id }?.name ?? "Removed" }
            parts.append(person ?? "Choose person")
        }
        if form.kind == .transfer {
            parts.append("\(account(form.accountId) ?? "From") → \(account(form.toAccountId) ?? "To")")
        } else if form.needsAccount, let name = account(form.accountId) {
            parts.append(name)
        }
        parts.append(form.text.isEmpty ? "Add note" : form.text)
        return parts.joined(separator: " · ")
    }

    /// A split that has been set up is not dropped without asking.
    private func save() {
        if model.canSplit && !form.people.isEmpty {
            confirmingNoSplit = true
        } else {
            write()
        }
    }

    private func write() {
        guard let store else { return }
        Task {
            guard await model.save(to: store, preferences: preferences) else { return }
            finish()
        }
    }

    /// After a write: closes the sheet, unless a request is waiting to be shared.
    private func finish() {
        // The shell gives the haptic: this view may be on its way out.
        router.saves += 1
        AccessibilityNotification.Announcement("Saved").post()
        if model.shareMessage == nil { router.addRequest = nil }
    }
}

private struct AddCategoryPicker: View {
    let model: AddModel
    @Environment(AppPreferences.self) private var preferences

    var body: some View {
        let selection = Binding(
            get: { model.shownCategory(preferences) },
            set: { id in model.change { $0.categoryId = id; $0.categoryPicked = true } }
        )
        Picker("Category", selection: selection) {
            ForEach(model.categories) { Text($0.name).tag(UUID?.some($0.id)) }
        }
        .pickerStyle(.menu)
    }
}

/// Everything that isn't the amount.
private struct AddDetails: View {
    let model: AddModel
    let canSave: Bool
    let saveLabel: String
    let onSave: () -> Void
    let onSaved: () -> Void
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.zenithStore) private var store
    @Environment(\.zenithColors) private var colors

    private var form: AddForm { model.form }

    var body: some View {
        Form {
            Group {
                Section {
                    TextField(
                        "Merchant or note",
                        text: Binding(get: { form.text }, set: { model.setText($0, preferences: preferences) })
                    )
                    DatePicker(
                        "Date",
                        selection: Binding(
                            get: { form.date }, set: { date in model.change { $0.date = date; $0.datePicked = true } }
                        ),
                        // Nothing later than today, except the date an entry already has.
                        in: ...max(.now, form.date), displayedComponents: .date
                    )
                        .environment(\.calendar, .zenith)
                    if !model.categories.isEmpty { AddCategoryPicker(model: model) }
                }
                if form.needsPayee {
                    Section("Person") {
                        choice("Person", field(\.payeeId), model.options.payees.map { ($0.id, $0.name) })
                        NewPersonRow { name in
                            guard let store else { return false }
                            return await model.addPayee(name, to: store)
                        }
                    }
                }
                accounts
                if model.canSplit {
                    NavigationLink("Split with others") { SplitScreen(model: model, onSaved: onSaved) }
                        .disabled(form.paise == nil)
                }
                if let problem = form.problem {
                    Text(problem).zenithStyle(.caption).foregroundStyle(colors.inkMuted)
                }
            }
            .listRowBackground(colors.surfaceRaised)
        }
        .scrollContentBackground(.hidden)
        .background(colors.surface)
        .navigationTitle("Details")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(saveLabel, systemImage: "checkmark", action: onSave).disabled(!canSave)
            }
        }
    }

    @ViewBuilder private var accounts: some View {
        let list = model.options.accounts.map { ($0.id, $0.name) }
        if form.kind == .transfer {
            Section("Accounts") {
                if list.count < 2 {
                    Text("A transfer needs two accounts. Add them in Settings.").zenithStyle(.body)
                } else {
                    choice("From", field(\.accountId), list)
                    choice("To", field(\.toAccountId), list)
                }
            }
        } else if form.needsAccount && !list.isEmpty {
            Section { choice("Paid with", field(\.accountId), list) }
        }
    }

    private func choice(_ title: String, _ selection: Binding<UUID?>, _ options: [(UUID, String)]) -> some View {
        Picker(title, selection: selection) {
            Text("None").tag(UUID?.none)
            ForEach(options, id: \.0) { Text($0.1).tag(UUID?.some($0.0)) }
            // An edited entry can name something removed since.
            if let id = selection.wrappedValue, !options.contains(where: { $0.0 == id }) {
                Text("Removed").tag(UUID?.some(id))
            }
        }
    }

    private func field<Value>(_ path: WritableKeyPath<AddForm, Value>) -> Binding<Value> {
        Binding(get: { model.form[keyPath: path] }, set: { value in model.change { $0[keyPath: path] = value } })
    }

}
