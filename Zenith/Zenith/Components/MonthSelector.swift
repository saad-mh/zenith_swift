import SwiftUI

/// Previous and next buttons around a month label such as "Oct 2026".
/// Pass `nextEnabled: false` on the current month.
struct MonthSelector: View {
    let label: String
    var nextEnabled = true
    let onPrevious: () -> Void
    let onNext: () -> Void
    var onLabelTap: (() -> Void)?
    @Environment(\.zenithColors) private var colors

    var body: some View {
        HStack(spacing: ZenithSpacing.space1) {
            step("Previous month", "chevron.left", onPrevious)
            if let onLabelTap {
                Button(action: onLabelTap) {
                    title.padding(.horizontal, ZenithSpacing.space2).frame(minHeight: 44).contentShape(.rect)
                }
                .accessibilityHint("Choose month")
            } else {
                title
            }
            step("Next month", "chevron.right", onNext).disabled(!nextEnabled)
        }
        // Borderless, so each button keeps its own tap target inside a List row.
        .buttonStyle(.borderless)
        .padding(.horizontal, ZenithSpacing.space1)
        .background(colors.surfaceSunken, in: .capsule)
    }

    private var title: some View {
        Text(label).zenithStyle(.bodyStrong).multilineTextAlignment(.center)
    }

    private func step(_ name: String, _ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(name, systemImage: symbol)
                .labelStyle(.iconOnly)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(.rect)
        }
    }
}

#if DEBUG
struct MonthSelectorSamples: View {
    var body: some View {
        MonthSelector(label: "Oct 2026", onPrevious: {}, onNext: {})
        MonthSelector(label: "Dec 2026", nextEnabled: false, onPrevious: {}, onNext: {}, onLabelTap: {})
    }
}

#Preview("MonthSelector") {
    PreviewVariants { MonthSelectorSamples() }
}
#endif
