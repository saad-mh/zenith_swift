import SwiftUI
import ZenithCore

/// A field and button that creates a person and picks them.
struct NewPersonRow: View {
    /// False keeps the name in the field.
    let add: (String) async -> Bool
    @State private var name = ""

    var body: some View {
        HStack {
            TextField("New person", text: $name).onSubmit(submit)
            Button("Add", action: submit)
                // Its own tap target inside a form row.
                .buttonStyle(.borderless)
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
        }
    }

    private func submit() {
        let typed = name
        Task { if await add(typed), name == typed { name = "" } }
    }
}

/// Who shares an expense and how, with what each of them owes.
struct SplitScreen: View {
    let model: AddModel
    let onSaved: () -> Void
    @Environment(AppPreferences.self) private var preferences
    @Environment(Router.self) private var router
    @Environment(\.zenithStore) private var store
    @Environment(\.numberGrouping) private var grouping
    @Environment(\.zenithColors) private var colors

    private var form: AddForm { model.form }
    private var separator: String { Locale.current.decimalSeparator ?? "." }

    var body: some View {
        Form {
            Group {
                if let message = model.shareMessage {
                    saved(message)
                } else {
                    entry
                }
            }
            .listRowBackground(colors.surfaceRaised)
        }
        .scrollContentBackground(.hidden)
        .background(colors.surface)
        .navigationTitle(model.shareMessage == nil ? "Split" : "Saved")
        .navigationBarTitleDisplayMode(.inline)
        // No leaving mid-write, and nothing to go back to after it. A failed save gives the button back.
        .navigationBarBackButtonHidden(model.saving)
        .scrollDismissesKeyboard(.interactively)
    }

    @ViewBuilder private func saved(_ message: String) -> some View {
        Section {
            Text(message).zenithStyle(.body).textSelection(.enabled)
        }
        Section {
            ShareLink(item: message) { Label("Share request", systemImage: "square.and.arrow.up") }
            Button("Done", systemImage: "checkmark") { router.addRequest = nil }
        }
    }

    @ViewBuilder private var entry: some View {
        let total = form.paise ?? 0
        let problem = form.splitProblem(decimalSeparator: separator)
        let shares = form.shares(decimalSeparator: separator)
        let owed = shares?.values.reduce(0, +) ?? 0

        Section {
            LabeledContent {
                AmountText(paise: total)
            } label: {
                Text("You paid").zenithStyle(.body)
            }
        }
        Section("Who's in this one?") {
            ForEach(model.options.payees) { payee in
                Toggle(payee.name, isOn: sharing(payee.id))
            }
            NewPersonRow { name in
                guard let store else { return false }
                return await model.addPayee(name, to: store) { $0.people.append($1) }
            }
        }
        if !form.people.isEmpty {
            Section {
                Picker("How to split", selection: field(\.splitMode)) {
                    Text("Equally").tag(SplitMode.equal)
                    Text("By items").tag(SplitMode.byItems)
                    Text("Custom").tag(SplitMode.custom)
                }
                .pickerStyle(.segmented)
                if form.splitMode == .custom {
                    ForEach(form.people, id: \.self) { id in
                        amountField("\(name(id)) owes", custom(id))
                    }
                }
            }
            if form.splitMode == .byItems { items }
            if let shares {
                Section("Shares") {
                    share("You", total - owed)
                    ForEach(form.people, id: \.self) { share("\(name($0)) owes you", shares[$0] ?? 0) }
                }
            }
            Section {
                Toggle("Share a payment request after saving", isOn: field(\.sendRequest))
            }
        }
        Section {
            if let problem {
                Text(problem).zenithStyle(.bodyStrong).foregroundStyle(shares == nil ? colors.negative : colors.inkMuted)
            }
            Button("Save · others owe \(MoneyFormatter.format(owed, grouping: grouping).text)", action: save)
                .disabled(problem != nil || !model.ready || model.saving)
        }
    }

    @ViewBuilder private var items: some View {
        ForEach(Array(form.items.enumerated()), id: \.element.id) { index, item in
            Section("Item \(index + 1)") {
                amountField("Amount", itemField(item.id, \.amount, else: ""))
                Toggle("You", isOn: itemField(item.id, \.includesYou, else: false))
                ForEach(form.people, id: \.self) { id in
                    Toggle(name(id), isOn: Binding(
                        get: { item.others.contains(id) },
                        set: { on in
                            edit(item.id) { if on { $0.others.append(id) } else { $0.others.removeAll { $0 == id } } }
                        }
                    ))
                }
                Button("Remove item \(index + 1)", role: .destructive) {
                    model.change { form in form.items.removeAll { $0.id == item.id } }
                }
            }
        }
        Section {
            Button("Add item", systemImage: "plus") {
                model.change { $0.items.append(DraftItem(others: $0.people)) }
            }
        } footer: {
            Text("Anything not listed is shared equally.")
        }
    }

    private func amountField(_ title: String, _ text: Binding<String>) -> some View {
        LabeledContent(title) {
            TextField("₹", text: text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .accessibilityLabel("\(title), in ₹")
        }
    }

    private func share(_ label: String, _ amount: Int64) -> some View {
        LabeledContent {
            AmountText(paise: amount)
        } label: {
            Text(label).zenithStyle(.body)
        }
        .accessibilityElement(children: .combine)
    }

    private func name(_ id: UUID) -> String {
        model.options.payees.first { $0.id == id }?.name ?? "Removed"
    }

    private func sharing(_ id: UUID) -> Binding<Bool> {
        Binding(
            get: { form.people.contains(id) },
            set: { on in
                model.change { form in
                    if on { form.people.append(id) } else { form.people.removeAll { $0 == id } }
                }
            }
        )
    }

    private func custom(_ id: UUID) -> Binding<String> {
        Binding(get: { model.form.custom[id] ?? "" }, set: { text in model.change { $0.custom[id] = text } })
    }

    private func field<Value>(_ path: WritableKeyPath<AddForm, Value>) -> Binding<Value> {
        Binding(get: { model.form[keyPath: path] }, set: { value in model.change { $0[keyPath: path] = value } })
    }

    // Looked up by id: a removed item's field can still ask once.
    private func itemField<Value>(
        _ id: UUID, _ path: WritableKeyPath<DraftItem, Value>, else fallback: Value
    ) -> Binding<Value> {
        Binding(
            get: { model.form.items.first { $0.id == id }?[keyPath: path] ?? fallback },
            set: { value in edit(id) { $0[keyPath: path] = value } }
        )
    }

    private func edit(_ id: UUID, _ transform: (inout DraftItem) -> Void) {
        model.change { form in
            guard let index = form.items.firstIndex(where: { $0.id == id }) else { return }
            transform(&form.items[index])
        }
    }

    private func save() {
        guard let store else { return }
        Task {
            guard await model.saveSplit(to: store, preferences: preferences) else { return }
            onSaved()
        }
    }
}
