import Foundation

/// Someone who shares a bill.
public enum Participant: Hashable, Sendable {
    case you
    case payee(UUID)
}

/// One line of a bill and who shares it, in the order they were picked.
public struct SplitItem: Hashable, Sendable {
    public var amount: Int64
    public let participants: [Participant]

    public init(amount: Int64, participants: [Participant]) {
        self.amount = amount
        var seen = Set<Participant>()
        self.participants = participants.filter { seen.insert($0).inserted }
    }
}

/// What each other person owes. The user's share is the total minus these, so every split adds up
/// exactly and odd paise stay with the user. Nil means the figures don't fit the total.
public enum Split {
    public static func equal(_ total: Int64, others: [UUID]) -> [UUID: Int64] {
        let people = Set(others)
        let each = total / Int64(people.count + 1)
        return Dictionary(uniqueKeysWithValues: people.map { ($0, each) })
    }

    public static func custom(_ total: Int64, amounts: [UUID: Int64]) -> [UUID: Int64]? {
        fits(total, amounts.values) ? amounts : nil
    }

    /// Each item is shared by its participants. Whatever the items leave over (tax, tip) is shared by all.
    public static func byItems(_ total: Int64, others: [UUID], items: [SplitItem]) -> [UUID: Int64]? {
        guard fits(total, items.map(\.amount)), items.allSatisfy({ !$0.participants.isEmpty }) else { return nil }
        var owed = equal(total - items.reduce(0) { $0 + $1.amount }, others: others)
        for item in items {
            let count = Int64(item.participants.count)
            let each = item.amount / count
            // If the user isn't on the item, the odd paise go to the first person on it.
            var odd = item.participants.contains(.you) ? 0 : item.amount - each * count
            for case .payee(let person) in item.participants {
                owed[person, default: 0] += each + odd
                odd = 0
            }
        }
        return owed
    }

    /// None negative, and together no more than `total`. Subtracting cannot overflow where adding could.
    private static func fits(_ total: Int64, _ amounts: some Sequence<Int64>) -> Bool {
        var left = total
        for amount in amounts {
            guard amount >= 0, amount <= left else { return false }
            left -= amount
        }
        return left >= 0
    }
}

/// One person's part of a request message.
public struct Owed: Hashable, Sendable {
    public var name: String
    public var amount: Int64

    public init(name: String, amount: Int64) {
        self.name = name
        self.amount = amount
    }
}

/// A message asking for money back, to hand to the share sheet. With a UPI ID it carries a `upi://`
/// link; the amount is filled in only when everyone owes the same. Nothing is paid inside the app.
public func paymentRequest(
    _ owed: [Owed], about: String, upiId: String, payeeName: String, grouping: NumberFormat = .indian
) -> String {
    let lines = owed.map { "\($0.name): \(MoneyFormatter.format($0.amount, grouping: grouping).text)" }
        .joined(separator: "\n")
    let message = "Your share of \(about):\n\(lines)"
    let id = upiId.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !id.isEmpty else { return message }
    // The set Java's URLEncoder leaves alone, so links match Android's.
    let plain = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-*_")
    func encode(_ value: String) -> String { value.addingPercentEncoding(withAllowedCharacters: plain) ?? "" }
    let amounts = Set(owed.map(\.amount))
    let amount = amounts.count == 1 ? "&am=\(MoneyFormatter.plain(amounts.first!))" : ""
    let name = payeeName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? id : payeeName
    return "\(message)\nPay: upi://pay?pa=\(encode(id))&pn=\(encode(name))\(amount)&cu=INR&tn=\(encode(about))"
}
