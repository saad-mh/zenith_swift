import Foundation

/// Which category new entries start with.
public enum CategoryPreference: Hashable, Sendable {
    /// The one chosen last.
    case lastUsed
    case fixed(UUID)
}

/// The category a new entry starts with. `categories` are the usable ones of its kind. A preference that
/// no longer applies, or none, gives the built-in default.
public func preferredCategory(_ preference: CategoryPreference?, categories: [Category], history: [Transaction]) -> UUID? {
    let usable = Set(categories.map(\.id))
    // Settlements and transfers are filed automatically, so they say nothing about what was chosen.
    let chosenByHand: Set<TxnType> = [.expense, .income, .dueTo, .dueFrom]
    let wanted: UUID? = switch preference {
    case .lastUsed:
        history
            .filter { chosenByHand.contains($0.type) && $0.categoryId.map(usable.contains) == true }
            .max { $0.createdAt < $1.createdAt }?.categoryId
    case .fixed(let id): usable.contains(id) ? id : nil
    case nil: nil
    }
    return wanted ?? categories.first(where: \.isDefault)?.id
}
