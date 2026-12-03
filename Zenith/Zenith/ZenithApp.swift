import SwiftData
import SwiftUI

@main
struct ZenithApp: App {
    private let container: ModelContainer

    init() {
        // Stopping is the safe failure: deleting the store to get going again would lose the user's money records.
        do {
            container = try ZenithContainer.make()
            try ZenithStore.seedIfNeeded(container.mainContext)
        } catch {
            fatalError("Could not open the Zenith store: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            AppShell()
                .zenithTheme()
        }
        .modelContainer(container)
    }
}
