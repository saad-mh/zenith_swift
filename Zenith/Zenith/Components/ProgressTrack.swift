import SwiftUI

/// Bar showing `progress` (0 to 1; more fills the bar). `paceTick` marks where even spending would be.
struct ProgressTrack: View {
    let progress: Double
    let label: String
    var paceTick: Double?
    var fill: Color?
    @Environment(\.zenithColors) private var colors
    @ScaledMetric(relativeTo: .body) private var height: CGFloat = 12

    var body: some View {
        let fraction = min(max(progress, 0), 1)
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(colors.surfaceSunken).frame(height: height / 2)
                Capsule().fill(fill ?? colors.primaryStrong)
                    .frame(width: geometry.size.width * fraction, height: height / 2)
                if let paceTick {
                    // A halo in the page colour keeps the tick visible over a filled bar.
                    Rectangle().fill(colors.ink)
                        .frame(width: 2)
                        .padding(.horizontal, 2)
                        .background(colors.surface)
                        .offset(x: geometry.size.width * min(max(paceTick, 0), 1) - 3)
                }
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: height)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue(Self.percent(progress))
    }

    /// Whole percent, rounded down and not capped, so the spoken and written figures agree.
    static func percent(_ ratio: Double) -> String {
        max(ratio, 0).formatted(.percent.precision(.fractionLength(0)).rounded(rule: .towardZero))
    }
}

#if DEBUG
struct ProgressTrackSamples: View {
    var body: some View {
        ProgressTrack(progress: 0.3, label: "Food", paceTick: 0.5)
        ProgressTrack(progress: 0.8, label: "Bills", paceTick: 0.5)
        ProgressTrack(progress: 1.4, label: "Fun")
    }
}

#Preview("ProgressTrack") {
    PreviewVariants { ProgressTrackSamples() }
}
#endif
