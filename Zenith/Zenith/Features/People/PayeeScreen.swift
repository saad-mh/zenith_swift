import SwiftUI
import UIKit
import ZenithCore

/// One person: the balance, what led to it, and what can be done about it. Nothing is sent or paid from
/// here; messages go through the share sheet.
struct PayeeScreen: View {
    private enum Sheet: String, Identifiable {
        case settle, statement, edit
        var id: Self { self }
    }

    @State private var model: PayeeModel
    @State private var sheet: Sheet?
    @State private var confirmingRemove = false
    @State private var removeFailed = false
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.zenithStore) private var store
    @Environment(\.numberGrouping) private var grouping
    @Environment(\.zenithColors) private var colors
    @Environment(\.dismiss) private var dismiss

    init(id: UUID) {
        _model = State(initialValue: PayeeModel(id))
    }

    var body: some View {
        List {
            Group {
                if model.failed && model.detail != nil { StaleNotice() }
                if let detail = model.detail, !model.gone { content(detail) }
            }
            .listRowBackground(colors.surfaceRaised)
        }
        .scrollContentBackground(.hidden)
        .background(colors.surface)
        .overlay {
            if model.gone {
                ContentUnavailableView("This person has been removed", systemImage: "person.slash")
            } else if model.failed && model.detail == nil {
                ContentUnavailableView("Couldn't load this person", systemImage: "exclamationmark.triangle")
            }
        }
        .navigationTitle(model.detail?.payee.name ?? "Person")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if model.detail != nil && !model.gone {
                ToolbarItem(placement: .primaryAction) { Button("Edit") { sheet = .edit } }
            }
        }
        .sheet(item: $sheet) { which in
            if let detail = model.detail {
                switch which {
                case .settle: SettlementSheet(model: model, detail: detail)
                case .statement: StatementSheet(detail: detail)
                case .edit: PayeeEditor(title: "Edit person", payee: detail.payee)
                }
            }
        }
        .alert("Couldn't remove them", isPresented: $removeFailed) {
            Button("OK", role: .cancel) {}
        }
        .sensoryFeedback(.success, trigger: model.settlements) { _, _ in preferences.hapticsEnabled }
        .reloadsFromStore { await model.load(from: $0) }
    }

    @ViewBuilder private func content(_ detail: PayeeDetail) -> some View {
        let name = detail.payee.name
        let net = detail.ledger.net
        Section {
            VStack(alignment: .leading, spacing: ZenithSpacing.space1) {
                Text("Net balance").zenithStyle(.caption)
                AmountText(paise: net, signed: true, style: .display)
                Text(balanceWords(name, net, grouping: grouping)).zenithStyle(.bodyStrong)
            }
            .accessibilityElement(children: .combine)
        }
        Section {
            Button("Record settlement", systemImage: "checkmark.circle") { sheet = .settle }
            if let reminder = reminderText(name, net, grouping: grouping) {
                ShareLink(item: reminder) { Label("Send a gentle reminder", systemImage: "bell") }
                if !preferences.upiID.isEmpty {
                    ShareLink(item: request(name, net)) { Label("Request by UPI", systemImage: "indianrupeesign.circle") }
                }
            }
            Button("Share a statement", systemImage: "doc.text") { sheet = .statement }
        }
        Section("Shared history") {
            if detail.ledger.history.isEmpty {
                Text("Nothing shared yet.").zenithStyle(.body)
            }
            // The ledger runs oldest first; show the newest at the top.
            ForEach(detail.ledger.history.reversed(), id: \.transactionId) { entry in
                history(entry, name: name, note: detail.notes[entry.transactionId])
            }
        }
        Section {
            if net == 0 {
                Button("Remove \(name)", systemImage: "trash", role: .destructive) { confirmingRemove = true }
                    .confirmationDialog("Remove \(name)?", isPresented: $confirmingRemove, titleVisibility: .visible) {
                        Button("Remove", role: .destructive, action: remove)
                    } message: {
                        Text("Their past entries stay in your records.")
                    }
            } else {
                Text("Settle the balance before removing \(name).").zenithStyle(.caption)
            }
        }
    }

    private func request(_ name: String, _ net: Int64) -> String {
        paymentRequest(
            [Owed(name: name, amount: net)], about: "our shared expenses", upiId: preferences.upiID,
            payeeName: preferences.profileName, grouping: grouping
        )
    }

    private func history(_ entry: LedgerEntry, name: String, note: String?) -> some View {
        let kind = entry.kind(with: name)
        let title = note.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 }
        let day = dayLabel(Date(millis: entry.at), today: .now, calendar: .zenith)
        return VStack(alignment: .leading, spacing: ZenithSpacing.space1) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    Text(title ?? kind).zenithStyle(.bodyStrong)
                    Spacer()
                    amount(entry)
                }
                VStack(alignment: .leading) {
                    Text(title ?? kind).zenithStyle(.bodyStrong)
                    amount(entry)
                }
            }
            Text(title == nil ? day : "\(day) · \(kind)").zenithStyle(.caption)
            Text("Balance \(MoneyFormatter.format(entry.runningBalance, signed: true, grouping: grouping).text)")
                .zenithStyle(.caption)
        }
        .accessibilityElement(children: .combine)
    }

    private func amount(_ entry: LedgerEntry) -> some View {
        AmountText(paise: entry.addsToTheirDebt ? entry.amount : -entry.amount, signed: true)
    }

    private func remove() {
        guard let store else { return }
        Task {
            if await model.remove(from: store) { dismiss() } else { removeFailed = true }
        }
    }
}

private struct SettlementSheet: View {
    let model: PayeeModel
    let detail: PayeeDetail
    @State private var theyPaid: Bool
    @State private var amount: String
    /// Nil until one is picked: a sheet left open over midnight then saves under the new day.
    @State private var date: Date?
    @State private var accountId: UUID?
    @State private var note = ""
    @State private var saving = false
    @State private var failed = false
    @Environment(\.zenithStore) private var store
    @Environment(\.numberGrouping) private var grouping
    @Environment(\.zenithColors) private var colors
    @Environment(\.dismiss) private var dismiss

    init(model: PayeeModel, detail: PayeeDetail) {
        self.model = model
        self.detail = detail
        let net = detail.ledger.net
        _theyPaid = State(initialValue: net >= 0)
        _amount = State(initialValue: net == 0 ? "" : MoneyFormatter.plain(abs(net)))
    }

    private var paise: Int64? {
        MoneyFormatter.parse(amount, decimalSeparator: Locale.current.decimalSeparator ?? ".")
    }

    var body: some View {
        let name = detail.payee.name
        let net = detail.ledger.net
        NavigationStack {
            Form {
                Group {
                    Section {
                        Picker("Who paid", selection: $theyPaid) {
                            Text("\(name) paid you").tag(true)
                            Text("You paid \(name)").tag(false)
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                    }
                    Section {
                        TextField("Amount in ₹", text: $amount).keyboardType(.decimalPad)
                        if net != 0 {
                            Button("Full \(MoneyFormatter.format(abs(net), grouping: grouping).text)") {
                                amount = MoneyFormatter.plain(abs(net))
                            }
                        }
                        if !detail.accounts.isEmpty {
                            Picker("Method", selection: $accountId) {
                                Text("None").tag(UUID?.none)
                                ForEach(detail.accounts) { Text($0.name).tag(UUID?.some($0.id)) }
                            }
                        }
                        DatePicker(
                            "Date", selection: Binding(get: { date ?? .now }, set: { date = $0 }), in: ...Date.now,
                            displayedComponents: .date
                        )
                            .environment(\.calendar, .zenith)
                        TextField("Note (optional)", text: $note)
                    }
                    if let paise {
                        let after = balanceAfter(net, theyPaidYou: theyPaid, amount: paise)
                        Text("After saving: \(balanceWords(name, after, grouping: grouping))").zenithStyle(.bodyStrong)
                    }
                }
                .listRowBackground(colors.surfaceRaised)
            }
            .scrollContentBackground(.hidden)
            .background(colors.surface)
            .navigationTitle("Record settlement")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.disabled(saving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(paise == nil || saving)
                }
            }
            .alert("Couldn't save the settlement", isPresented: $failed) {
                Button("OK", role: .cancel) {}
            }
        }
        .interactiveDismissDisabled(saving)
    }

    private func save() {
        guard let store, let paise else { return }
        saving = true
        Task {
            if await model.settle(
                theyPaidYou: theyPaid, amount: paise, on: date ?? .now, accountId: accountId, note: note, in: store
            ) {
                dismiss()
            } else {
                saving = false
                failed = true
            }
        }
    }
}

/// The statement in full before it goes anywhere, so notes are never sent unseen.
private struct StatementSheet: View {
    let detail: PayeeDetail
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.numberGrouping) private var grouping
    @Environment(\.zenithColors) private var colors
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var preferences = preferences
        let text = balanceStatement(
            detail.payee.name, ledger: detail.ledger, notes: detail.notes, calendar: .zenith,
            bold: preferences.whatsappBold, grouping: grouping
        )
        NavigationStack {
            List {
                Group {
                    Section { Text(text).zenithStyle(.body).textSelection(.enabled) }
                    Section {
                        Toggle("Bold for WhatsApp", isOn: $preferences.whatsappBold)
                        ShareLink(item: text) { Label("Share", systemImage: "square.and.arrow.up") }
                        Button("Copy", systemImage: "doc.on.doc") {
                            UIPasteboard.general.string = text
                            dismiss()
                        }
                    }
                }
                .listRowBackground(colors.surfaceRaised)
            }
            .scrollContentBackground(.hidden)
            .background(colors.surface)
            .navigationTitle("Statement")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
            }
        }
    }
}
