import Foundation
import ZenithCore

/// The operations on everything at once, which touch the preferences as well as the store.
struct DataManagement {
    let store: ZenithStore
    let preferences: AppPreferences
    var cacheFolders: [URL] = [.cachesDirectory, .temporaryDirectory]

    /// `replaceEverything` is the caller saying the user has been told what will be lost.
    func restoreBackup(_ backup: Data, passphrase: String, replaceEverything: Bool) async throws {
        guard replaceEverything else { throw BackupError.replaceNotConfirmed }
        try await store.restore(backup: backup, passphrase: passphrase)
        preferences.forgetDefaultRows()
    }

    /// Clears the data and the settings and brings back the default categories.
    func deleteAllData(confirmation: String) async throws {
        guard confirmation == "DELETE" else { throw BackupError.deleteNotConfirmed }
        try await store.resetToDefaults()
        preferences.clear()
    }

    /// Empties the cache folders. Returns the bytes freed.
    @concurrent func clearCache() async -> Int64 {
        let files = FileManager.default
        var freed: Int64 = 0
        for folder in cacheFolders {
            for item in (try? files.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] {
                let size = Self.size(of: item)
                // The system keeps some of these to itself: count only what actually went.
                if (try? files.removeItem(at: item)) != nil { freed += size }
            }
        }
        return freed
    }

    private nonisolated static func size(of item: URL) -> Int64 {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .fileSizeKey]
        let inside = FileManager.default.enumerator(at: item, includingPropertiesForKeys: Array(keys))?
            .allObjects as? [URL] ?? []
        return ([item] + inside).reduce(0) { total, url in
            guard let values = try? url.resourceValues(forKeys: keys), values.isRegularFile == true else { return total }
            return total + Int64(values.fileSize ?? 0)
        }
    }
}
