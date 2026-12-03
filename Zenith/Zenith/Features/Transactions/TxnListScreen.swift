import SwiftUI
import ZenithCore

struct TxnListScreen: View {
    @State private var model = TxnListModel()
    @State private var open: Open?
    /// An Add request to make once the detail sheet has gone: two sheets cannot swap in one step.
    @State private var next: AddRequest?
    @State private var deleting: TxnItem?
    @State private var deleteFailed = false
    @Environment(AppPreferences.self) private var preferences
    @Environment(Router.self) private var router
    @Environment(\.zenithStore) private var store
    @Environment(\.zenithColors) private var colors
    @Environment(\.numberGrouping) private var grouping

    private struct Open: Identifiable {
        let id: UUID
    }

    var body: some View {
        List {
            Group {
                if model.failed {
                    Label(
                        model.state == nil ? "Couldn't load your records." : "Couldn't refresh. This list may be out of date.",
                        systemImage: "exclamationmark.triangle"
                    )
                    .zenithStyle(.body)
                }
                if let state = model.state {
                    controls(state)
                    if state.days.isEmpty { empty(state) }
                    ForEach(state.days) { day in
                        Section {
                            ForEach(day.items) { row($0) }
                        } header: {
                            DayHeader(label: dayLabel(day.date, today: state.today, calendar: .zenith), total: day.total)
                                .textCase(nil)
                        }
                    }
                }
            }
            .listRowBackground(colors.surfaceRaised)
        }
        .scrollContentBackground(.hidden)
        .background(colors.surface)
        .navigationTitle("Transactions")
        .searchable(text: $model.query.search, prompt: "Note, category or person")
        .toolbar { if let state = model.state { filterMenu(state) } }
        .sheet(item: $open, onDismiss: {
            if let next { router.addRequest = next }
            next = nil
        }) { open in
            // Looked up by id, so the sheet follows changes.
            if let state = model.state, let item = state.item(open.id) {
                TxnDetailSheet(item: item, names: state.names, today: state.today) { request in
                    next = request
                    self.open = nil
                } onDelete: {
                    guard await delete(item.id) else { return false }
                    self.open = nil
                    return true
                }
            }
        }
        .confirmationDialog(
            "Delete this entry?", isPresented: Binding { deleting != nil } set: { if !$0 { deleting = nil } },
            titleVisibility: .visible, presenting: deleting
        ) { item in
            Button("Delete", role: .destructive) {
                Task { deleteFailed = !(await delete(item.id)) }
            }
            Button("Keep it", role: .cancel) {}
        } message: {
            Text($0.deletionWarning)
        }
        .alert("Couldn't delete the entry", isPresented: $deleteFailed) {
            Button("OK", role: .cancel) {}
        }
        .reloadsFromStore(id: [model.query.hashValue, preferences.monthStartDay, grouping.hashValue]) { store in
            await model.load(from: store, monthStartDay: preferences.monthStartDay, grouping: grouping)
            // An entry that has left the list (a new month, a changed date) closes its sheet rather than blanking it.
            if let open, let state = model.state, state.item(open.id) == nil { self.open = nil }
        }
    }

    private func delete(_ id: UUID) async -> Bool {
        guard let store else { return false }
        return await model.delete(id, from: store)
    }

    private func controls(_ state: TxnListState) -> some View {
        Section {
            VStack(spacing: ZenithSpacing.space2) {
                if state.query.allMonths {
                    Text("All months").zenithStyle(.bodyStrong)
                } else {
                    MonthSelector(
                        label: formatDate(state.period.startDate, "MMMM yyyy", calendar: .zenith),
                        nextEnabled: model.query.monthsBack > 0,
                        onPrevious: { model.query.monthsBack += 1 },
                        onNext: { model.query.monthsBack = max(model.query.monthsBack - 1, 0) }
                    )
                }
                Text(state.count == 1 ? "1 transaction" : "\(state.count) transactions").zenithStyle(.caption)
                if let totals = totalsText(state) { Text(totals).zenithStyle(.bodyStrong) }
            }
            .frame(maxWidth: .infinity)
            if let applied = appliedFilters(state) {
                Text(applied).zenithStyle(.caption)
            }
            if state.query.filtered {
                Button("Clear filters") { model.query = model.query.cleared }
            }
        }
    }

    private func totalsText(_ state: TxnListState) -> String? {
        let totals = state.totals
        let money = { MoneyFormatter.format($0, grouping: grouping).text }
        let parts = [
            totals.spent > 0 ? "Spent \(money(totals.spent))" : nil,
            totals.income > 0 ? "Income \(money(totals.income))" : nil,
        ].compactMap { $0 }.joined(separator: " · ")
        if parts.isEmpty { return nil }
        return state.query.filtered ? "\(parts) in these results" : parts
    }

    private func appliedFilters(_ state: TxnListState) -> String? {
        let applied = [
            state.query.filter == .all ? nil : state.query.filter.title,
            state.categories.first { $0.id == state.query.categoryID }.map(filterName),
            state.query.accountID.flatMap { state.names.accounts[$0] },
        ].compactMap { $0 }
        return applied.isEmpty ? nil : "Showing: " + applied.joined(separator: " · ")
    }

    private func filterMenu(_ state: TxnListState) -> some View {
        Menu {
            Picker("Type", selection: $model.query.filter) {
                ForEach(TxnFilter.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.menu)
            Picker("Category", selection: $model.query.categoryID) {
                Text("All categories").tag(UUID?.none)
                ForEach(state.categories) { Text(filterName($0)).tag(UUID?.some($0.id)) }
            }
            .pickerStyle(.menu)
            Picker("Account", selection: $model.query.accountID) {
                Text("All accounts").tag(UUID?.none)
                ForEach(state.accounts) { Text($0.name).tag(UUID?.some($0.id)) }
            }
            .pickerStyle(.menu)
        } label: {
            Label("Filter", systemImage: "line.3.horizontal.decrease")
        }
    }

    /// The two built-in categories share a name, so theirs says which it is.
    private func filterName(_ category: ZenithCore.Category) -> String {
        guard category.isDefault else { return category.name }
        return "\(category.name) (\(category.txnType == .income ? "income" : "expense"))"
    }

    private func row(_ item: TxnItem) -> some View {
        Button { open = Open(id: item.id) } label: { TxnItemRow(item: item) }
            .swipeActions(edge: .trailing) {
                Button("Delete", systemImage: "trash") { deleting = item }
                    .tint(colors.negative)
            }
            .swipeActions(edge: .leading) {
                if item.canEdit {
                    Button("Edit", systemImage: "pencil") { router.addRequest = .edit(item.id) }
                    Button("Repeat", systemImage: "arrow.clockwise") { router.addRequest = .repeating(item.id) }
                }
            }
    }

    @ViewBuilder
    private func empty(_ state: TxnListState) -> some View {
        let text = state.query.searchText
        let month = formatDate(state.period.startDate, "MMMM", calendar: .zenith)
        Section {
            if !text.isEmpty {
                ContentUnavailableView {
                    Label("No results", systemImage: "magnifyingglass")
                } description: {
                    Text(state.query.allMonths ? "Nothing matches “\(text)”." : "Nothing in \(month) matches “\(text)”.")
                } actions: {
                    if !state.query.allMonths {
                        Button("Search all months") { model.query.allMonths = true }.buttonStyle(.bordered)
                    }
                }
            } else if !state.hasAnyEntry {
                ContentUnavailableView {
                    Label("No transactions yet", systemImage: "list.bullet.rectangle")
                } description: {
                    Text("Add an expense, income or money a friend owes you. Everything stays on this device.")
                } actions: {
                    Button("Add your first transaction") { router.addRequest = .new }.buttonStyle(.bordered)
                }
            } else {
                ContentUnavailableView(
                    "Nothing here", systemImage: "tray", description: Text("No entries for this month and filter.")
                )
            }
        }
    }
}
