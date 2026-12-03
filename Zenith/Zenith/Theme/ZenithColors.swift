import SwiftUI

/// Background and foreground of one avatar tint (slot t1..t4).
struct AvatarTint {
    let bg: Color
    let fg: Color
}

enum ZenithPalette: String, CaseIterable {
    case colour, monochrome
}

enum AppearanceMode: String, CaseIterable {
    case system, light, dark

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

/// Brand tokens for one palette. Values are copied from the Android `Color.kt`.
/// `avatarTints` holds t1..t4 and `chartColors` holds c1..c6.
struct ZenithColors {
    var isDark = false
    var isMono = false
    let surface, surfaceRaised, surfaceSunken, border: Color
    let ink, inkMuted: Color
    let primary, primaryStrong, focusRing, goldAccent: Color
    let positive, negative, caution, link: Color
    let onStrong, scrim: Color
    let avatarTints: [AvatarTint]
    let chartColors: [Color]

    static func palette(_ palette: ZenithPalette, dark: Bool) -> ZenithColors {
        switch palette {
        case .colour: dark ? .dark : .light
        case .monochrome: dark ? .monoDark : .mono
        }
    }

    static let light = ZenithColors(
        surface: Color(hex: 0xFFFFFF), surfaceRaised: Color(hex: 0xF7F6F4),
        surfaceSunken: Color(hex: 0xEFEDEA), border: Color(hex: 0xE1DCE6),
        ink: Color(hex: 0x241F2B), inkMuted: Color(hex: 0x6D6877),
        primary: Color(hex: 0x777FCF), primaryStrong: Color(hex: 0x5A5FB0),
        focusRing: Color(hex: 0x5A5FB0), goldAccent: Color(hex: 0x84652B),
        positive: Color(hex: 0x1F7A4F), negative: Color(hex: 0xB8433A),
        caution: Color(hex: 0x9C5A0A), link: Color(hex: 0x5A5FB0),
        onStrong: Color(hex: 0xFFFFFF), scrim: Color(hex: 0x241F2B, opacity: 0x80 / 255),
        avatarTints: tints((0xE7E8F7, 0x464B9A), (0xF1E9D8, 0x6E5420), (0xEBE7EF, 0x241F2B), (0xDCEFE5, 0x17603D)),
        chartColors: colors(0x5A5FB0, 0x8A6A2E, 0x7C82CC, 0x9C5A0A, 0x1F7A4F, 0x6D6877)
    )

    static let dark = ZenithColors(
        isDark: true,
        surface: Color(hex: 0x17131C), surfaceRaised: Color(hex: 0x211C28),
        surfaceSunken: Color(hex: 0x2D2735), border: Color(hex: 0x38303F),
        ink: Color(hex: 0xF4F1EC), inkMuted: Color(hex: 0xA9A3B4),
        primary: Color(hex: 0x8A91DC), primaryStrong: Color(hex: 0x5A5FB0),
        focusRing: Color(hex: 0xA7ACF0), goldAccent: Color(hex: 0xD9B86F),
        positive: Color(hex: 0x5FC590), negative: Color(hex: 0xF0897F),
        caution: Color(hex: 0xE5A85A), link: Color(hex: 0xA7ACF0),
        onStrong: Color(hex: 0xFFFFFF), scrim: Color(hex: 0x060409, opacity: 0xA8 / 255),
        avatarTints: tints((0x2B2D52, 0xC3C7F7), (0x3A3020, 0xE8C985), (0x2D2736, 0xECE8F1), (0x1F3B2E, 0x93DCB4)),
        chartColors: colors(0x8A91DC, 0xD9B86F, 0x6B71C4, 0xA08950, 0xCFD2F5, 0x7C7489)
    )

    static let mono = ZenithColors(
        isMono: true,
        surface: Color(hex: 0xFFFFFF), surfaceRaised: Color(hex: 0xF5F5F4),
        surfaceSunken: Color(hex: 0xEBEBEA), border: Color(hex: 0xDADAD9),
        ink: Color(hex: 0x1B1B1B), inkMuted: Color(hex: 0x636363),
        primary: Color(hex: 0x4A4A4A), primaryStrong: Color(hex: 0x1F1F1F),
        focusRing: Color(hex: 0x1F1F1F), goldAccent: Color(hex: 0x4A4A4A),
        positive: Color(hex: 0x1B1B1B), negative: Color(hex: 0x1B1B1B),
        caution: Color(hex: 0x1B1B1B), link: Color(hex: 0x1F1F1F),
        onStrong: Color(hex: 0xFFFFFF), scrim: Color(hex: 0x141414, opacity: 0x80 / 255),
        avatarTints: tints((0xE3E3E2, 0x1B1B1B), (0xD2D2D1, 0x1B1B1B), (0xECECEB, 0x1B1B1B), (0xC4C4C3, 0x1B1B1B)),
        chartColors: colors(0x1F1F1F, 0x4A4A4A, 0x6E6E6E, 0x3A3A3A, 0x808080, 0x5C5C5C)
    )

    // Not in the design canvas: neutral greys mirroring `mono`.
    static let monoDark = ZenithColors(
        isDark: true, isMono: true,
        surface: Color(hex: 0x151515), surfaceRaised: Color(hex: 0x1E1E1E),
        surfaceSunken: Color(hex: 0x2C2C2C), border: Color(hex: 0x3A3A3A),
        ink: Color(hex: 0xF2F2F2), inkMuted: Color(hex: 0xA8A8A8),
        primary: Color(hex: 0xBDBDBD), primaryStrong: Color(hex: 0xECECEC),
        focusRing: Color(hex: 0xECECEC), goldAccent: Color(hex: 0xBDBDBD),
        positive: Color(hex: 0xF2F2F2), negative: Color(hex: 0xF2F2F2),
        caution: Color(hex: 0xF2F2F2), link: Color(hex: 0xECECEC),
        onStrong: Color(hex: 0x141414), scrim: Color(hex: 0x000000, opacity: 0x99 / 255),
        avatarTints: tints((0x2A2A2A, 0xF2F2F2), (0x333333, 0xF2F2F2), (0x262626, 0xF2F2F2), (0x3D3D3D, 0xF2F2F2)),
        chartColors: colors(0xF0F0F0, 0xB3B3B3, 0x8A8A8A, 0x767676, 0xD4D4D4, 0x9E9E9E)
    )

    private static func tints(_ pairs: (UInt32, UInt32)...) -> [AvatarTint] {
        pairs.map { AvatarTint(bg: Color(hex: $0.0), fg: Color(hex: $0.1)) }
    }

    private static func colors(_ hexes: UInt32...) -> [Color] {
        hexes.map { Color(hex: $0) }
    }
}

extension Color {
    /// sRGB from `0xRRGGBB`.
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}
