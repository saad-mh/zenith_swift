import ZenithCore

extension TxnTag {
    var tone: StatusTone {
        switch self {
        case .shared: .neutral
        case .owesYou: .caution
        case .youOwe: .negative
        case .settled: .positive
        }
    }
}

extension TxnItemRow {
    /// The row for a list item. `category` and `categoryIcon` override the item's own.
    init(item: TxnItem, category: String? = nil, categoryIcon: String? = nil, caption: String? = nil) {
        self.init(
            title: item.title, detail: category ?? item.detail, amount: item.signedAmount,
            people: item.people, category: category ?? item.category, categoryIcon: categoryIcon ?? item.categoryIcon,
            tag: item.tag?.rawValue, tagTone: item.tag?.tone ?? .neutral, caption: caption
        )
    }
}
