import SwiftUI
import ZenithCore

/// Picks which quips this launch shows, so they hold still while the app is open.
private let quipSalt = Int.random(in: 0..<1_000)

/// What the budget sheet was opened on.
private enum Editing: Identifiable, Hashable {
    case new
    /// A nil category is the overall budget.
    case line(categoryId: UUID?, limit: Int64)

    var id: Self { self }
}

struct BudgetsScreen: View {
    @State private var model = BudgetsModel()
    @State private var editing: Editing?
    @State private var pickingMonth = false
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.zenithStore) private var store
    @Environment(\.zenithColors) private var colors
    @Environment(\.numberGrouping) private var grouping

    var body: some View {
        List {
            Group {
                if model.failed {
                    Label("Couldn't load your budgets.", systemImage: "exclamationmark.triangle").zenithStyle(.body)
                }
                if let state = model.state {
                    Section {
                        MonthSelector(
                            label: formatDate(state.month.period.startDate, "MMM yyyy", calendar: .zenith),
                            nextEnabled: model.monthsBack > 0,
                            onPrevious: { model.showMonth(model.monthsBack + 1) },
                            onNext: { model.showMonth(model.monthsBack - 1) },
                            onLabelTap: { pickingMonth = true }
                        )
                        .frame(maxWidth: .infinity)
                    }
                    if let summary = state.summary {
                        summarySection(state, summary)
                        lines(state)
                    } else if state.month.editable {
                        empty(state)
                    } else {
                        Section { Text("No budgets were set for this month.").zenithStyle(.body) }
                    }
                }
            }
            .listRowBackground(colors.surfaceRaised)
        }
        .scrollContentBackground(.hidden)
        .background(colors.surface)
        .navigationTitle("Budgets")
        .toolbar {
            if model.state?.month.editable == true {
                Button("New budget", systemImage: "plus") { editing = .new }
            }
        }
        .sheet(item: $editing) { target in
            if let state = model.state {
                BudgetSheet(state: state, target: target) { categoryId, limit in
                    guard let store else { return }
                    Task { await model.save([(categoryId, limit)], to: store) }
                } onRemove: { categoryId in
                    guard let store else { return }
                    Task { await model.remove(categoryId, from: store) }
                }
            }
        }
        .sheet(isPresented: $pickingMonth) {
            if let state = model.state {
                MonthPicker(history: state.history) { model.showMonth($0) }
            }
        }
        .alert("Couldn't save the budget", isPresented: $model.saveFailed) {
            Button("OK", role: .cancel) {}
        }
        .sensoryFeedback(trigger: model.saves) { _, _ in preferences.hapticsEnabled ? .success : nil }
        .reloadsFromStore(id: [model.monthsBack, preferences.monthStartDay]) { store in
            await model.load(from: store, monthStartDay: preferences.monthStartDay)
        }
    }

    @ViewBuilder
    private func summarySection(_ state: BudgetsState, _ summary: BudgetSummary) -> some View {
        let month = state.month
        let quipKey = quipSalt + Calendar.zenith.component(.month, from: month.period.startDate)
        Section {
            VStack(spacing: ZenithSpacing.space2) {
                VStack(spacing: ZenithSpacing.space1) {
                    AmountText(paise: summary.left, style: .display)
                    Text(state.isCurrentMonth ? "left this month" : "left at the end").zenithStyle(.caption)
                }
                .accessibilityElement(children: .combine)
                BudgetGauge(
                    line: BudgetLine(categoryId: nil, limit: summary.limit, spent: summary.spent),
                    pace: state.isCurrentMonth ? month.pace : 1
                )
                StatusTag(text: summary.status, tone: summary.health.tone)
                Text(budgetQuip(summary.health, key: quipKey, amount: money(abs(summary.left)))).zenithStyle(.caption)
                if state.isCurrentMonth {
                    let perDay = BudgetRules.perDayAllowance(
                        left: summary.left, period: month.period, today: state.today, calendar: .zenith
                    ) ?? 0
                    Text("\(state.daysLeft) \(state.daysLeft == 1 ? "day" : "days") left · about \(money(perDay / 100 * 100)) a day")
                        .zenithStyle(.bodyStrong)
                    Text("\(money(abs(summary.underPace) / 100 * 100)) \(summary.underPace >= 0 ? "under" : "over") an even pace")
                        .zenithStyle(.caption)
                }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            if month.editable, let overall = month.overall {
                Button("Edit overall limit") { editing = .line(categoryId: nil, limit: overall.limit) }
            }
        }
    }

    @ViewBuilder
    private func lines(_ state: BudgetsState) -> some View {
        let month = state.month
        let monthNumber = Calendar.zenith.component(.month, from: month.period.startDate)
        Section {
            ForEach(state.lines, id: \.categoryId) { line in
                let quip = budgetQuip(
                    line.status, key: quipSalt + monthNumber + abs((line.categoryId?.hashValue ?? 0) % 1_000),
                    amount: money(abs(line.left))
                )
                let row = VStack(alignment: .leading, spacing: ZenithSpacing.space1) {
                    BudgetLineRow(
                        name: state.name(line.categoryId), spent: line.spent, limit: line.limit,
                        pace: state.isCurrentMonth ? month.pace : 1, status: line.words(grouping: grouping),
                        tone: line.status.tone
                    )
                    Text(quip).zenithStyle(.caption)
                }
                if month.editable {
                    Button { editing = .line(categoryId: line.categoryId, limit: line.limit) } label: { row }
                        .accessibilityHint("Edit this budget")
                } else {
                    row
                }
            }
        } footer: {
            if !month.editable { Text("Past months are read-only.").zenithStyle(.caption) }
        }
    }

    @ViewBuilder
    private func empty(_ state: BudgetsState) -> some View {
        Section {
            ContentUnavailableView {
                Label("Set your first budget", systemImage: "target")
            } actions: {
                if state.canCopyLastMonth {
                    Button("Copy last month's budgets") {
                        guard let store else { return }
                        Task { await model.copyLastMonth(in: store) }
                    }
                    .buttonStyle(.bordered)
                }
                Button("Start from scratch") { editing = .new }
                    .buttonStyle(.bordered)
            }
        }
        if !state.suggestions.isEmpty {
            Section {
                Text("\(money(state.suggestions.reduce(0) { $0 + $1.limit })) a month, from your last 3 months.")
                    .zenithStyle(.caption)
                ForEach(state.suggestions.prefix(BudgetsState.suggestionsShown), id: \.categoryId) { suggestion in
                    HStack {
                        Text(state.name(suggestion.categoryId)).zenithStyle(.body)
                        Spacer()
                        AmountText(paise: suggestion.limit)
                    }
                    .accessibilityElement(children: .combine)
                }
                if state.suggestions.count > BudgetsState.suggestionsShown {
                    Text("+ \(state.suggestions.count - BudgetsState.suggestionsShown) more categories").zenithStyle(.caption)
                }
                Button("Use suggested budgets") {
                    guard let store else { return }
                    Task { await model.save(state.suggestions.map { ($0.categoryId, $0.limit) }, to: store) }
                }
            } header: {
                Text("Suggested start").zenithStyle(.subheading).textCase(nil)
            }
        }
        Section {
            StatusTag(text: "Safe: under 85% of the limit", tone: .positive)
            StatusTag(text: "Nearing limit: 85–100%", tone: .caution)
            StatusTag(text: "Past the limit", tone: .negative)
        }
    }

    private func money(_ paise: Int64) -> String { MoneyFormatter.format(paise, grouping: grouping).text }
}

/// Adds a budget, or changes or removes one.
private struct BudgetSheet: View {
    let state: BudgetsState
    let target: Editing
    let onSave: (UUID?, Int64) -> Void
    let onRemove: (UUID?) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var choice: Choice?
    @State private var amount: String
    @FocusState private var amountFocused: Bool

    private struct Choice: Hashable {
        let categoryId: UUID?
    }

    init(state: BudgetsState, target: Editing, onSave: @escaping (UUID?, Int64) -> Void, onRemove: @escaping (UUID?) -> Void) {
        self.state = state
        self.target = target
        self.onSave = onSave
        self.onRemove = onRemove
        if case .line(let categoryId, let limit) = target {
            _choice = State(initialValue: Choice(categoryId: categoryId))
            _amount = State(initialValue: MoneyFormatter.plain(limit))
        } else {
            _amount = State(initialValue: "")
        }
    }

    private var title: String {
        if case .line(let categoryId, _) = target { "Edit \(state.name(categoryId))" } else { "Add budget" }
    }

    var body: some View {
        let limit = MoneyFormatter.parse(amount)
        NavigationStack {
            Form {
                if target == .new {
                    Picker("Category", selection: $choice) {
                        Text("Choose").tag(Choice?.none)
                        if state.month.overall == nil {
                            Text("Overall").tag(Choice?.some(Choice(categoryId: nil)))
                        }
                        ForEach(state.unbudgeted) { Text($0.name).tag(Choice?.some(Choice(categoryId: $0.id))) }
                    }
                }
                TextField("Monthly limit in ₹", text: $amount)
                    .keyboardType(.decimalPad)
                    .focused($amountFocused)
                if case .line(let categoryId, _) = target {
                    Button("Remove budget", role: .destructive) {
                        onRemove(categoryId)
                        dismiss()
                    }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if let choice, let limit { onSave(choice.categoryId, limit) }
                        dismiss()
                    }
                    .disabled(choice == nil || limit == nil)
                }
            }
            .onAppear { amountFocused = target != .new }
        }
        .presentationDetents([.medium, .large])
    }
}

private struct MonthPicker: View {
    let history: [MonthBudgets]
    let onPick: (Int) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.numberGrouping) private var grouping

    var body: some View {
        NavigationStack {
            List(Array(history.enumerated()), id: \.offset) { back, month in
                let summary = BudgetSummary(month)
                Button {
                    onPick(back)
                    dismiss()
                } label: {
                    VStack(alignment: .leading) {
                        Text(formatDate(month.period.startDate, "MMMM yyyy", calendar: .zenith) + (back == 0 ? " · Current" : ""))
                            .zenithStyle(.bodyStrong)
                        Text(detail(summary, back: back)).zenithStyle(.caption)
                    }
                }
            }
            .navigationTitle("Choose month")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func detail(_ summary: BudgetSummary?, back: Int) -> String {
        guard let summary else { return "No budgets set" }
        let money = { MoneyFormatter.format($0, grouping: grouping).text }
        let verdict = back == 0 ? summary.status : summary.spent > summary.limit ? "Over budget" : "Within budget"
        return "\(money(summary.spent)) of \(money(summary.limit)) · \(verdict)"
    }
}
