import SwiftUI

enum StatusTone: CaseIterable {
    case positive, negative, caution, neutral

    /// Chip fill and text: green, red and yellow. Monochrome stays grey.
    func chipColors(_ colors: ZenithColors) -> (fill: Color, text: Color) {
        if colors.isMono || self == .neutral { return (colors.surfaceSunken, colors.ink) }
        let hex: (UInt32, UInt32) = switch self {
        case .positive: colors.isDark ? (0x1E4632, 0xA8E8C6) : (0xD7F0E2, 0x145C39)
        case .caution: colors.isDark ? (0x4D4012, 0xFFE38A) : (0xFFE99A, 0x594300)
        default: colors.isDark ? (0x57231F, 0xFFC2BC) : (0xFBDAD7, 0x8F241C)
        }
        return (Color(hex: hex.0), Color(hex: hex.1))
    }

    fileprivate var symbol: String? {
        switch self {
        case .positive: "checkmark.circle"
        case .negative: "exclamationmark.circle"
        case .caution: "clock"
        case .neutral: nil
        }
    }
}

/// Status as words, with an icon. Colour is never the only signal.
struct StatusTag: View {
    let text: String
    let tone: StatusTone
    @Environment(\.zenithColors) private var colors

    var body: some View {
        let chip = tone.chipColors(colors)
        HStack(spacing: ZenithSpacing.space1) {
            if let symbol = tone.symbol {
                Image(systemName: symbol).accessibilityHidden(true)
            }
            Text(text)
        }
        .font(ZenithTextStyle.caption.font)
        .foregroundStyle(chip.text)
        .padding(.horizontal, ZenithSpacing.space2)
        .padding(.vertical, ZenithSpacing.space1)
        .background(chip.fill, in: .rect(cornerRadius: ZenithRadius.small))
        .accessibilityElement(children: .combine)
    }
}

#if DEBUG
struct StatusTagSamples: View {
    var body: some View {
        StatusTag(text: "Settled", tone: .positive)
        StatusTag(text: "You owe", tone: .negative)
        StatusTag(text: "Owes you", tone: .caution)
        StatusTag(text: "Shared", tone: .neutral)
    }
}

#Preview("StatusTag") {
    PreviewVariants { StatusTagSamples() }
}
#endif
