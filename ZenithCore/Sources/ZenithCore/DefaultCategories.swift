import Foundation

/// The categories a new install starts with. Their ids are fixed so that a second device does not seed its own
/// copies once sync exists. Never change one.
public enum DefaultCategories {
    public static let uncategorizedExpense = id(1)
    public static let uncategorizedIncome = id(2)

    public static let all: [Category] = [
        category(1, "Uncategorized", "TAG", "#9E9E9E", .expense, isDefault: true),
        category(2, "Uncategorized", "TAG", "#9E9E9E", .income, isDefault: true),
        category(3, "Food", "DINE", "#FF7043", .expense),
        category(4, "Transport", "COMMUTE", "#42A5F5", .expense),
        category(5, "Utilities", "BILL", "#7E57C2", .expense),
        category(6, "Misc", "MORE", "#66BB6A", .expense),
        category(7, "Salary", "💰", "#4CAF50", .income),
        category(8, "Bonus", "🎁", "#FF9800", .income),
    ]

    private static func category(
        _ number: UInt8, _ name: String, _ emoji: String, _ colorHex: String, _ type: TxnType, isDefault: Bool = false
    ) -> Category {
        Category(
            id: id(number), name: name, emoji: emoji, colorHex: colorHex, txnType: type,
            sortOrder: Int(number) - 1, isDefault: isDefault
        )
    }

    private static func id(_ number: UInt8) -> UUID {
        UUID(uuid: (0x5A, 0x4E, 0x54, 0x48, 0, 0, 0x40, 0, 0x80, 0, 0, 0, 0, 0, 0, number))
    }
}
