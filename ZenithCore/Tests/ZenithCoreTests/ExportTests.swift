import Foundation
import Testing
import ZenithCore

/// A file as Android's `DataTransferImpl.writeJson` lays it out. The renumbered one is the same data with the
/// gaps in its ids closed, which is the only change a re-export may make.
private func fixture(_ name: String) throws -> Data {
    let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
    return try Data(contentsOf: url)
}

private func export(_ snapshot: Snapshot, pageSize: Int = 4) throws -> String {
    final class Output { var text = "" }
    let output = Output()
    var writer = try ExportWriter(
        categories: snapshot.categories, accounts: snapshot.accounts, payees: snapshot.payees,
        budgets: snapshot.budgets, exportedAt: 1_700_000_700_000
    ) { output.text += $0 }
    let ordered = snapshot.transactions.sorted { $0.id.uuidString < $1.id.uuidString }
    for start in stride(from: 0, to: ordered.count, by: pageSize) {
        try writer.append(Array(ordered[start..<min(start + pageSize, ordered.count)]))
    }
    try writer.finish()
    return output.text
}

struct ExportJSONTests {
    @Test func anAndroidFileImportsAndExportsWithoutLoss() throws {
        let imported = try Snapshot(exportedJSON: fixture("android-export"))

        let written = try export(imported)

        #expect(written == String(decoding: try fixture("android-export-renumbered"), as: UTF8.self))
        // And once more, from our own file.
        #expect(try export(Snapshot(exportedJSON: Data(written.utf8))) == written)
    }

    @Test func referencesFollowTheirRows() throws {
        let imported = try Snapshot(exportedJSON: fixture("android-export"))

        let due = try #require(imported.transactions.first { $0.type == .dueTo })
        #expect(imported.payees.first { $0.id == due.payeeId }?.name == "Asha, R. \"AR\"")
        #expect(imported.categories.first { $0.id == due.categoryId }?.name.hasPrefix("Groceries, big") == true)
        let builtIn = imported.categories.filter(\.isDefault).map(\.id)
        #expect(Set(builtIn) == [DefaultCategories.uncategorizedExpense, DefaultCategories.uncategorizedIncome])
    }

    @Test func aRowWithoutACategoryIsFiledUnderTheDefaultOfItsDirection() throws {
        let snapshot = Snapshot(
            transactions: [Transaction(amount: 1, type: .settlementFrom, transactedAt: 1, createdAt: 1)],
            categories: DefaultCategories.all
        )

        let back = try Snapshot(exportedJSON: Data(export(snapshot).utf8))

        #expect(back.transactions.first?.categoryId == DefaultCategories.uncategorizedIncome)
    }

    @Test func aFileWithoutCategoriesStillGetsTheBuiltInOnes() throws {
        let empty = #"{"format":"zenith","version":1,"categories":[],"accounts":[],"payees":[],"budgets":[],"transactions":[]}"#

        let back = try Snapshot(exportedJSON: Data(empty.utf8))

        #expect(back.categories.map(\.id) == [DefaultCategories.uncategorizedExpense, DefaultCategories.uncategorizedIncome])
    }

    @Test func somethingElseIsRefused() throws {
        func reading(_ text: String) throws { _ = try Snapshot(exportedJSON: Data(text.utf8)) }
        #expect(throws: ImportError.notAZenithExport) { try reading("not json") }
        #expect(throws: ImportError.notAZenithExport) { try reading(#"{"format":"other","version":1}"#) }
        #expect(throws: ImportError.newerVersion) { try reading(#"{"format":"zenith","version":99}"#) }

        #expect(performing: { try reading(#"{"format":"zenith","version":1}"#) }, throws: { error in
            if case .damaged = error as? ImportError { true } else { false }
        })

        let good = String(decoding: try fixture("android-export"), as: UTF8.self)
        for (old, new) in [
            ("\"amount\":120050", "\"amount\":\"120050\""), ("\"type\":\"DUE_TO\"", "\"type\":\"GIFT\""),
            ("\"payeeId\":3", "\"payeeId\":99"), ("\"amount\":120050", "\"amount\":9223372036854775807"),
            ("\"amount\":120050", "\"amount\":-1"), ("\"transactions\":", "\"transaction\":"),
            ("\"transactedAt\":1700000600000", "\"transactedAt\":9223372036854775807"), ("{\"id\":2,\"name\":\"Old card\"", "{\"id\":1,\"name\":\"Old card\""),
        ] {
            let bad = good.replacingOccurrences(of: old, with: new)
            #expect(bad != good)
            #expect(performing: { try reading(bad) }, throws: { error in
                if case .damaged = error as? ImportError { true } else { false }
            })
        }
    }
}

struct ExportCSVTests {
    @Test func escapesFieldsGuardsFormulasAndSkipsDeletedRows() {
        let category = UUID()
        let at = noonMillis(2026, 2, 14)
        func txn(_ amount: Int64, _ note: String, at: Int64, deleted: Bool = false) -> Transaction {
            Transaction(
                amount: amount, type: .expense, transactedAt: at, createdAt: at, categoryId: category, note: note,
                isDeleted: deleted
            )
        }
        let rows = ExportCSV.rows(
            [
                txn(120_050, "Lunch, \"Sagar\"\r\nsecond", at: at), txn(5, "=SUM(A1)", at: at + 500),
                txn(1, "gone", at: at, deleted: true),
            ],
            names: TxnNames(categories: [category: "Food"]), calendar: kolkata
        )

        #expect(rows == """
            2026-02-14T12:00:00,EXPENSE,1200.50,INR,Food,,,"Lunch, ""Sagar""\r
            second"
            2026-02-14T12:00:00.5,EXPENSE,0.05,INR,Food,,,'=SUM(A1)

            """)
    }

    @Test func theFilterKeepsOnlyTheChosenKind() throws {
        let rows = ExportCSV.rows(
            try Snapshot(exportedJSON: fixture("android-export")).transactions, names: TxnNames(), filter: .settlements,
            calendar: kolkata
        )

        #expect(rows.split(separator: "\n").map { $0.split(separator: ",")[1] }.sorted() == [
            "SETTLEMENT_FROM", "SETTLEMENT_TO",
        ])
    }
}
