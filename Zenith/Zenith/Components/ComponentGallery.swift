#if DEBUG
import SwiftUI

/// Every shared component, in the current theme.
struct ComponentGallery: View {
    @Environment(\.zenithColors) private var colors

    var body: some View {
        List {
            Group {
                Section("AmountText") { AmountTextSamples() }
                Section("Avatar") { AvatarSamples() }
                Section("StatusTag") { StatusTagSamples() }
                Section("ProgressTrack") { ProgressTrackSamples() }
                Section("MonthSelector") { MonthSelectorSamples() }
                Section("CategoryIcon") { CategoryIconSamples() }
                Section { TxnItemRowSamples() } header: { DayHeaderSamples() }
                Section("BudgetLineRow") { BudgetLineRowSamples() }
            }
            .listRowBackground(colors.surfaceRaised)
        }
        .scrollContentBackground(.hidden)
        .background(colors.surface)
        .navigationTitle("Components")
    }
}

#Preview {
    NavigationStack { ComponentGallery() }.zenithTheme()
}
#endif
