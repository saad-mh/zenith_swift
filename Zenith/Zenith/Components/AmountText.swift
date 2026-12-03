import SwiftUI
import ZenithCore

enum AmountTone {
    case neutral, positive, negative
}

/// Amount in paise as ₹ with the grouping from preferences, a true minus and muted cents.
/// The sign is always in the text, so the tone is never the only signal.
struct AmountText: View {
    let paise: Int64
    var signed = false
    var tone = AmountTone.neutral
    var style = ZenithTextStyle.numeric
    @Environment(\.zenithColors) private var colors
    @Environment(\.numberGrouping) private var grouping

    var body: some View {
        let money = MoneyFormatter.format(paise, signed: signed, grouping: grouping)
        let cents = Text(money.cents.map { ".\($0)" } ?? "").foregroundStyle(colors.inkMuted)
        Text("\(Text(verbatim: "\(money.sign)₹\(money.whole)"))\(cents)")
            .foregroundStyle(color)
            .zenithStyle(style)
            // An amount is never broken across lines; it shrinks instead.
            .lineLimit(1)
            .minimumScaleFactor(0.4)
            .accessibilityLabel(money.spoken)
    }

    private var color: Color {
        switch tone {
        case .neutral: colors.ink
        case .positive: colors.positive
        case .negative: colors.negative
        }
    }
}

#if DEBUG
struct AmountTextSamples: View {
    var body: some View {
        AmountText(paise: 10_707_050, style: .display)
        AmountText(paise: 1_200_000, signed: true, tone: .positive)
        AmountText(paise: -42_050, tone: .negative)
    }
}

#Preview("AmountText") {
    PreviewVariants { AmountTextSamples() }
}
#endif
