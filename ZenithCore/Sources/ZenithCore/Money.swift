/// An amount split so the UI can mute the cents. `sign` is "", "+" or U+2212.
public struct FormattedMoney: Equatable, Sendable {
    public let sign: String
    public let whole: String
    public let cents: String?

    public var text: String { "\(sign)₹\(whole)" + (cents.map { ".\($0)" } ?? "") }

    /// What VoiceOver reads.
    public var spoken: String {
        let lead = switch sign {
        case "−": "minus "
        case "+": "plus "
        default: ""
        }
        let paise = cents.flatMap { Int($0) }.map { " and \($0) paise" } ?? ""
        return "\(lead)rupees \(whole)\(paise)"
    }
}

public enum MoneyFormatter {
    /// Amounts are paise. `signed` adds a leading + to gains; losses always get U+2212.
    public static func format(_ paise: Int64, signed: Bool = false) -> FormattedMoney {
        let sign = paise < 0 ? "−" : (signed && paise > 0 ? "+" : "")
        // `magnitude` rather than `abs`, which traps on Int64.min.
        let magnitude = paise.magnitude
        let cents = magnitude % 100
        return FormattedMoney(
            sign: sign,
            whole: groupIndian(String(magnitude / 100)),
            cents: cents == 0 ? nil : (cents < 10 ? "0\(cents)" : "\(cents)")
        )
    }

    // Indian grouping: the last three digits, then pairs. 107070 -> 1,07,070
    private static func groupIndian(_ whole: String) -> String {
        guard whole.count > 3 else { return whole }
        var head = Substring(whole.dropLast(3))
        var groups = [String(whole.suffix(3))]
        while !head.isEmpty {
            groups.insert(String(head.suffix(2)), at: 0)
            head = head.dropLast(2)
        }
        return groups.joined(separator: ",")
    }
}
