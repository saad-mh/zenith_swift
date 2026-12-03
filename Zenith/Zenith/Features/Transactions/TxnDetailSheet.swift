import SwiftUI
import ZenithCore

/// One entry in full, with what can be done to it.
struct TxnDetailSheet: View {
    let item: TxnItem
    let names: TxnNames
    let today: Date
    let onAdd: (AddRequest) -> Void
    /// False if the delete did not go through.
    let onDelete: () async -> Bool
    @State private var confirming = false
    @State private var failed = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.zenithColors) private var colors

    var body: some View {
        NavigationStack {
            List {
                Group {
                    VStack(spacing: ZenithSpacing.space1) {
                        Text(item.title).zenithStyle(.subheading)
                        AmountText(paise: item.signedAmount, signed: true, style: .display)
                        if let tag = item.tag { StatusTag(text: tag.rawValue, tone: tag.tone) }
                    }
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .combine)
                    Section {
                        detail("Date", dayLabel(Date(millis: item.txn.transactedAt), today: today, calendar: .zenith))
                        detail("Category", item.category)
                        if let account = item.txn.accountId.flatMap({ names.accounts[$0] }) {
                            detail("Account", account)
                        }
                        if let note = item.txn.note, !note.isEmpty { detail("Note", note) }
                    }
                    if !item.shares.isEmpty {
                        Section("Split") {
                            share("Your share", item.yourShare)
                            ForEach(item.shares) {
                                share("\($0.payeeId.flatMap { names.payees[$0] } ?? "Someone") owes you", $0.amount)
                            }
                        }
                    }
                    Section {
                        if item.canEdit {
                            Button("Edit", systemImage: "pencil") { onAdd(.edit(item.id)) }
                            Button("Repeat", systemImage: "arrow.clockwise") { onAdd(.repeating(item.id)) }
                        }
                        Button("Delete", systemImage: "trash", role: .destructive) { confirming = true }
                            .confirmationDialog("Delete this entry?", isPresented: $confirming, titleVisibility: .visible) {
                                Button("Delete", role: .destructive) {
                                    Task { failed = !(await onDelete()) }
                                }
                                Button("Keep it", role: .cancel) {}
                            } message: {
                                Text(item.deletionWarning)
                            }
                    }
                }
                .listRowBackground(colors.surfaceRaised)
            }
            .scrollContentBackground(.hidden)
            .background(colors.surface)
            .navigationTitle("Entry")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
            }
            .alert("Couldn't delete the entry", isPresented: $failed) {
                Button("OK", role: .cancel) {}
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func detail(_ label: String, _ value: String) -> some View {
        LabeledContent {
            Text(value).zenithStyle(.bodyStrong)
        } label: {
            Text(label).zenithStyle(.body)
        }
    }

    private func share(_ label: String, _ amount: Int64) -> some View {
        LabeledContent {
            AmountText(paise: amount)
        } label: {
            Text(label).zenithStyle(.body)
        }
    }
}
