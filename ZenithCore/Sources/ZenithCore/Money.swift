import Foundation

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

/// Amounts are `Int64` paise everywhere. Integer arithmetic only: no floating point touches money.
public enum MoneyFormatter {
    /// `signed` adds a leading + to gains; losses always get U+2212.
    public static func format(_ paise: Int64, signed: Bool = false, grouping: NumberFormat = .indian) -> FormattedMoney {
        let sign = paise < 0 ? "−" : (signed && paise > 0 ? "+" : "")
        // `magnitude` rather than `abs`, which traps on Int64.min.
        let magnitude = paise.magnitude
        let cents = magnitude % 100
        return FormattedMoney(
            sign: sign,
            whole: group(String(magnitude / 100), grouping),
            cents: cents == 0 ? nil : twoDigits(cents)
        )
    }

    /// Typed rupees to paise, ignoring grouping commas. Nil unless it is above zero with at most two decimals.
    /// `decimalSeparator` is what the keyboard's decimal key types. Where that is a comma, it is not grouping.
    public static func parse(_ input: String, decimalSeparator: String) -> Int64? {
        parse(decimalSeparator == "," ? input.replacingOccurrences(of: ",", with: ".") : input)
    }

    public static func parse(_ input: String) -> Int64? {
        let text = input.trimmingPrefix(while: \.isWhitespace).reversed()
            .trimmingPrefix(while: \.isWhitespace).reversed()
            .filter { $0 != "," }
        let parts = String(text).split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count <= 2 else { return nil }
        let whole = parts[0]
        let decimals = parts.count == 2 ? parts[1] : ""
        // Twelve whole digits keeps the paise well inside an Int64.
        guard whole.count <= 12, decimals.count <= 2, !(whole.isEmpty && decimals.isEmpty),
              (whole + decimals).allSatisfy({ ("0"..."9").contains($0) }),
              let paise = Int64(whole + decimals + String(repeating: "0", count: 2 - decimals.count)),
              paise > 0
        else { return nil }
        return paise
    }

    /// Paise as the plain text a field is prefilled with: no symbol, no grouping.
    public static func plain(_ paise: Int64) -> String {
        let magnitude = paise.magnitude
        let cents = magnitude % 100
        return (paise < 0 ? "-" : "") + String(magnitude / 100) + (cents == 0 ? "" : ".\(twoDigits(cents))")
    }

    /// Short form for axes and tight labels, e.g. 24.3k. Rounds half-up.
    public static func compact(_ paise: Int64) -> String {
        let magnitude = paise.magnitude
        // Each unit's size in paise.
        let units: [(size: UInt64, suffix: String)] = [
            (100, ""), (100_000, "k"), (100_000_000, "M"), (100_000_000_000, "B"),
        ]
        var unit = units.lastIndex { magnitude >= $0.size } ?? 0
        // The value in the unit's smallest shown step: whole rupees, or tenths of k, M and B.
        func steps() -> UInt64 {
            let step = unit == 0 ? units[0].size : units[unit].size / 10
            return (magnitude + step / 2) / step
        }
        var value = steps()
        // 999.5 rounds up to 1000, so it moves to the next unit.
        if value >= (unit == 0 ? 1000 : 10_000), unit < units.count - 1 {
            unit += 1
            value = steps()
        }
        let number = unit == 0 ? "\(value)" : "\(value / 10)" + (value % 10 == 0 ? "" : ".\(value % 10)")
        return (paise < 0 && value != 0 ? "−" : "") + number + units[unit].suffix
    }

    private static func twoDigits(_ cents: UInt64) -> String {
        cents < 10 ? "0\(cents)" : "\(cents)"
    }

    // Indian: the last three digits, then pairs (1,07,070). International: threes (107,070).
    static func group(_ whole: String, _ format: NumberFormat) -> String {
        guard whole.count > 3 else { return whole }
        let size = format == .indian ? 2 : 3
        var head = Substring(whole.dropLast(3))
        var groups = [String(whole.suffix(3))]
        while !head.isEmpty {
            groups.insert(String(head.suffix(size)), at: 0)
            head = head.dropLast(size)
        }
        return groups.joined(separator: ",")
    }
}
