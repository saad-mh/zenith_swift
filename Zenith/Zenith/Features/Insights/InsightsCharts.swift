import Charts
import SwiftUI
import ZenithCore

// Floating point is only used to place marks; every figure shown is formatted from the paise.
// Each chart is one accessibility element with a spoken summary, and has its figures written next to it.

private func rupees(_ paise: Int64) -> Double { Double(paise) / 100 }

private func spoken(_ paise: Int64, _ grouping: NumberFormat) -> String {
    MoneyFormatter.format(paise, grouping: grouping).spoken
}

/// Spending on each day of the period so far.
struct DailySpendChart: View {
    let daily: [Int64]
    let days: Int
    @Environment(\.zenithColors) private var colors
    @Environment(\.numberGrouping) private var grouping

    var body: some View {
        Chart(Array(daily.enumerated()), id: \.offset) { day, paise in
            BarMark(x: .value("Day", day + 1), y: .value("Spent", rupees(paise)))
                .foregroundStyle(colors.chartColors[0])
        }
        .chartXScale(domain: 0...(days + 1))
        .chartYAxis(.hidden)
        .frame(height: 96)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Spending per day. \(Self.summary(daily, grouping: grouping))")
    }

    static func summary(_ daily: [Int64], grouping: NumberFormat) -> String {
        guard let most = daily.max(), most > 0, let day = daily.firstIndex(of: most) else { return "Nothing spent." }
        return "Most on day \(day + 1): \(MoneyFormatter.format(most, grouping: grouping).text)."
    }
}

/// Six months of spending. The shown month is darker and outlined to its projection; the dashed rule is the average.
struct TrendChart: View {
    let trend: MonthTrend
    let projection: Int64?
    @Environment(\.zenithColors) private var colors
    @Environment(\.numberGrouping) private var grouping

    private var labels: [String] { trend.months.map { formatDate($0.period.startDate, "MMM", calendar: .zenith) } }

    var body: some View {
        let labels = labels
        Chart {
            ForEach(Array(trend.months.enumerated()), id: \.offset) { index, month in
                let current = index == trend.months.count - 1
                if current, let projection, projection > month.expense {
                    BarMark(x: .value("Month", labels[index]), y: .value("Projected", rupees(projection)), stacking: .unstacked)
                        .foregroundStyle(colors.chartColors[0].opacity(0.25))
                        .annotation(position: .top) { Text("est.").zenithStyle(.caption) }
                }
                BarMark(x: .value("Month", labels[index]), y: .value("Spent", rupees(month.expense)), stacking: .unstacked)
                    .foregroundStyle(colors.chartColors[current ? 0 : 2])
            }
            RuleMark(y: .value("Average", rupees(trend.fiveMonthAverage)))
                .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [8, 6]))
                .foregroundStyle(colors.ink)
        }
        .chartYAxis(.hidden)
        .frame(height: 180)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary(labels))
    }

    private func summary(_ labels: [String]) -> String {
        let months = zip(labels, trend.months).map { "\($0) \(spoken($1.expense, grouping))" }.joined(separator: ". ")
        let estimate = projection.map { " Projected \(spoken($0, grouping))." } ?? ""
        return "Monthly spending. \(months). Five month average \(spoken(trend.fiveMonthAverage, grouping)).\(estimate)"
    }
}

/// The month's spending by category, as a ring with the figures listed under it.
struct ShareChart: View {
    let shares: [CategoryShare]
    @Environment(\.zenithColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let total = max(shares.reduce(0) { $0 + $1.amount }, 1)
        Chart(Array(shares.enumerated()), id: \.element.id) { index, share in
            SectorMark(angle: .value(share.name, rupees(share.amount)), innerRadius: .ratio(0.6), angularInset: 1.5)
                .foregroundStyle(colors.chartColors[index % colors.chartColors.count])
                // Numbered, so a slice is told apart without its colour.
                .annotation(position: .overlay) {
                    Text("\(index + 1)").font(.caption2.bold()).foregroundStyle(colors.surface)
                }
        }
        .frame(height: 180)
        .accessibilityHidden(true)
        ForEach(Array(shares.enumerated()), id: \.element.id) { index, share in
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
            layout {
                SeriesKey(index: index, name: share.name)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(ProgressTrack.percent(Double(share.amount) / Double(total))).zenithStyle(.caption)
                AmountText(paise: share.amount)
            }
            .accessibilityElement(children: .combine)
        }
    }
}

/// The number and colour a category has in the ring and the weekly bars.
struct SeriesKey: View {
    let index: Int
    let name: String
    @Environment(\.zenithColors) private var colors

    var body: some View {
        HStack(spacing: ZenithSpacing.space2) {
            Text("\(index + 1)")
                .font(.caption2.bold())
                .foregroundStyle(colors.surface)
                .frame(minWidth: 18, minHeight: 18)
                .background(colors.chartColors[index % colors.chartColors.count], in: .circle)
                .accessibilityHidden(true)
            Text(name).zenithStyle(.body)
        }
    }
}

/// Each week's spending, stacked by category, with the weeks written out under it.
struct WeeklyChart: View {
    let weeks: [WeekSpend]
    let shares: [CategoryShare]
    @Environment(\.zenithColors) private var colors
    @Environment(\.numberGrouping) private var grouping

    var body: some View {
        Chart {
            ForEach(weeks) { week in
                ForEach(Array(week.amounts.enumerated()), id: \.offset) { index, paise in
                    if paise > 0 {
                        BarMark(x: .value("Week", label(week)), y: .value("Spent", rupees(paise)))
                            .foregroundStyle(colors.chartColors[index % colors.chartColors.count])
                            .annotation(position: .overlay) {
                                Text("\(index + 1)").font(.caption2.bold()).foregroundStyle(colors.surface)
                            }
                    }
                }
            }
        }
        .chartYAxis(.hidden)
        .frame(height: 180)
        .accessibilityHidden(true)
        ForEach(weeks) { week in
            VStack(alignment: .leading, spacing: ZenithSpacing.space1) {
                HStack {
                    Text("Week of \(label(week))").zenithStyle(.body)
                    Spacer()
                    AmountText(paise: week.total)
                }
                Text(breakdown(week)).zenithStyle(.caption)
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func label(_ week: WeekSpend) -> String { formatDate(week.start, "d MMM", calendar: .zenith) }

    private func breakdown(_ week: WeekSpend) -> String {
        zip(shares, week.amounts).filter { $1 > 0 }
            .map { "\($0.name) \(MoneyFormatter.format($1, grouping: grouping).text)" }
            .joined(separator: " · ")
    }
}

/// The overall budget as a gauge: how much of it is spent, against how much of the month is gone.
struct BudgetGauge: View {
    let line: BudgetLine
    let pace: Double
    @Environment(\.zenithColors) private var colors
    @Environment(\.numberGrouping) private var grouping

    var body: some View {
        let ratio = line.limit > 0 ? Double(line.spent) / Double(line.limit) : 0
        let money = { (paise: Int64) in MoneyFormatter.format(paise, grouping: grouping).text }
        VStack(spacing: ZenithSpacing.space2) {
            Gauge(value: min(max(ratio, 0), 1)) {
                Text("Budget")
            } currentValueLabel: {
                Text(ProgressTrack.percent(ratio))
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .tint(line.status == .over ? colors.negative : colors.chartColors[0])
            .scaleEffect(1.5)
            .frame(width: 96, height: 96)
            Text("\(money(line.spent)) of \(money(line.limit))\(line.status == .over ? " · Over budget" : "")")
                .zenithStyle(.body)
            Text("\(ProgressTrack.percent(pace)) of the month gone").zenithStyle(.caption)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}
