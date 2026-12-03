import SwiftUI
import ZenithCore

/// What new entries of each kind start with.
struct DefaultCategoryScreen: View {
    @State private var categories: [ZenithCore.Category] = []
    @State private var failed = false
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.zenithColors) private var colors

    var body: some View {
        @Bindable var preferences = preferences
        Form {
            Group {
                if failed { StaleNotice() }
                section("Spending", .expense, $preferences.defaultExpenseCategory)
                section("Income", .income, $preferences.defaultIncomeCategory)
            }
            .listRowBackground(colors.surfaceRaised)
        }
        .scrollContentBackground(.hidden)
        .background(colors.surface)
        .navigationTitle("Default category")
        .reloadsFromStore { store in
            do {
                categories = try await store.categories()
                failed = false
            } catch {
                failed = true
            }
        }
    }

    private func section(_ title: String, _ type: TxnType, _ selection: Binding<CategoryPreference?>) -> some View {
        // The built-in one is what no choice means.
        let fixed = categories.filter { $0.txnType == type && !$0.isDeleted && !$0.isDefault }
        // A category archived or merged since it was chosen reads as the built-in one, which is what it gives.
        let shown = Binding<CategoryPreference?>(
            get: {
                if case .fixed(let id) = selection.wrappedValue, !fixed.contains(where: { $0.id == id }) { return nil }
                return selection.wrappedValue
            },
            set: { selection.wrappedValue = $0 }
        )
        return Section(title) {
            Picker(title, selection: shown) {
                Text("Uncategorized (built in)").tag(CategoryPreference?.none)
                Text("The one chosen last").tag(CategoryPreference?.some(.lastUsed))
                ForEach(fixed) { Text($0.name).tag(CategoryPreference?.some(.fixed($0.id))) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        }
    }
}
