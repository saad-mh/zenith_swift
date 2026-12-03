import Combine
import SwiftUI
import ZenithCore

extension EnvironmentValues {
    /// The app's store. Nil only in previews.
    @Entry var zenithStore: ZenithStore?
    /// How amounts are grouped, from preferences.
    @Entry var numberGrouping = NumberFormat.indian
}

extension Calendar {
    /// Gregorian whatever the device uses, in the device's time zone: what periods and day labels are built with.
    nonisolated static var zenith: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }
}

private struct StoreReload<ID: Hashable>: ViewModifier {
    @Environment(\.zenithStore) private var store
    @Environment(\.scenePhase) private var scenePhase
    @State private var dayChanges = 0
    let id: ID
    let load: (ZenithStore) async -> Void

    func body(content: Content) -> some View {
        // Also restarted on coming back to the app and at midnight: "today" may be another day.
        content
            .task(id: Key(id: id, active: scenePhase == .active, day: dayChanges)) {
                guard let store else { return }
                for await _ in await store.changes() { await load(store) }
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
                dayChanges += 1
            }
    }

    private struct Key: Hashable {
        let id: ID
        let active: Bool
        let day: Int
    }
}

extension View {
    /// Loads when the view appears, after every write to the store, and when `id` changes.
    func reloadsFromStore(id: some Hashable = 0, _ load: @escaping (ZenithStore) async -> Void) -> some View {
        modifier(StoreReload(id: id, load: load))
    }
}
