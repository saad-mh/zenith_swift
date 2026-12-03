/// The keypad's amount: one figure, or figures joined by + and -, such as "120+45.50-10".
public enum AmountExpression {
    public static let backspace = "⌫"
    public static let plus = "+"
    public static let minus = "-"

    private static let maxWholeDigits = 9
    private static let maxTerms = 10
    /// The largest total one entry can hold, in paise.
    private static let maxTotal: Int64 = 99_999_999_999

    private static func isOperator(_ c: Character) -> Bool { c == "+" || c == "-" }

    private static func terms(_ amount: String) -> [String] {
        amount.split(omittingEmptySubsequences: false, whereSeparator: isOperator).map(String.init)
    }

    /// The amount after one keypad press. Presses that would make an unreadable amount are ignored.
    public static func typeKey(_ current: String, _ key: String) -> String {
        if key == backspace { return String(current.dropLast()) }
        if key == plus || key == minus {
            guard let last = current.last else { return current }
            if isOperator(last) { return current.dropLast() + key }
            return terms(current).count >= maxTerms ? current : current + key
        }
        let term = terms(current).last!
        let head = current.dropLast(term.count)
        if key == "." { return term.contains(".") ? current : head + (term.isEmpty ? "0" : term) + "." }
        let next = term == "0" ? key : term + key
        let parts = next.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
        let decimals = parts.count == 2 ? parts[1].count : 0
        return parts[0].count > maxWholeDigits || decimals > 2 ? current : head + next
    }

    /// Whether more than a single figure has been typed.
    public static func isSum(_ amount: String) -> Bool { amount.contains(where: isOperator) }

    private static func termPaise(_ term: String) -> Int64? {
        if let paise = MoneyFormatter.parse(term) { return paise }
        return term.contains("0") && term.allSatisfy { $0 == "0" || $0 == "." } ? 0 : nil
    }

    /// The total in paise, which may be zero or below. Nil while the text is not a complete sum.
    private static func total(_ amount: String) -> Int64? {
        let signs: [Character] = ["+"] + amount.filter(isOperator)
        var sum: Int64 = 0
        for (sign, figure) in zip(signs, terms(amount)) {
            guard let paise = termPaise(figure) else { return nil }
            let (result, overflow) = sum.addingReportingOverflow(sign == "-" ? -paise : paise)
            if overflow { return nil }
            sum = result
        }
        return sum
    }

    /// The amount to save: a complete sum above zero and within the limit, else nil.
    public static func evaluate(_ amount: String) -> Int64? {
        total(amount).flatMap { (1...maxTotal).contains($0) ? $0 : nil }
    }

    /// What is wrong with the typed amount, or nil when it can be saved.
    public static func problem(_ amount: String) -> String? {
        if let last = amount.last, isOperator(last) { return "Finish the sum" }
        guard let total = total(amount) else { return "Enter an amount" }
        if total <= 0 { return isSum(amount) ? "The total must be above zero" : "Enter an amount" }
        return total > maxTotal ? "That total is too large" : nil
    }

    /// The typed amount grouped, with a true minus, keeping a trailing point or sign as typed.
    public static func display(_ amount: String, grouping: NumberFormat = .indian) -> String {
        let operators = Array(amount.filter(isOperator))
        var text = ""
        for (index, figure) in terms(amount).enumerated() {
            // Nothing is shown after a trailing sign until a figure is typed.
            if index == 0 || !figure.isEmpty { text += displayTerm(figure, grouping) }
            if index < operators.count { text += operators[index] == "-" ? " − " : " + " }
        }
        while text.last == " " { text.removeLast() }
        return text
    }

    private static func displayTerm(_ term: String, _ grouping: NumberFormat) -> String {
        let parts = term.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
        let rupees = Int64(parts[0]) ?? 0
        let grouped = MoneyFormatter.format(rupees * 100, grouping: grouping).whole
        return parts.count == 2 ? "\(grouped).\(parts[1])" : grouped
    }
}
