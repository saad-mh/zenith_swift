import Foundation
import Observation

enum AppTab: Hashable {
    case overview, insights, settings
}

/// Every screen a tab can push.
enum Route: Hashable {
    case budgets
    case transactions
    case people
    case payeeDetails(UUID)
    case categories
    case settings(SettingsPage)
}

enum SettingsPage: CaseIterable {
    case appearance, monthStart, weekStarts, split, accounts, defaultCategory, licences

    var title: String {
        switch self {
        case .appearance: "Appearance"
        case .monthStart: "Month starts on"
        case .weekStarts: "Week starts on"
        case .split: "Default split"
        case .accounts: "Accounts"
        case .defaultCategory: "Default category"
        case .licences: "Licences"
        }
    }
}

/// What the Add sheet was opened for.
enum AddRequest: Hashable, Identifiable {
    case new
    case edit(UUID)
    /// Copies that transaction into a new one.
    case repeating(UUID)

    var id: Self { self }

    var title: String {
        switch self {
        case .new: "Add transaction"
        case .edit: "Edit transaction"
        case .repeating: "Repeat transaction"
        }
    }
}

/// Lets any screen open the Add sheet, which the shell presents.
@Observable
final class Router {
    var tab = AppTab.overview
    var addRequest: AddRequest?
    /// An unsaved new entry, kept while the sheet is closed.
    // shortcut: memory only, so a draft is lost if the process dies; persist it if that matters.
    var draft: AddForm?
    /// Counts saved entries, for the haptic.
    var saves = 0
}
