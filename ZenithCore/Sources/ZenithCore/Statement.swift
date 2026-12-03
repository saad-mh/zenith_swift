import Foundation

private let statementEntries = 10

/// A plain-text balance statement to send to `name`, written from the user to them: "you" is the
/// person, "I" is the user. `notes` holds each transaction's note. Newest entries first.
/// `bold` marks the balance and the section heading with WhatsApp's *asterisks*; names and notes are
/// never marked. Dates are absolute: the message may be read long after it is sent.
public func balanceStatement(
    _ name: String, ledger: PayeeLedger, notes: [UUID: String], calendar: Calendar, bold: Bool = false,
    grouping: NumberFormat = .indian
) -> String {
    func strong(_ text: String) -> String { bold ? "*\(text)*" : text }
    // The sign is said in words, so only the magnitude is formatted.
    func money(_ paise: Int64) -> String { MoneyFormatter.format(abs(paise), grouping: grouping).text }
    let balance = switch ledger.direction {
    case .owesYou: "You owe me \(money(ledger.net))."
    case .youOwe: "I owe you \(money(ledger.net))."
    case .settled: "We're all settled."
    }
    let recent = ledger.history.suffix(statementEntries).reversed().map { entry in
        let what = switch entry.type {
        case .dueTo: "You owe"
        case .dueFrom: "I owe"
        case .settlementFrom: "You paid"
        default: "I paid"
        }
        let note = notes[entry.transactionId]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return [
            formatDate(Date(millis: entry.at), "d MMM yyyy", calendar: calendar),
            "\(what) \(money(entry.amount))",
            note,
        ].filter { !$0.isEmpty }.joined(separator: " · ")
    }
    var text = "Hi \(name),\n\(strong(balance))"
    if !recent.isEmpty {
        text += "\n\n\(strong("Recent:"))\n" + recent.joined(separator: "\n")
        let earlier = ledger.history.count - recent.count
        if earlier > 0 { text += "\n(\(earlier) earlier not shown)" }
    }
    return text
}
