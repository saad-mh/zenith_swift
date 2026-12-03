import SwiftData
import SwiftUI

@main
struct ZenithApp: App {
    private let container: ModelContainer
    @State private var preferences: AppPreferences
    @State private var store: ZenithStore?

    init() {
        let launch = LaunchOptions()
        _preferences = State(initialValue: AppPreferences(defaults: launch.defaults))
        // Stopping is the safe failure: deleting the store to get going again would lose the user's money records.
        do {
            container = try ZenithContainer.make(inMemory: launch.inMemory)
            try ZenithStore.seedIfNeeded(container.mainContext)
            #if DEBUG
            if launch.sampleData { try SampleData.insert(into: container.mainContext) }
            #endif
        } catch {
            fatalError("Could not open the Zenith store: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if let store {
                    AppShell().environment(\.zenithStore, store)
                } else {
                    Color.clear.task { store = await ZenithStore.open(container) }
                }
            }
            .zenithTheme(mode: preferences.appearanceMode, palette: preferences.palette)
            .environment(\.numberGrouping, preferences.numberFormat)
            .environment(preferences)
        }
        .modelContainer(container)
    }
}

/// What UI tests ask for with launch arguments, so they never touch the real data. Debug builds only.
private struct LaunchOptions {
    var inMemory = false
    var sampleData = false
    var defaults = UserDefaults.standard

    init() {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        sampleData = arguments.contains("-sample-data")
        inMemory = sampleData || arguments.contains("-empty-data")
        if inMemory {
            let suite = "ui-testing"
            UserDefaults.standard.removePersistentDomain(forName: suite)
            defaults = UserDefaults(suiteName: suite) ?? .standard
        }
        #endif
    }
}
