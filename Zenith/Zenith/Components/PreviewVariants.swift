#if DEBUG
import SwiftUI

/// The same samples in light, dark, mono and the largest text size, for previews.
struct PreviewVariants<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                variant(.light, .light)
                variant(.dark, .dark)
                variant(.mono, .light)
                variant(.light, .light).dynamicTypeSize(.accessibility5)
            }
        }
    }

    private func variant(_ colors: ZenithColors, _ scheme: ColorScheme) -> some View {
        VStack(alignment: .leading, spacing: ZenithSpacing.space3) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(ZenithSpacing.space4)
            .background(colors.surface)
            .environment(\.zenithColors, colors)
            .environment(\.colorScheme, scheme)
            .tint(colors.link)
    }
}
#endif
