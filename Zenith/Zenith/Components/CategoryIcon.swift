import SwiftUI

/// One icon a category can have. `key` is what is stored and exported, shared with Android: never change it.
struct CategoryIconOption {
    let key: String
    let label: String
    let symbol: String

    static let all: [CategoryIconOption] = [
        .init(key: "TAG", label: "Tag", symbol: "tag"),
        .init(key: "DINE", label: "Food", symbol: "fork.knife"),
        .init(key: "COMMUTE", label: "Transport", symbol: "bus"),
        .init(key: "BILL", label: "Bills", symbol: "doc.text"),
        .init(key: "MORE", label: "Other", symbol: "ellipsis"),
        .init(key: "💰", label: "Money", symbol: "banknote"),
        .init(key: "🎁", label: "Gift", symbol: "gift"),
        .init(key: "GROCERIES", label: "Groceries", symbol: "cart"),
        .init(key: "SHOPPING", label: "Shopping", symbol: "bag"),
        .init(key: "HOME", label: "Home", symbol: "house"),
        .init(key: "HEALTH", label: "Health", symbol: "heart"),
        .init(key: "EDUCATION", label: "Education", symbol: "graduationcap"),
        .init(key: "TRAVEL", label: "Travel", symbol: "airplane"),
        .init(key: "FUN", label: "Entertainment", symbol: "movieclapper"),
        .init(key: "COFFEE", label: "Coffee", symbol: "cup.and.saucer"),
        .init(key: "FITNESS", label: "Fitness", symbol: "dumbbell"),
        .init(key: "PETS", label: "Pets", symbol: "pawprint"),
        .init(key: "PHONE", label: "Phone", symbol: "iphone"),
        .init(key: "SAVINGS", label: "Savings", symbol: "indianrupeesign.circle"),
        .init(key: "WORK", label: "Work", symbol: "briefcase"),
    ]

    static func named(_ key: String?) -> CategoryIconOption? {
        all.first { $0.key == key }
    }

    /// Drawn when `key` is not in the set: a stored emoji is shown as it is; anything else (no key, or a
    /// key from a newer version) becomes the name's initial.
    static func fallbackGlyph(key: String?, name: String) -> String {
        if let key, !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           !key.contains(where: { $0.isLetter || $0.isNumber }) {
            return key
        }
        return Avatar.initial(name)
    }
}

/// A category's icon in a tinted tile. Decorative: the name is always written beside it.
struct CategoryIcon: View {
    let key: String?
    let name: String
    @Environment(\.zenithColors) private var colors
    @ScaledMetric(relativeTo: .body) private var side: CGFloat = 40

    var body: some View {
        let tint = colors.avatarTints[Avatar.tintIndex(name)]
        Group {
            if let option = CategoryIconOption.named(key) {
                Image(systemName: option.symbol)
            } else {
                Text(CategoryIconOption.fallbackGlyph(key: key, name: name))
            }
        }
        .font(ZenithTextStyle.bodyStrong.font)
        .foregroundStyle(tint.fg)
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .frame(width: side, height: side)
        .background(tint.bg, in: .rect(cornerRadius: ZenithRadius.medium))
        .accessibilityHidden(true)
    }
}

#if DEBUG
struct CategoryIconSamples: View {
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 80))]) {
            ForEach(CategoryIconOption.all, id: \.key) { CategoryIcon(key: $0.key, name: $0.label) }
            CategoryIcon(key: "FROM_THE_FUTURE", name: "coffee")
            CategoryIcon(key: "🏷️", name: "Labels")
        }
    }
}

#Preview("CategoryIcon") {
    PreviewVariants { CategoryIconSamples() }
}
#endif
