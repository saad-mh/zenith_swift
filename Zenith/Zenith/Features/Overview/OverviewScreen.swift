import Charts
import SwiftUI
import ZenithCore

struct OverviewScreen: View {
    @State private var model = OverviewModel()
    @Environment(AppPreferences.self) private var preferences
    @Environment(Router.self) private var router
    @Environment(\.zenithColors) private var colors
    @Environment(\.numberGrouping) private var grouping
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        List {
            Group {
                if let state = model.state {
                    if model.failed {
                        Label("Couldn't refresh. These figures may be out of date.", systemImage: "exclamationmark.triangle")
                            .zenithStyle(.body)
                    }
                    content(state)
                } else if model.failed {
                    ContentUnavailableView(
                        "Couldn't load your records", systemImage: "exclamationmark.triangle",
                        description: Text("Close Zenith and open it again.")
                    )
                }
            }
            .listRowBackground(colors.surfaceRaised)
        }
        .scrollContentBackground(.hidden)
        .background(colors.surface)
        .navigationTitle("Overview")
        .toolbar {
            Button {
                router.tab = .settings
            } label: {
                if preferences.profileName.isEmpty {
                    Image(systemName: "person.crop.circle")
                } else {
                    Avatar(name: preferences.profileName, size: .small)
                }
            }
            .accessibilityLabel("Profile and settings")
        }
        .reloadsFromStore(id: [preferences.monthStartDay.description, grouping.rawValue]) { store in
            await model.load(from: store, monthStartDay: preferences.monthStartDay, grouping: grouping)
        }
    }

    @ViewBuilder
    private func content(_ state: OverviewState) -> some View {
        Section {
            VStack(alignment: .leading, spacing: ZenithSpacing.space1) {
                Text("Net position").zenithStyle(.caption)
                AmountText(paise: state.netPosition.net, style: .display)
                Text(state.netPosition.subtitle(grouping: grouping)).zenithStyle(.caption)
            }
            .accessibilityElement(children: .combine)
        }
        if state.recent.isEmpty {
            FirstRun()
        } else {
            spendSection(state.spend)
            friendsSection(state.shared, nudge: state.nudge)
            ForEach(Array(state.recent.enumerated()), id: \.element.id) { index, day in
                Section {
                    ForEach(day.items) { TxnItemRow(item: $0) }
                } header: {
                    VStack(alignment: .leading, spacing: ZenithSpacing.space2) {
                        if index == 0 { Text("Recent").zenithStyle(.subheading).accessibilityAddTraits(.isHeader) }
                        DayHeader(label: day.label)
                    }
                    .textCase(nil)
                }
            }
        }
        Section {
            NavigationLink("Budgets", value: Route.budgets)
            NavigationLink("Transactions", value: Route.transactions)
            NavigationLink("People", value: Route.people)
        }
    }

    private func spendSection(_ spend: MonthSpend) -> some View {
        let calendar = Calendar.zenith
        let thisMonth = formatDate(spend.period.startDate, "MMMM", calendar: calendar)
        let previous = spend.period.previous(calendar: calendar).startDate
        let lastMonth = formatDate(previous, "MMM", calendar: calendar)
        return Section {
            VStack(alignment: .leading, spacing: ZenithSpacing.space2) {
                VStack(alignment: .leading, spacing: ZenithSpacing.space1) {
                    Text("Spent in \(thisMonth)").zenithStyle(.caption)
                    AmountText(paise: spend.spent, style: .heading)
                    Text(spend.comparison(lastMonthName: lastMonth, grouping: grouping)).zenithStyle(.caption)
                }
                .accessibilityElement(children: .combine)
                CumulativeLine(current: spend.thisSoFar, previous: spend.lastMonth, days: spend.period.days)
                HStack(spacing: ZenithSpacing.space4) {
                    LineKey(label: formatDate(spend.period.startDate, "MMM", calendar: calendar), dashed: false)
                    LineKey(label: lastMonth, dashed: true)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Chart: solid line this month, dashed line \(lastMonth)")
            }
        }
    }

    private func friendsSection(_ shared: SharedBalanceSummary, nudge: Nudge?) -> some View {
        // Side by side until text is accessibility-sized.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: ZenithSpacing.space2))
            : AnyLayout(HStackLayout(alignment: .top, spacing: ZenithSpacing.space2))
        return Section {
            VStack(alignment: .leading, spacing: ZenithSpacing.space2) {
                layout {
                    side("Owed to you · \(people(shared.peopleOwingYou))", shared.owedToYou, tone: .positive)
                    side("You owe · \(people(shared.peopleYouOwe))", -shared.youOwe, tone: .negative)
                }
                HStack(spacing: ZenithSpacing.space1) {
                    Text("Net").zenithStyle(.caption)
                    AmountText(paise: shared.net, signed: true, style: .caption)
                }
                .accessibilityElement(children: .combine)
            }
            if let nudge, let reminder = PayeeReminder.text(for: nudge.line.name, net: nudge.line.net, grouping: grouping) {
                layout {
                    VStack(alignment: .leading, spacing: ZenithSpacing.space1) {
                        Text("\(nudge.line.name) hasn't paid \(MoneyFormatter.format(nudge.line.net, grouping: grouping).text)")
                            .zenithStyle(.body)
                        Text(nudge.pending).zenithStyle(.caption)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    ShareLink("Remind", item: reminder)
                        .buttonStyle(.bordered)
                }
            }
        } header: {
            Text("Between friends").zenithStyle(.subheading).textCase(nil)
        }
    }

    private func side(_ title: String, _ paise: Int64, tone: AmountTone) -> some View {
        VStack(alignment: .leading, spacing: ZenithSpacing.space1) {
            Text(title).zenithStyle(.caption)
            AmountText(paise: paise, signed: true, tone: tone, style: .heading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func people(_ count: Int) -> String { count == 1 ? "1 person" : "\(count) people" }
}

/// Running spend: this month solid, last month dashed.
private struct CumulativeLine: View {
    let current: [Int64]
    let previous: [Int64]
    let days: Int
    @Environment(\.zenithColors) private var colors

    var body: some View {
        Chart {
            line(previous, series: "Last month", color: colors.chartColors[2], style: LineKey.dashedStroke)
            line(current, series: "This month", color: colors.chartColors[0], style: LineKey.solidStroke)
        }
        .chartXScale(domain: 1...max(days, previous.count, 2))
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartLegend(.hidden)
        .frame(height: 64)
        // The figures are written above it.
        .accessibilityHidden(true)
    }

    // Floating point only to place points; no figure is read back from it.
    @ChartContentBuilder
    private func line(_ totals: [Int64], series: String, color: Color, style: StrokeStyle) -> some ChartContent {
        ForEach(Array(totals.enumerated()), id: \.offset) { day, paise in
            LineMark(x: .value("Day", day + 1), y: .value("Spent", Double(paise) / 100), series: .value("Month", series))
                .foregroundStyle(color)
                .lineStyle(style)
        }
        // One day makes no line: on a period's first day, show where it stands.
        if totals.count == 1 {
            PointMark(x: .value("Day", 1), y: .value("Spent", Double(totals[0]) / 100))
                .foregroundStyle(color)
        }
    }
}

/// A short sample of a chart line, drawn the way the chart draws it, then its month.
private struct LineKey: View {
    static let solidStroke = StrokeStyle(lineWidth: 2)
    static let dashedStroke = StrokeStyle(lineWidth: 1.5, dash: [8, 5])

    let label: String
    let dashed: Bool
    @Environment(\.zenithColors) private var colors

    var body: some View {
        HStack(spacing: ZenithSpacing.space2) {
            Path { path in
                path.move(to: CGPoint(x: 0, y: 4))
                path.addLine(to: CGPoint(x: 24, y: 4))
            }
            .stroke(colors.chartColors[dashed ? 2 : 0], style: dashed ? Self.dashedStroke : Self.solidStroke)
            .frame(width: 24, height: 8)
            Text(label).zenithStyle(.caption)
        }
    }
}

/// Before anything is recorded: where to start, and what an entry looks like.
private struct FirstRun: View {
    @Environment(Router.self) private var router

    // Only ever drawn as a labelled example; it is never saved.
    private static let example = TxnItems.of(
        [ZenithCore.Transaction(amount: 42_000, type: .expense, transactedAt: 0, createdAt: 0, note: "Third Wave Coffee")],
        names: TxnNames()
    )[0]

    var body: some View {
        Section {
            ContentUnavailableView {
                Label("Start with one entry", systemImage: "square.and.pencil")
            } description: {
                Text("Log a spend, some income, or money a friend owes you. Zenith adds it up on this device, "
                    + "so there is no bank link or sign-in to set up.")
            } actions: {
                Button("Add your first transaction") { router.addRequest = .new }
                    .buttonStyle(.bordered)
            }
        }
        Section {
            TxnItemRow(item: Self.example, category: "Food", categoryIcon: "DINE", caption: "Today")
        } header: {
            Text("Example · how an entry looks").zenithStyle(.caption).textCase(nil)
        }
        Section {
            NavigationLink("Add an account balance first", value: Route.settings(.accounts))
        }
    }
}
