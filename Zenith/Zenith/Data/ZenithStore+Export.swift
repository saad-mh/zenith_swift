import Foundation
import SwiftData
import ZenithCore

extension ZenithStore {
    /// Every table, archived rows included. A failure leaves whatever was at `url` as it was.
    func exportJSON(to url: URL, now: Int64, pageSize: Int = 500) throws {
        try writeFile(url) { write in try writeJSON(now: now, pageSize: pageSize, write) }
    }

    /// The export, encrypted. It is built in memory, so no readable copy touches the disk.
    func writeBackup(to url: URL, passphrase: String, now: Int64) throws {
        var export = Data()
        try writeJSON(now: now, pageSize: 500) { export.append(contentsOf: $0.utf8) }
        try ZenithBackup.seal(export, passphrase: passphrase).write(to: url, options: .atomic)
    }

    /// Replaces everything with the backup's contents. The whole file is checked first.
    func restore(backup: Data, passphrase: String) throws {
        try restore(exportedJSON: ZenithBackup.open(backup, passphrase: passphrase))
    }

    private func writeJSON(now: Int64, pageSize: Int, _ write: @escaping (String) throws -> Void) throws {
        let tables = try tables()
        var writer = try ExportWriter(
            categories: tables.categories, accounts: tables.accounts, payees: tables.payees,
            budgets: tables.budgets, exportedAt: now, write: write
        )
        // In id order, which keeps the order of an imported file.
        try forEachTransactionPage(sortedBy: [SortDescriptor(\.uuid)], size: pageSize) { try writer.append($0) }
        try writer.finish()
    }

    /// Transactions that are not deleted and pass `filter`, oldest first.
    func exportCSV(to url: URL, filter: TxnFilter = .all, calendar: Calendar, pageSize: Int = 500) throws {
        let tables = try tables()
        let names = TxnNames(
            categories: Dictionary(tables.categories.map { ($0.id, $0.name) }) { first, _ in first },
            payees: Dictionary(tables.payees.map { ($0.id, $0.name) }) { first, _ in first },
            accounts: Dictionary(tables.accounts.map { ($0.id, $0.name) }) { first, _ in first }
        )
        try writeFile(url) { write in
            try write(ExportCSV.header)
            let order = [SortDescriptor(\TransactionRecord.transactedAt), SortDescriptor(\.uuid)]
            try forEachTransactionPage(sortedBy: order, size: pageSize) {
                try write(ExportCSV.rows($0, names: names, filter: filter, calendar: calendar))
            }
        }
    }

    /// Replaces everything with the file's contents. A file that cannot be read changes nothing. Rows get new ids:
    /// screens restore through `DataManagement`, which also drops the preferences that name one.
    func restore(exportedJSON data: Data) throws {
        try replaceAll(with: Snapshot(exportedJSON: data))
    }

    // Written beside `url` and moved over it only once complete.
    private func writeFile(_ url: URL, _ body: (@escaping (String) throws -> Void) throws -> Void) throws {
        let partial = url.deletingLastPathComponent().appending(path: ".\(UUID().uuidString).partial")
        do {
            try Data().write(to: partial)
            let file = try FileHandle(forWritingTo: partial)
            defer { try? file.close() }
            try body { try file.write(contentsOf: Data($0.utf8)) }
            try file.synchronize()
            _ = try FileManager.default.replaceItemAt(url, withItemAt: partial)
        } catch {
            try? FileManager.default.removeItem(at: partial)
            throw error
        }
    }

    // A context of its own for each page, so the rows of earlier pages are let go.
    private func forEachTransactionPage(
        sortedBy order: [SortDescriptor<TransactionRecord>], size: Int, _ body: ([ZenithCore.Transaction]) throws -> Void
    ) throws {
        var offset = 0
        while true {
            let page = try autoreleasepool {
                var descriptor = FetchDescriptor<TransactionRecord>(sortBy: order)
                descriptor.fetchLimit = size
                descriptor.fetchOffset = offset
                return try ModelContext(modelContainer).fetch(descriptor).map(\.value)
            }
            if page.isEmpty { return }
            try body(page)
            offset += page.count
        }
    }
}
