import SwiftUI

/// Named styles from the design canvas, in Work Sans. Every size scales with Dynamic Type.
enum ZenithTextStyle: CaseIterable {
    case display, heading, subheading, body, bodyStrong, numeric, caption

    private var spec: (size: CGFloat, lineHeight: CGFloat, tracking: CGFloat, face: String, base: Font.TextStyle) {
        switch self {
        case .display: (40, 46, -0.8, Self.medium, .largeTitle)
        case .heading: (24, 30, -0.3, Self.semiBold, .title2)
        case .subheading: (18, 26, 0, Self.semiBold, .headline)
        case .body: (15, 22, 0, Self.regular, .body)
        case .bodyStrong, .numeric: (15, 22, 0, Self.semiBold, .body)
        case .caption: (12, 16, 0, Self.medium, .caption)
        }
    }

    // PostScript names of the variable font's named instances.
    static let regular = "WorkSans-Regular"
    static let medium = "WorkSansRoman-Medium"
    static let semiBold = "WorkSansRoman-SemiBold"

    var fontName: String { spec.face }
    var size: CGFloat { spec.size }
    var tracking: CGFloat { spec.tracking }
    var relativeTo: Font.TextStyle { spec.base }

    /// Space to add between lines to reach the canvas line height. Work Sans sets lines at 1.17 em.
    var lineSpacing: CGFloat { max(0, spec.lineHeight - spec.size * 1.17) }

    /// Work Sans figures are lining by default, so amount styles only need to be made tabular.
    var font: Font {
        let font = Font.custom(fontName, size: size, relativeTo: relativeTo)
        return self == .display || self == .numeric ? font.monospacedDigit() : font
    }
}

private struct ZenithTextModifier: ViewModifier {
    @Environment(\.zenithColors) private var colors
    @ScaledMetric private var lineSpacing: CGFloat
    private let style: ZenithTextStyle

    init(style: ZenithTextStyle) {
        self.style = style
        _lineSpacing = ScaledMetric(wrappedValue: style.lineSpacing, relativeTo: style.relativeTo)
    }

    func body(content: Content) -> some View {
        content
            .font(style.font)
            .tracking(style.tracking)
            .lineSpacing(lineSpacing)
            .foregroundStyle(style == .caption ? colors.inkMuted : colors.ink)
    }
}

extension View {
    /// Font, tracking, line spacing and text colour of a Zenith style. Caption is muted.
    func zenithStyle(_ style: ZenithTextStyle) -> some View {
        modifier(ZenithTextModifier(style: style))
    }
}
