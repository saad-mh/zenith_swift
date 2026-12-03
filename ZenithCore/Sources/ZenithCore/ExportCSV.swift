import Foundation

/// The spreadsheet export. The columns and escaping are Android's.
public enum ExportCSV {
    public static let header = "date,type,amount,currency,category,payee,account,note\n"

    /// The rows of `transactions` that are not deleted and pass `filter`. `names` should include archived rows.
    public static func rows(
        _ transactions: [Transaction], names: TxnNames, filter: TxnFilter = .all, calendar: Calendar
    ) -> String {
        let formatter = dateFormatter("yyyy-MM-dd'T'HH:mm:ss", calendar: calendar)
        return transactions.filter { !$0.isDeleted && filter.matches($0) }.map { txn in
            [
                dateText(txn.transactedAt, formatter: formatter),
                txn.type.rawValue,
                plainAmount(txn.amount),
                txn.currency,
                txn.categoryId.flatMap { names.categories[$0] } ?? "",
                txn.payeeId.flatMap { names.payees[$0] } ?? "",
                txn.accountId.flatMap { names.accounts[$0] } ?? "",
                txn.note ?? "",
            ].map(field).joined(separator: ",") + "\n"
        }.joined()
    }

    /// Local time as 2026-02-14T09:30:00, with milliseconds only when there are any.
    private static func dateText(_ millis: Int64, formatter: DateFormatter) -> String {
        var fraction = millis % 1000
        if fraction < 0 { fraction += 1000 }
        let seconds = Date(timeIntervalSince1970: TimeInterval((millis - fraction) / 1000))
        let text = formatter.string(from: seconds)
        guard fraction != 0 else { return text }
        var digits = String(format: "%03d", Int(fraction))
        while digits.hasSuffix("0") { digits.removeLast() }
        return "\(text).\(digits)"
    }

    private static func plainAmount(_ paise: Int64) -> String {
        let size = paise.magnitude
        return (paise < 0 ? "-" : "") + String(format: "%llu.%02llu", size / 100, size % 100)
    }

    /// Quotes a field where needed, and stops spreadsheet apps reading a leading = + - @ as a formula.
    // Looks at scalars: "\r\n" is one Character, which would slip past both checks.
    private static func field(_ raw: String) -> String {
        let risky: Set<Unicode.Scalar> = ["=", "+", "-", "@", "\t", "\r"]
        let guarded = raw.unicodeScalars.first.map(risky.contains) == true ? "'" + raw : raw
        let special: Set<Unicode.Scalar> = [",", "\"", "\n", "\r"]
        guard guarded.unicodeScalars.contains(where: special.contains) else { return guarded }
        return "\"" + guarded.replacingOccurrences(of: "\"", with: "\"\"", options: .literal) + "\""
    }
}
