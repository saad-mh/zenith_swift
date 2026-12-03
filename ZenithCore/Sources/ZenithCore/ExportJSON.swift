import Foundation

// The `zenith` JSON document Android reads and writes: same names, order and types. Ids in the file are integers
// numbered per table; Android treats 0 as unset, so they start at 1.

public enum ExportFormat {
    public static let name = "zenith"
    public static let version = 1
}

public enum ImportError: Error, Equatable {
    case notAZenithExport
    case newerVersion
    /// Missing or mistyped fields, a repeated id, or a reference to a row the file does not hold.
    case damaged(String)
}

/// Writes the document in pieces, so transactions can be handed over a page at a time. Rows are numbered in id
/// order, which for imported rows is the order of the file they came from, so a round trip changes nothing.
public struct ExportWriter {
    private let write: (String) throws -> Void
    private let categoryIDs: [UUID: Int]
    private let accountIDs: [UUID: Int]
    private let payeeIDs: [UUID: Int]
    private let defaultCategories: [TxnType: Int]
    private var transactionCount = 0

    /// Writes everything up to the first transaction.
    public init(
        categories: [Category], accounts: [Account], payees: [Payee], budgets: [Budget], exportedAt: Int64,
        write: @escaping (String) throws -> Void
    ) throws {
        self.write = write
        // The built-in ones first: their ids are fixed, so id order would put them anywhere.
        let categories = categories.sorted {
            ($0.isDefault ? 0 : 1, $0.isDefault ? $0.sortOrder : 0, $0.id.uuidString)
                < ($1.isDefault ? 0 : 1, $1.isDefault ? $1.sortOrder : 0, $1.id.uuidString)
        }
        let accounts = accounts.sorted { $0.id.uuidString < $1.id.uuidString }
        let payees = payees.sorted { $0.id.uuidString < $1.id.uuidString }
        let budgets = budgets.sorted { $0.id.uuidString < $1.id.uuidString }
        categoryIDs = Self.number(categories.map(\.id))
        accountIDs = Self.number(accounts.map(\.id))
        payeeIDs = Self.number(payees.map(\.id))
        defaultCategories = Dictionary(
            categories.enumerated().filter(\.element.isDefault).map { ($0.element.txnType, $0.offset + 1) }
        ) { first, _ in first }

        try write("{\"format\":\(quoted(ExportFormat.name)),\"version\":\(ExportFormat.version),\"exportedAt\":\(exportedAt)")
        try table("categories", categories.enumerated().map { index, c in
            object([
                ("id", "\(index + 1)"), ("name", quoted(c.name)), ("emoji", quoted(c.emoji)),
                ("colorHex", quoted(c.colorHex)), ("txnType", quoted(c.txnType.rawValue)),
                ("sortOrder", "\(c.sortOrder)"), ("isDefault", "\(c.isDefault)"), ("isDeleted", "\(c.isDeleted)"),
            ])
        })
        try table("accounts", accounts.enumerated().map { index, a in
            object([
                ("id", "\(index + 1)"), ("name", quoted(a.name)), ("type", quoted(a.type.rawValue)),
                ("colorHex", quoted(a.colorHex)), ("emoji", quoted(a.emoji)), ("sortOrder", "\(a.sortOrder)"),
                ("isDeleted", "\(a.isDeleted)"), ("openingBalance", "\(a.openingBalance)"),
            ])
        })
        try table("payees", payees.enumerated().map { index, p in
            object([
                ("id", "\(index + 1)"), ("name", quoted(p.name)), ("avatarUri", nullable(p.avatarUri)),
                ("phone", nullable(p.phone)), ("upiId", nullable(p.upiId)), ("createdAt", "\(p.createdAt)"),
                ("isDeleted", "\(p.isDeleted)"),
            ])
        })
        try table("budgets", try budgets.enumerated().map { index, b in
            object([
                ("id", "\(index + 1)"), ("categoryId", try reference(b.categoryId, in: categoryIDs)),
                ("limitAmount", "\(b.limitAmount)"), ("periodType", quoted(b.periodType.rawValue)),
                ("startDate", nullable(b.startDate)), ("endDate", nullable(b.endDate)),
                ("currency", quoted(b.currency)), ("isActive", "\(b.isActive)"),
            ])
        })
        try write(",\"transactions\":[")
    }

    /// Pages must arrive in id order.
    public mutating func append(_ transactions: [Transaction]) throws {
        for t in transactions {
            // Android requires a category: a row without one is filed under the built-in default.
            let category: String
            if let id = t.categoryId {
                category = try reference(id, in: categoryIDs)
            } else {
                let incoming: Set<TxnType> = [.income, .settlementFrom, .transferIn]
                guard let fallback = defaultCategories[incoming.contains(t.type) ? .income : .expense] else {
                    throw ImportError.damaged("no default category")
                }
                category = "\(fallback)"
            }
            let row = object([
                ("id", "\(transactionCount + 1)"), ("amount", "\(t.amount)"), ("type", quoted(t.type.rawValue)),
                ("transactedAt", "\(t.transactedAt)"), ("createdAt", "\(t.createdAt)"),
                ("updatedAt", "\(t.updatedAt)"), ("categoryId", category),
                ("payeeId", try reference(t.payeeId, in: payeeIDs)),
                ("accountId", try reference(t.accountId, in: accountIDs)), ("note", nullable(t.note)),
                ("receiptUri", nullable(t.receiptUri)), ("currency", quoted(t.currency)),
                ("isDeleted", "\(t.isDeleted)"), ("deletedAt", nullable(t.deletedAt)),
            ])
            try write(transactionCount == 0 ? row : "," + row)
            transactionCount += 1
        }
    }

    public func finish() throws {
        try write("]}")
    }

    private func table(_ name: String, _ rows: [String]) throws {
        try write(",\"\(name)\":[\(rows.joined(separator: ","))]")
    }

    private func reference(_ id: UUID?, in ids: [UUID: Int]) throws -> String {
        guard let id else { return "null" }
        guard let number = ids[id] else { throw ImportError.damaged("a reference to a missing row") }
        return "\(number)"
    }

    private static func number(_ ids: [UUID]) -> [UUID: Int] {
        Dictionary(ids.enumerated().map { ($0.element, $0.offset + 1) }) { first, _ in first }
    }

    private func object(_ fields: [(String, String)]) -> String {
        "{" + fields.map { "\"\($0.0)\":\($0.1)" }.joined(separator: ",") + "}"
    }

    private func nullable(_ text: String?) -> String { text.map(quoted) ?? "null" }
    private func nullable(_ number: Int64?) -> String { number.map { "\($0)" } ?? "null" }

    // Escapes what Android's JsonWriter escapes, and nothing else.
    private func quoted(_ text: String) -> String {
        var out = "\""
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\t": out += "\\t"
            case "\u{8}": out += "\\b"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\u{c}": out += "\\f"
            case "\u{2028}": out += "\\u2028"
            case "\u{2029}": out += "\\u2029"
            case "\u{0}"..."\u{1f}": out += String(format: "\\u%04x", scalar.value)
            default: out.unicodeScalars.append(scalar)
            }
        }
        return out + "\""
    }
}

extension Snapshot {
    /// Reads a `zenith` document. The result replaces the store: ids are new, so there is nothing to merge with.
    public init(exportedJSON data: Data) throws {
        struct Header: Decodable {
            let format: String
            let version: Int
        }
        let decoder = JSONDecoder()
        guard let header = try? decoder.decode(Header.self, from: data), header.format == ExportFormat.name else {
            throw ImportError.notAZenithExport
        }
        guard header.version <= ExportFormat.version else { throw ImportError.newerVersion }
        let file: ExportFile
        do {
            file = try decoder.decode(ExportFile.self, from: data)
        } catch {
            throw ImportError.damaged("\(error)")
        }
        try self.init(file)
    }

    private init(_ file: ExportFile) throws {
        try file.checkRanges()
        let categoryRows = file.categories
        // A built-in category keeps its fixed id; the first of each kind claims it.
        var fixed: [Int64: UUID] = [:]
        for row in categoryRows where row.isDefault {
            let id: UUID? = switch row.txnType {
            case TxnType.expense.rawValue: DefaultCategories.uncategorizedExpense
            case TxnType.income.rawValue: DefaultCategories.uncategorizedIncome
            default: nil
            }
            if let id, !fixed.values.contains(id) { fixed[row.id] = id }
        }
        let categoryIDs = try newIDs(categoryRows.map(\.id), keeping: fixed, "category")
        let accountIDs = try newIDs(file.accounts.map(\.id), "account")
        let payeeIDs = try newIDs(file.payees.map(\.id), "payee")
        let budgetIDs = try newIDs(file.budgets.map(\.id), "budget")
        let transactionIDs = try newIDs(file.transactions.map(\.id), "transaction")

        func link(_ number: Int64?, _ ids: [Int64: UUID]) throws -> UUID? {
            guard let number else { return nil }
            guard let id = ids[number] else { throw ImportError.damaged("a reference to missing row \(number)") }
            return id
        }
        func known<T: RawRepresentable<String>>(_ raw: String) throws -> T {
            guard let value = T(rawValue: raw) else { throw ImportError.damaged("unknown value \(raw)") }
            return value
        }

        var categories = try categoryRows.map {
            Category(
                id: categoryIDs[$0.id]!, name: $0.name, emoji: $0.emoji, colorHex: $0.colorHex,
                txnType: try known($0.txnType), sortOrder: $0.sortOrder, isDefault: $0.isDefault,
                isDeleted: $0.isDeleted
            )
        }
        // Settlements and transfers are filed under these, so a file without them still gets them.
        categories += DefaultCategories.all.filter { builtIn in
            builtIn.isDefault && !categories.contains { $0.id == builtIn.id }
        }
        self.init(
            transactions: try file.transactions.map {
                Transaction(
                    id: transactionIDs[$0.id]!, amount: $0.amount, type: try known($0.type),
                    transactedAt: $0.transactedAt, createdAt: $0.createdAt, updatedAt: $0.updatedAt,
                    categoryId: try link($0.categoryId, categoryIDs), payeeId: try link($0.payeeId, payeeIDs),
                    accountId: try link($0.accountId, accountIDs), note: $0.note, receiptUri: $0.receiptUri,
                    currency: $0.currency, isDeleted: $0.isDeleted, deletedAt: $0.deletedAt
                )
            },
            payees: file.payees.map {
                Payee(
                    id: payeeIDs[$0.id]!, name: $0.name, avatarUri: $0.avatarUri, phone: $0.phone, upiId: $0.upiId,
                    createdAt: $0.createdAt, isDeleted: $0.isDeleted
                )
            },
            categories: categories,
            accounts: try file.accounts.map {
                Account(
                    id: accountIDs[$0.id]!, name: $0.name, type: try known($0.type), colorHex: $0.colorHex,
                    emoji: $0.emoji, sortOrder: $0.sortOrder, isDeleted: $0.isDeleted,
                    openingBalance: $0.openingBalance
                )
            },
            budgets: try file.budgets.map {
                Budget(
                    id: budgetIDs[$0.id]!, categoryId: try link($0.categoryId, categoryIDs),
                    limitAmount: $0.limitAmount, periodType: try known($0.periodType), startDate: $0.startDate,
                    endDate: $0.endDate, currency: $0.currency, isActive: $0.isActive
                )
            }
        )
    }
}

/// Fresh ids that sort in the order of the file's numbers, which `ExportWriter` relies on.
private func newIDs(_ numbers: [Int64], keeping fixed: [Int64: UUID] = [:], _ table: String) throws -> [Int64: UUID] {
    guard Set(numbers).count == numbers.count else { throw ImportError.damaged("a repeated \(table) id") }
    let others = numbers.filter { fixed[$0] == nil }.sorted()
    let fresh = others.map { _ in UUID() }.sorted { $0.uuidString < $1.uuidString }
    return fixed.merging(zip(others, fresh)) { kept, _ in kept }
}

private struct ExportFile: Decodable {
    struct CategoryRow: Decodable {
        let id: Int64
        let name, emoji, colorHex, txnType: String
        let sortOrder: Int
        let isDefault, isDeleted: Bool
    }

    struct AccountRow: Decodable {
        let id: Int64
        let name, type, colorHex, emoji: String
        let sortOrder: Int
        let isDeleted: Bool
        let openingBalance: Int64
    }

    struct PayeeRow: Decodable {
        let id: Int64
        let name: String
        let avatarUri, phone, upiId: String?
        let createdAt: Int64
        let isDeleted: Bool
    }

    struct BudgetRow: Decodable {
        let id: Int64
        let categoryId: Int64?
        let limitAmount: Int64
        let periodType: String
        let startDate, endDate: Int64?
        let currency: String
        let isActive: Bool
    }

    struct TransactionRow: Decodable {
        let id, amount: Int64
        let type: String
        let transactedAt, createdAt, updatedAt, categoryId: Int64
        let payeeId, accountId: Int64?
        let note, receiptUri: String?
        let currency: String
        let isDeleted: Bool
        let deletedAt: Int64?
    }

    // All required: a restore replaces everything, so a missing table must not read as an empty one.
    let categories: [CategoryRow]
    let accounts: [AccountRow]
    let payees: [PayeeRow]
    let budgets: [BudgetRow]
    let transactions: [TransactionRow]

    /// Refuses figures that later sums or date arithmetic would overflow on. The bounds are far past real use:
    /// ₹1,000 billion a row, and times tens of thousands of years out.
    func checkRanges() throws {
        let money: ClosedRange<Int64> = 0...100_000_000_000_000
        let balance: ClosedRange<Int64> = -money.upperBound...money.upperBound
        let time: ClosedRange<Int64> = -1_000_000_000_000_000...1_000_000_000_000_000
        let amounts = transactions.map(\.amount) + budgets.map(\.limitAmount)
        let times = transactions.flatMap { [$0.transactedAt, $0.createdAt, $0.updatedAt, $0.deletedAt ?? 0] }
            + budgets.flatMap { [$0.startDate ?? 0, $0.endDate ?? 0] } + payees.map(\.createdAt)
        guard amounts.allSatisfy(money.contains), accounts.allSatisfy({ balance.contains($0.openingBalance) }),
            times.allSatisfy(time.contains)
        else { throw ImportError.damaged("a figure out of range") }
    }
}
