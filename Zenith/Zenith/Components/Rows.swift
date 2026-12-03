import SwiftUI
import ZenithCore

/// A transaction in a `List`: who or what, a line about it, the signed amount and an optional date.
/// Wrap it in a `Button` or `NavigationLink` to make it tappable.
struct TxnItemRow: View {
    let title: String
    let detail: String
    /// Paise, negative for money out or owed by you.
    let amount: Int64
    var people: [String] = []
    let category: String
    var categoryIcon: String?
    /// "Shared", "Owes you", "You owe" or "Settled".
    var tag: String?
    var tagTone = StatusTone.neutral
    var caption: String?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // Side by side until text is accessibility-sized, then stacked so nothing is squeezed.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: ZenithSpacing.space2))
            : AnyLayout(HStackLayout(spacing: ZenithSpacing.space3))
        layout {
            // Entries with people show who; the rest show their category.
            if people.count > 1 {
                AvatarStack(names: people, maxVisible: 2)
            } else if let person = people.first {
                Avatar(name: person)
            } else {
                CategoryIcon(key: categoryIcon, name: category)
            }
            VStack(alignment: .leading, spacing: ZenithSpacing.space1) {
                Text(title).zenithStyle(.bodyStrong)
                if let tag { StatusTag(text: tag, tone: tagTone) }
                if !detail.isEmpty { Text(detail).zenithStyle(.caption) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing) {
                AmountText(paise: amount, signed: true, tone: amount > 0 ? .positive : .neutral)
                if let caption { Text(caption).zenithStyle(.caption) }
            }
            // The amount takes its width first, so it is not shrunk while the title column has room to give.
            .layoutPriority(1)
        }
        .accessibilityElement(children: .combine)
    }
}

/// One budget: name and percent, the bar with the even-pace tick, then spend against limit and status.
struct BudgetLineRow: View {
    let name: String
    let spent: Int64
    let limit: Int64
    /// Share of the month gone, 0 to 1.
    let pace: Double
    /// The words carry the meaning, e.g. "On track · ₹400 left".
    let status: String
    let tone: StatusTone
    @Environment(\.zenithColors) private var colors
    @Environment(\.numberGrouping) private var grouping

    var body: some View {
        let ratio = limit > 0 ? Double(spent) / Double(limit) : 0
        VStack(alignment: .leading, spacing: ZenithSpacing.space1) {
            HStack {
                Text(name).zenithStyle(.bodyStrong)
                Spacer()
                Text(ProgressTrack.percent(ratio)).zenithStyle(.numeric)
            }
            ProgressTrack(
                progress: ratio,
                // Name, spend and status are written beside the bar, so it only adds the pace.
                label: "Even pace is \(Int(pace * 100))%",
                paceTick: pace,
                fill: tone == .negative ? colors.negative : tone == .caution ? colors.caution : nil
            )
            Text("\(MoneyFormatter.format(spent, grouping: grouping).text) of \(MoneyFormatter.format(limit, grouping: grouping).text)")
                .zenithStyle(.caption)
            StatusTag(text: status, tone: tone)
        }
        .accessibilityElement(children: .combine)
    }
}

/// `Section` header for one day's entries: the day and that day's total.
struct DayHeader: View {
    let label: String
    var total: Int64?

    var body: some View {
        HStack {
            Text(label).textCase(.uppercase).zenithStyle(.caption)
            Spacer()
            if let total { AmountText(paise: total, signed: true, style: .caption) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

#if DEBUG
struct TxnItemRowSamples: View {
    var body: some View {
        TxnItemRow(title: "Groceries", detail: "Food · Cash", amount: -42_050, category: "Food", categoryIcon: "DINE")
        TxnItemRow(
            title: "Dinner", detail: "your share ₹300 · Asha owes ₹300", amount: -60_000, people: ["Asha"],
            category: "Food", tag: "Shared", caption: "19 Oct"
        )
        TxnItemRow(
            title: "Asha paid you", detail: "Bank", amount: 30_000, people: ["Asha"], category: "Food",
            tag: "Settled", tagTone: .positive
        )
    }
}

struct BudgetLineRowSamples: View {
    var body: some View {
        BudgetLineRow(
            name: "Food", spent: 360_000, limit: 800_000, pace: 0.5, status: "On track · ₹4,400 left", tone: .positive
        )
        BudgetLineRow(name: "Fun", spent: 230_000, limit: 200_000, pace: 0.5, status: "₹300 over", tone: .negative)
    }
}

struct DayHeaderSamples: View {
    var body: some View {
        DayHeader(label: "Today", total: -102_050)
        DayHeader(label: "19 Oct")
    }
}

#Preview("TxnItemRow") {
    PreviewVariants { TxnItemRowSamples() }
}

#Preview("BudgetLineRow") {
    PreviewVariants { BudgetLineRowSamples() }
}

#Preview("DayHeader") {
    PreviewVariants { DayHeaderSamples() }
}
#endif
