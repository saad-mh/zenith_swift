#if DEBUG
import SwiftUI

/// Every token of every palette, light and dark.
struct SwatchScreen: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                ForEach(ZenithPalette.allCases, id: \.self) { palette in
                    PaletteCard(name: "\(palette.rawValue) light", colors: .palette(palette, dark: false))
                    PaletteCard(name: "\(palette.rawValue) dark", colors: .palette(palette, dark: true))
                }
            }
            .padding()
        }
        .navigationTitle("Swatches")
    }
}

private struct PaletteCard: View {
    let name: String
    let colors: ZenithColors

    private var tokens: [(String, Color)] {
        [
            ("surface", colors.surface), ("surfaceRaised", colors.surfaceRaised),
            ("surfaceSunken", colors.surfaceSunken), ("border", colors.border),
            ("ink", colors.ink), ("inkMuted", colors.inkMuted),
            ("primary", colors.primary), ("primaryStrong", colors.primaryStrong),
            ("focusRing", colors.focusRing), ("goldAccent", colors.goldAccent),
            ("positive", colors.positive), ("negative", colors.negative),
            ("caution", colors.caution), ("link", colors.link),
            ("onStrong", colors.onStrong), ("scrim", colors.scrim),
        ] + colors.chartColors.enumerated().map { ("c\($0.offset + 1)", $0.element) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(name).font(.headline)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96))], spacing: 8) {
                ForEach(tokens, id: \.0) { token, color in
                    VStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 6)
                            .fill(color)
                            .strokeBorder(colors.border)
                            .frame(height: 32)
                        Text(token).font(.caption2).foregroundStyle(colors.inkMuted)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            HStack {
                ForEach(Array(colors.avatarTints.enumerated()), id: \.offset) { index, tint in
                    Text("t\(index + 1)")
                        .font(.caption)
                        .foregroundStyle(tint.fg)
                        .padding(8)
                        .background(tint.bg, in: .circle)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .foregroundStyle(colors.ink)
        .background(colors.surface, in: .rect(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(colors.border))
    }
}

#Preview {
    NavigationStack { SwatchScreen() }
}
#endif
