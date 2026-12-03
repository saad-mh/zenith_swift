import Foundation
import Testing
import ZenithCore
@testable import Zenith

/// Port of LocalBackupRoomTest. The file format itself is tested in ZenithCore.
@MainActor
final class DataManagementTests {
    private let passphrase = "correct horse battery"
    private let suite = "data-\(UUID().uuidString)"
    private let folder = URL.temporaryDirectory.appending(path: "data-\(UUID().uuidString)")

    deinit {
        UserDefaults.standard.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: folder)
    }

    private func seeded() async throws -> (DataManagement, URL) {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let store = try await seededStore()
        let asha = Payee(name: "Asha", upiId: "asha@upi")
        try await store.save(asha)
        try await store.save([
            ZenithCore.Transaction(amount: 120_050, type: .dueTo, transactedAt: 1, createdAt: 1, payeeId: asha.id)
        ])
        let preferences = AppPreferences(defaults: UserDefaults(suiteName: suite)!)
        preferences.profileName = "Me"
        preferences.defaultAccountID = UUID()
        return (DataManagement(store: store, preferences: preferences, cacheFolders: [folder]), folder)
    }

    private func export(_ data: DataManagement) async throws -> String {
        let file = folder.appending(path: "check-\(UUID().uuidString).json")
        try await data.store.exportJSON(to: file, now: 1)
        defer { try? FileManager.default.removeItem(at: file) }
        return try String(contentsOf: file, encoding: .utf8)
    }

    private func backup(_ data: DataManagement) async throws -> Data {
        let file = folder.appending(path: "zenith.backup")
        try await data.store.writeBackup(to: file, passphrase: passphrase, now: 1)
        return try Data(contentsOf: file)
    }

    @Test func backupDeleteRestoreReturnsTheSameData() async throws {
        let (data, _) = try await seeded()
        let before = try await export(data)
        let file = try await backup(data)
        #expect(file.range(of: Data("Asha".utf8)) == nil)

        try await data.deleteAllData(confirmation: "DELETE")
        try await data.restoreBackup(file, passphrase: passphrase, replaceEverything: true)

        #expect(try await export(data) == before)
    }

    @Test func aWrongPassphraseADamagedFileOrNoConfirmationChangeNothing() async throws {
        let (data, _) = try await seeded()
        var file = try await backup(data)
        let before = try await export(data)

        await #expect(throws: BackupError.wrongPassphraseOrDamaged) {
            try await data.restoreBackup(file, passphrase: "wrong passphrase", replaceEverything: true)
        }
        await #expect(throws: BackupError.replaceNotConfirmed) {
            try await data.restoreBackup(file, passphrase: self.passphrase, replaceEverything: false)
        }
        file[file.count - 5] ^= 1
        await #expect(throws: BackupError.wrongPassphraseOrDamaged) {
            try await data.restoreBackup(file, passphrase: self.passphrase, replaceEverything: true)
        }
        // Encrypted correctly, but not a whole export.
        let cutShort = try ZenithBackup.seal(
            Data(#"{"format":"zenith","version":1,"categories":["#.utf8), passphrase: passphrase
        )
        await #expect(throws: (any Error).self) {
            try await data.restoreBackup(cutShort, passphrase: self.passphrase, replaceEverything: true)
        }

        #expect(try await export(data) == before)
        #expect(data.preferences.defaultAccountID != nil)
    }

    @Test func restoreKeepsSettingsButDropsTheOnesNamingARow() async throws {
        let (data, _) = try await seeded()

        try await data.restoreBackup(try await backup(data), passphrase: passphrase, replaceEverything: true)

        #expect(data.preferences.profileName == "Me")
        #expect(data.preferences.defaultAccountID == nil)
    }

    @Test func importingAnExportDropsThePreferencesThatNameARow() async throws {
        let (data, _) = try await seeded()
        let json = Data(try await export(data).utf8)

        await #expect(throws: BackupError.replaceNotConfirmed) {
            try await data.restoreExport(json, replaceEverything: false)
        }
        #expect(data.preferences.defaultAccountID != nil)
        try await data.restoreExport(json, replaceEverything: true)

        #expect(data.preferences.defaultAccountID == nil)
        #expect(try await data.store.transactions().count == 1)
    }

    @Test func deleteAllNeedsTheTypedWordAndClearsDataAndSettings() async throws {
        let (data, _) = try await seeded()
        for word in ["delete", "", "DELETE "] {
            await #expect(throws: BackupError.deleteNotConfirmed) { try await data.deleteAllData(confirmation: word) }
        }
        #expect(try await data.store.transactions().count == 1)

        try await data.deleteAllData(confirmation: "DELETE")

        #expect(try await data.store.snapshot() == Snapshot(categories: DefaultCategories.all))
        #expect(data.preferences.profileName == "")
    }

    @Test func clearCacheReportsTheBytesFreed() async throws {
        let (data, folder) = try await seeded()
        let nested = folder.appending(path: "nested")
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        try Data(count: 100).write(to: nested.appending(path: "a"))
        try Data(count: 28).write(to: folder.appending(path: "b"))

        #expect(await data.clearCache() == 128)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path()).isEmpty)
    }
}
