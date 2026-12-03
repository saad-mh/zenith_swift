import SwiftUI

/// Three tabs, each with its own stack, and the Add transaction accessory above the tab bar.
struct AppShell: View {
    @State private var router = Router()

    var body: some View {
        TabView(selection: $router.tab) {
            Tab("Overview", systemImage: "house", value: .overview) {
                TabStack { OverviewScreen() }
            }
            Tab("Insights", systemImage: "chart.pie", value: .insights) {
                TabStack { InsightsPlaceholder() }
            }
            Tab("Settings", systemImage: "gearshape", value: .settings) {
                TabStack { SettingsPlaceholder() }
            }
        }
        .tabViewBottomAccessory {
            Button {
                router.addRequest = .new
            } label: {
                // Sized on the label, so the whole accessory is the tap target.
                Label("Add transaction", systemImage: "plus")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(.rect)
                    // The accessory has a fixed height: past this size the words are cut off.
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            }
        }
        .sheet(item: $router.addRequest) { AddPlaceholder(request: $0) }
        .environment(router)
    }
}

private struct TabStack<Root: View>: View {
    @ViewBuilder let root: Root

    var body: some View {
        NavigationStack {
            root.navigationDestination(for: Route.self) { RouteDestination(route: $0) }
        }
    }
}

#Preview {
    AppShell().zenithTheme().environment(AppPreferences())
}
