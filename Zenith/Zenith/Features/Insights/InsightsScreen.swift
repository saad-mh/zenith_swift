import SwiftUI
import ZenithCore

struct InsightsScreen: View {
    @State private var model = InsightsModel()
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.zenithColors) private var colors
    @Environment(\.numberGrouping) private var grouping
    @Environment(\.dynamicTypeSize) private var typeSize

    private static let oldestShown = 3

    var body: some View {
        List {
            Group {
                if model.failed, model.state == nil {
                    ContentUnavailableView(
                        "Couldn't load your records", systemImage: "exclamationmark.triangle",
                        description: Text("Close Zenith and open it again.")
                    )
                } else if model.failed {
                    Label("Couldn't refresh. These figures may be out of date.", systemImage: "exclamationmark.triangle")
                        .zenithStyle(.body)
                }
                if let state = model.state {
                    Section {
                        MonthSelector(
                            label: formatDate(state.period.startDate, "MMM yyyy", calendar: .zenith),
                            // From the model, so a month that failed to load can still be stepped back from.
                            nextEnabled: model.monthsBack > 0,
                            onPrevious: model.previousMonth, onNext: model.nextMonth
                        )
                        .frame(maxWidth: .infinity)
                    }
                    if state.history.enough {
                        content(state)
                    } else {
                        NotEnoughHistory(
                            history: state.history, spent: state.summary.expense,
                            title: state.isCurrentMonth
                                ? "Spent so far this month"
                                : "Spent in \(formatDate(state.period.startDate, "MMMM", calendar: .zenith))"
                        )
                    }
                }
                Section {
                    NavigationLink("Budgets", value: Route.budgets)
                    NavigationLink("People", value: Route.people)
                    NavigationLink("Categories", value: Route.categories)
                }
            }
            .listRowBackground(colors.surfaceRaised)
        }
        .scrollContentBackground(.hidden)
        .background(colors.surface)
        .navigationTitle("Insights")
        .reloadsFromStore(
            id: [model.monthsBack.description, preferences.monthStartDay.description, preferences.weekStart.rawValue]
        ) { store in
            await model.load(from: store, monthStartDay: preferences.monthStartDay, weekStart: preferences.weekStart)
        }
    }

    @ViewBuilder
    private func content(_ state: InsightsState) -> some View {
        cashFlow(state)
        Section {
            if state.summary.expense == 0 {
                Text("Nothing spent in this month.").zenithStyle(.body)
            } else {
                DailySpendChart(daily: state.daily, period: state.period)
                Text(DailySpendChart.summary(state.daily, in: state.period, grouping: grouping))
                    .zenithStyle(.caption)
                    // The chart's own label already says it.
                    .accessibilityHidden(true)
            }
        } header: {
            header("Day by day")
        }
        if state.history.trendReady(today: state.today, calendar: .zenith) {
            trend(state)
        }
        Section {
            if state.shares.isEmpty {
                Text("Nothing spent in this month.").zenithStyle(.body)
            } else {
                ShareChart(shares: state.shares)
            }
        } header: {
            header("Where it went")
        }
        if !state.weeks.isEmpty {
            Section {
                WeeklyChart(weeks: state.weeks, shares: state.shares)
            } header: {
                header("Week by week")
            }
        }
        budgetHealth(state)
        sharedMoney(state)
    }

    private func cashFlow(_ state: InsightsState) -> some View {
        let calendar = Calendar.zenith
        let start = state.period.startDate
        let end = state.isCurrentMonth
            ? state.today : calendar.date(byAdding: .day, value: -1, to: state.period.endDate) ?? start
        return Section {
            stack {
                figure("Net, \(formatDate(start, "d MMM", calendar: calendar)) to \(formatDate(end, "d MMM", calendar: calendar))") {
                    AmountText(paise: state.summary.net, signed: true, style: .heading)
                }
                figure("Spent per day") { AmountText(paise: state.spentPerDay, style: .heading) }
            }
            if let kept = state.keptText {
                Text(kept).zenithStyle(.caption)
            }
            stack {
                flow("Income", state.summary.income, symbol: "arrow.up.right", tint: colors.positive)
                flow("Expenses", state.summary.expense, symbol: "arrow.down.right", tint: colors.negative)
            }
        } header: {
            header("Cash flow")
        }
    }

    private func trend(_ state: InsightsState) -> some View {
        let spent = state.trend.months.last?.expense ?? 0
        // A past month is already complete, so there is nothing to project.
        let projection = state.isCurrentMonth ? state.trend.projection : nil
        let difference = (projection ?? spent) - state.trend.fiveMonthAverage
        return Section {
            VStack(alignment: .leading, spacing: ZenithSpacing.space1) {
                Text(projection.map { "On pace for ~\(money($0)) this month" }
                    ?? "\(money(spent)) in \(formatDate(state.period.startDate, "MMMM", calendar: .zenith))")
                    .zenithStyle(.bodyStrong)
                Text("\(money(abs(difference))) \(difference >= 0 ? "above" : "below") your 5-month average (dashed)")
                    .zenithStyle(.caption)
            }
            TrendChart(trend: state.trend, projection: projection)
        } header: {
            header("Spending trend")
        }
    }

    private func budgetHealth(_ state: InsightsState) -> some View {
        let budgets = state.budgets
        let worst = InsightsState.worst(budgets.categories)
        let onTrack = budgets.categories.count { $0.status == .onTrack }
        return Section {
            if let overall = budgets.overall {
                BudgetGauge(line: overall, pace: budgets.pace)
            } else if budgets.categories.isEmpty {
                Text("No budgets for this month.").zenithStyle(.body)
            }
            ForEach(worst, id: \.categoryId) { line in
                BudgetLineRow(
                    name: line.categoryId.flatMap { state.names.categories[$0] } ?? "Uncategorized",
                    spent: line.spent, limit: line.limit, pace: budgets.pace,
                    status: line.status == .over ? "\(money(-line.left)) over" : "Nearing · \(money(line.left)) left",
                    tone: line.status == .over ? .negative : .caution
                )
            }
            if onTrack > 0 {
                Text("\(onTrack) \(worst.isEmpty ? "" : "more ")on track").zenithStyle(.body)
            }
            NavigationLink("All budgets", value: Route.budgets)
        } header: {
            header("Budget health")
        }
    }

    private func sharedMoney(_ state: InsightsState) -> some View {
        Section {
            stack {
                figure("Owed to you") {
                    AmountText(paise: state.shared.owedToYou, signed: true, tone: .positive, style: .heading)
                }
                figure("You owe") {
                    AmountText(paise: -state.shared.youOwe, signed: true, tone: .negative, style: .heading)
                }
            }
            if !state.shared.oldestFirst.isEmpty {
                Text("Oldest first").zenithStyle(.caption)
            }
            ForEach(state.shared.oldestFirst.prefix(Self.oldestShown)) { line in
                NavigationLink(value: Route.payeeDetails(line.payeeId)) {
                    stack {
                        Avatar(name: line.name).accessibilityHidden(true)
                        VStack(alignment: .leading) {
                            Text(line.net > 0 ? "\(line.name) owes you" : "You owe \(line.name)").zenithStyle(.bodyStrong)
                            if let since = line.oldestOpenAt.map(Date.init(millis:)) {
                                Text(age(since, today: state.today)).zenithStyle(.caption)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        AmountText(paise: line.net, signed: true, tone: line.net > 0 ? .positive : .negative)
                    }
                }
            }
        } header: {
            header("Shared money")
        }
    }

    private func age(_ since: Date, today: Date) -> String {
        let calendar = Calendar.zenith
        let days = max(calendar.dateComponents(
            [.day], from: calendar.startOfDay(for: since), to: calendar.startOfDay(for: today)
        ).day ?? 0, 0)
        return "\(days) \(days == 1 ? "day" : "days") · since \(dayLabel(since, today: today, calendar: calendar))"
    }

    private func money(_ paise: Int64) -> String { MoneyFormatter.format(paise, grouping: grouping).text }

    /// Side by side until text is accessibility-sized.
    private func stack(@ViewBuilder _ content: () -> some View) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: ZenithSpacing.space2))
            : AnyLayout(HStackLayout(spacing: ZenithSpacing.space3))
        return layout { content() }
    }

    private func figure(_ title: String, @ViewBuilder _ amount: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: ZenithSpacing.space1) {
            Text(title).zenithStyle(.caption)
            amount()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func flow(_ title: String, _ paise: Int64, symbol: String, tint: Color) -> some View {
        HStack(spacing: ZenithSpacing.space2) {
            Image(systemName: symbol).foregroundStyle(tint).accessibilityHidden(true)
            figure(title) { AmountText(paise: paise) }
        }
        .accessibilityElement(children: .combine)
    }

    private func header(_ title: String) -> some View {
        Text(title).zenithStyle(.subheading).textCase(nil).accessibilityAddTraits(.isHeader)
    }
}

/// Before there is enough to compare: the figure so far and what unlocks next.
private struct NotEnoughHistory: View {
    let history: History
    let spent: Int64
    let title: String
    @Environment(Router.self) private var router

    var body: some View {
        Section {
            ContentUnavailableView {
                Label("Not enough history yet", systemImage: "chart.bar")
            } description: {
                Text("Trends and comparisons need a few more entries before they say anything true.")
            } actions: {
                Button("Add a transaction") { router.addRequest = .new }
                    .buttonStyle(.bordered)
            }
            VStack(alignment: .leading, spacing: ZenithSpacing.space1) {
                Text(title).zenithStyle(.caption)
                AmountText(paise: spent, style: .display)
                Text(history.entries == 1 ? "1 entry" : "\(history.entries) entries").zenithStyle(.caption)
            }
            .accessibilityElement(children: .combine)
        }
        Section {
            locked("Category breakdown", "Needs \(History.entriesNeeded) entries · \(history.toGo) to go")
            locked("Spending trend", "Needs \(History.entriesNeeded) entries over 2 weeks")
            locked("Compared with last month", "Needs one full month")
        } header: {
            Text("Unlocks as you add entries").zenithStyle(.subheading).textCase(nil)
        }
    }

    private func locked(_ title: String, _ needs: String) -> some View {
        HStack(spacing: ZenithSpacing.space3) {
            Image(systemName: "lock").accessibilityLabel("Locked")
            VStack(alignment: .leading) {
                Text(title).zenithStyle(.bodyStrong)
                Text(needs).zenithStyle(.caption)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
