import SwiftUI
import Testing
@testable import Zenith

/// Port of the Android `ContrastTest` and `ZenithColorsTest`.
@MainActor
struct ZenithColorsTests {
    private static let palettes: [(String, ZenithColors)] = [
        ("light", .light), ("dark", .dark), ("mono", .mono), ("mono dark", .monoDark),
    ]

    private func luminance(_ color: Color) -> Float {
        let c = color.resolve(in: EnvironmentValues())
        return 0.2126 * c.linearRed + 0.7152 * c.linearGreen + 0.0722 * c.linearBlue
    }

    private func ratio(_ a: Color, _ b: Color) -> Float {
        let (x, y) = (luminance(a), luminance(b))
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    @Test func textColoursMeetAA() {
        var failures: [String] = []
        for (name, c) in Self.palettes {
            let text = [
                ("ink", c.ink), ("muted", c.inkMuted), ("positive", c.positive), ("negative", c.negative),
                ("caution", c.caution), ("link", c.link), ("gold", c.goldAccent),
            ]
            let surfaces = [("surface", c.surface), ("raised", c.surfaceRaised), ("sunken", c.surfaceSunken)]
            var pairs = text.flatMap { fg, f in surfaces.map { bg, b in ("\(fg) on \(bg)", f, b) } }
            pairs += c.avatarTints.enumerated().map { ("tint \($0.offset + 1)", $0.element.fg, $0.element.bg) }
            pairs.append(("button text", c.onStrong, c.primaryStrong))
            pairs.append(("selected tab", c.link, c.avatarTints[0].bg))
            pairs += StatusTone.allCases.map { tone in
                let chip = tone.chipColors(c)
                return ("chip \(tone)", chip.text, chip.fill)
            }
            failures += pairs.filter { ratio($0.1, $0.2) < 4.5 }.map { "\(name): \($0.0) \(ratio($0.1, $0.2))" }
        }
        #expect(failures == [])
    }

    // Bars, lines and share segments are graphics: WCAG asks 3:1 against what they sit on.
    @Test func chartColoursStandOut() {
        var failures: [String] = []
        for (name, c) in Self.palettes {
            for (index, colour) in c.chartColors.enumerated() {
                for background in [c.surface, c.surfaceRaised] where ratio(colour, background) < 3 {
                    failures.append("\(name): c\(index + 1) \(ratio(colour, background))")
                }
            }
        }
        #expect(failures == [])
    }

    @Test(arguments: [
        (ZenithPalette.colour, false, false, false), (.colour, true, true, false),
        (.monochrome, false, false, true), (.monochrome, true, true, true),
    ])
    func paletteSelection(palette: ZenithPalette, dark: Bool, isDark: Bool, isMono: Bool) {
        let colors = ZenithColors.palette(palette, dark: dark)
        #expect(colors.isDark == isDark)
        #expect(colors.isMono == isMono)
    }
}
