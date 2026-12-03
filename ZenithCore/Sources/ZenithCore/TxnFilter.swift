/// Which kinds of transaction a list shows.
public enum TxnFilter: CaseIterable, Sendable {
    case all, income, expense, owesYou, youOwe, settlements

    public func matches(_ transaction: Transaction) -> Bool {
        switch self {
        case .all: true
        case .income: transaction.type == .income
        case .expense: transaction.type == .expense
        case .owesYou: transaction.type == .dueTo
        case .youOwe: transaction.type == .dueFrom
        case .settlements: transaction.type == .settlementFrom || transaction.type == .settlementTo
        }
    }
}
