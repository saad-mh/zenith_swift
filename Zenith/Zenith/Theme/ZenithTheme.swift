import SwiftUI

extension EnvironmentValues {
    @Entry var zenithColors: ZenithColors = .light
}

private struct ZenithTheme: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    let palette: ZenithPalette

    func body(content: Content) -> some View {
        let colors = ZenithColors.palette(palette, dark: colorScheme == .dark)
        content
            .environment(\.zenithColors, colors)
            // `link`, not `primary`: native controls draw the tint as text, and `primary` is below 4.5:1.
            .tint(colors.link)
    }
}

extension View {
    /// Applies the Zenith palette to this view tree. Mode and palette will come from preferences (#13).
    func zenithTheme(mode: AppearanceMode = .system, palette: ZenithPalette = .colour) -> some View {
        modifier(ZenithTheme(palette: palette))
            .preferredColorScheme(mode.colorScheme)
    }
}
