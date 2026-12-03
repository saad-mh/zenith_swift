import Foundation
import Testing
import ZenithCore
@testable import Zenith

/// The store side of export: paging, file handling and restore. The format itself is tested in ZenithCore.
@MainActor
struct StoreExportTests {
    private func temporaryFile() -> URL {
        URL.temporaryDirectory.appending(path: "export-\(UUID().uuidString)")
    }

    private func sampleStore() async throws -> ZenithStore {
        let store = try await seededStore()
        let asha = Payee(name: "Asha")
        let cash = Account(name: "Cash")
        try await store.save(asha)
        try await store.save(cash)
        try await store.save([Budget(categoryId: DefaultCategories.all[2].id, limitAmount: 5, startDate: 1)])
        try await store.save((1...7).map { n in
            ZenithCore.Transaction(
                amount: Int64(n), type: n.isMultiple(of: 2) ? .dueTo : .expense, transactedAt: Int64(100 - n),
                createdAt: 1, categoryId: DefaultCategories.all[2].id, payeeId: asha.id, accountId: cash.id
            )
        })
        return store
    }

    @Test func aRestoredExportWritesTheSameFileAgain() async throws {
        let first = temporaryFile()
        let second = temporaryFile()
        let source = try await sampleStore()
        try await source.exportJSON(to: first, now: 9, pageSize: 3)

        let target = try await seededStore()
        try await target.save(Payee(name: "Replaced"))
        try await target.restore(exportedJSON: Data(contentsOf: first))
        try await target.exportJSON(to: second, now: 9, pageSize: 2)

        #expect(try String(contentsOf: second, encoding: .utf8) == String(contentsOf: first, encoding: .utf8))
        #expect(try await target.transactions().map(\.amount) == [1, 2, 3, 4, 5, 6, 7])
        #expect(try await target.payees().map(\.name) == ["Asha"])
    }

    @Test func csvListsEveryPageOldestFirst() async throws {
        let file = temporaryFile()
        try await sampleStore().exportCSV(to: file, filter: .owesYou, calendar: Calendar(identifier: .gregorian), pageSize: 2)

        let lines = try String(contentsOf: file, encoding: .utf8).split(separator: "\n")

        #expect(lines.first == "date,type,amount,currency,category,payee,account,note")
        #expect(lines.dropFirst().map { $0.split(separator: ",")[2] } == ["0.06", "0.04", "0.02"])
    }

    @Test func aFailedExportKeepsTheFileThatWasThere() async throws {
        let folder = temporaryFile()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: "zenith.json")
        try Data("old".utf8).write(to: file)
        let store = try await seededStore()
        try await store.replaceAll(
            with: Snapshot(transactions: [ZenithCore.Transaction(amount: 1, type: .expense, transactedAt: 1, createdAt: 1)])
        )

        // Without a built-in category there is nowhere to file that row, so the export fails midway.
        await #expect(throws: ImportError.self) { try await store.exportJSON(to: file, now: 1) }

        #expect(try String(contentsOf: file, encoding: .utf8) == "old")
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path()) == ["zenith.json"])
    }

    @Test func aFileThatCannotBeReadChangesNothing() async throws {
        let store = try await sampleStore()
        let before = try await store.snapshot()

        await #expect(throws: ImportError.notAZenithExport) { try await store.restore(exportedJSON: Data("{}".utf8)) }

        #expect(try await store.snapshot() == before)
    }
}
