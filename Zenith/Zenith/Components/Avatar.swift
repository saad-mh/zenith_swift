import SwiftUI

enum AvatarSize {
    case small, medium, large

    var diameter: CGFloat {
        switch self {
        case .small: 24
        case .medium: 40
        case .large: 48
        }
    }

    var textStyle: ZenithTextStyle { self == .small ? .caption : .bodyStrong }
}

/// Initial in a tinted circle. The tint is picked from the name, so a person keeps the same colour.
struct Avatar: View {
    let name: String
    var size = AvatarSize.medium
    @Environment(\.zenithColors) private var colors
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    var body: some View {
        let tint = colors.avatarTints[Self.tintIndex(name)]
        Text(Self.initial(name))
            .font(size.textStyle.font)
            .foregroundStyle(tint.fg)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .frame(width: size.diameter * scale, height: size.diameter * scale)
            .background(tint.bg, in: .circle)
            .accessibilityLabel(name)
    }

    /// Java's `String.hashCode`, so a name gets the same tint as on Android. `hashValue` changes every launch.
    static func tintIndex(_ name: String) -> Int {
        let hash = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().utf16
            .reduce(Int32(0)) { $0 &* 31 &+ Int32($1) }
        return Int(((hash % 4) + 4) % 4)
    }

    static func initial(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).first?.uppercased() ?? "?"
    }
}

/// Overlapping avatars, with a "+N" chip for anyone past `maxVisible`.
struct AvatarStack: View {
    let names: [String]
    var size = AvatarSize.small
    var maxVisible = 3
    @Environment(\.zenithColors) private var colors
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    var body: some View {
        HStack(spacing: -8 * scale) {
            ForEach(Array(names.prefix(maxVisible).enumerated()), id: \.offset) { _, name in
                Avatar(name: name, size: size).overlay(Circle().stroke(colors.surfaceRaised, lineWidth: 2))
            }
            if names.count > maxVisible {
                let hidden = names.count - maxVisible
                Text("+\(hidden)")
                    .font(size.textStyle.font)
                    .foregroundStyle(colors.inkMuted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .frame(width: size.diameter * scale, height: size.diameter * scale)
                    .background(colors.surfaceSunken, in: .circle)
                    .overlay(Circle().stroke(colors.surfaceRaised, lineWidth: 2))
                    .accessibilityLabel("\(hidden) more")
            }
        }
    }
}

#if DEBUG
struct AvatarSamples: View {
    var body: some View {
        HStack {
            Avatar(name: "Asha", size: .small)
            Avatar(name: "Bilal")
            Avatar(name: "Chitra", size: .large)
            AvatarStack(names: ["Asha", "Bilal", "Chitra", "Dev", "Esha"])
        }
    }
}

#Preview("Avatar") {
    PreviewVariants { AvatarSamples() }
}
#endif
