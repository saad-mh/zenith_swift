import SwiftUI
import ZenithCore

/// Shared balances.
struct PeopleScreen: View {
    @State private var model = PeopleModel()
    @State private var filter = PayeeFilter.all
    @State private var query = ""
    @State private var adding = false
    @Environment(\.zenithColors) private var colors

    var body: some View {
        List {
            Group {
                if model.failed && model.rows != nil { StaleNotice() }
                if let rows = model.rows, !rows.isEmpty { content(rows) }
            }
            .listRowBackground(colors.surfaceRaised)
        }
        .scrollContentBackground(.hidden)
        .background(colors.surface)
        .overlay {
            if model.failed && model.rows == nil {
                ContentUnavailableView("Couldn't load your people", systemImage: "exclamationmark.triangle")
            } else if model.rows?.isEmpty == true {
                ContentUnavailableView {
                    Label("No shared balances yet", systemImage: "person.2")
                } description: {
                    Text("Split an expense, or record money you lent or borrowed. Each person's balance shows here.")
                } actions: {
                    Button("Add a person") { adding = true }.buttonStyle(.borderedProminent)
                }
            }
        }
        .navigationTitle("People")
        .searchable(text: $query, prompt: "Search people")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Add person", systemImage: "person.badge.plus") { adding = true }
            }
        }
        .sheet(isPresented: $adding) { PayeeEditor(title: "Add person", payee: nil) }
        .reloadsFromStore { await model.load(from: $0) }
    }

    @ViewBuilder private func content(_ rows: [PayeeSummary]) -> some View {
        let net = rows.reduce(0) { $0 + $1.ledger.net }
        let sections = payeeSections(rows, filter: filter, query: query)
        Section {
            VStack(alignment: .leading, spacing: ZenithSpacing.space1) {
                Text("Net balance").zenithStyle(.caption)
                AmountText(paise: net, signed: true, style: .display)
                Text(net > 0 ? "Owed to you, all together" : net < 0 ? "You owe, all together" : "All square")
                    .zenithStyle(.caption)
            }
            .accessibilityElement(children: .combine)
            Picker("Show", selection: $filter) {
                ForEach(PayeeFilter.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
        }
        if sections.isEmpty {
            ContentUnavailableView(
                "No results", systemImage: "magnifyingglass",
                description: Text("No one matches this search and filter.")
            )
        }
        ForEach(sections) { section in
            Section {
                ForEach(section.rows) { row in
                    NavigationLink(value: Route.payeeDetails(row.id)) { PayeeRow(row: row) }
                }
            } header: {
                DayHeader(label: section.title, total: section.subtotal == 0 ? nil : section.subtotal)
            }
        }
    }
}

/// A reload failed, so what is on screen may not include the last change.
struct StaleNotice: View {
    var body: some View {
        Label("Couldn't refresh. These figures may be out of date.", systemImage: "exclamationmark.triangle")
            .zenithStyle(.body)
    }
}

private struct PayeeRow: View {
    let row: PayeeSummary
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let net = row.ledger.net
        let open = row.ledger.openDueCount
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: ZenithSpacing.space2))
            : AnyLayout(HStackLayout(spacing: ZenithSpacing.space3))
        layout {
            Avatar(name: row.payee.name).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: ZenithSpacing.space1) {
                Text(row.payee.name).zenithStyle(.bodyStrong)
                // Settlements alone can leave a balance with no due behind it.
                Text(net == 0 ? "Settled" : open == 0 ? "Open balance" : open == 1 ? "1 open item" : "\(open) open items")
                    .zenithStyle(.caption)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing) {
                AmountText(paise: net, signed: true, tone: net > 0 ? .positive : net < 0 ? .negative : .neutral)
                if net != 0 { Text(net > 0 ? "owes you" : "you owe").zenithStyle(.caption) }
            }
            .layoutPriority(1)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Add or edit a person: a name, and optionally a phone number and UPI ID.
struct PayeeEditor: View {
    let title: String
    let payee: Payee?
    @State private var draft: PayeeDraft
    @State private var saving = false
    @State private var failed = false
    @Environment(\.zenithStore) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.zenithColors) private var colors

    init(title: String, payee: Payee?) {
        self.title = title
        self.payee = payee
        _draft = State(initialValue: payee.map(PayeeDraft.init) ?? PayeeDraft())
    }

    private var blank: Bool { draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section {
                        Avatar(name: draft.name, size: .large)
                            .frame(maxWidth: .infinity)
                            .accessibilityHidden(true)
                        TextField("Name", text: $draft.name).textContentType(.name)
                        TextField("Phone (optional)", text: $draft.phone)
                            .keyboardType(.phonePad)
                            .textContentType(.telephoneNumber)
                        TextField("UPI ID (optional)", text: $draft.upiID)
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }
                }
                .listRowBackground(colors.surfaceRaised)
            }
            .scrollContentBackground(.hidden)
            .background(colors.surface)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.disabled(saving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(blank || saving)
                }
            }
            .alert("Couldn't save", isPresented: $failed) {
                Button("OK", role: .cancel) {}
            }
        }
        .presentationDetents([.medium, .large])
        .interactiveDismissDisabled(saving)
    }

    private func save() {
        guard let store else { return }
        saving = true
        Task {
            do {
                try await store.savePayee(draft, replacing: payee?.id, now: .now)
                dismiss()
            } catch {
                saving = false
                failed = true
            }
        }
    }
}
