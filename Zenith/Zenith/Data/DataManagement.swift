import Foundation
import ZenithCore

/// The operations on everything at once, which touch the preferences as well as the store.
struct DataManagement {
    let store: ZenithStore
    let preferences: AppPreferences
    /// Not the temporary folder: exports, shares and picked files pass through it.
    var cacheFolders: [URL] = [.cachesDirectory]

    /// `replaceEverything` is the caller saying the user has been told what will be lost.
    func restoreBackup(_ backup: Data, passphrase: String, replaceEverything: Bool) async throws {
        guard replaceEverything else { throw BackupError.replaceNotConfirmed }
        try await store.restore(backup: backup, passphrase: passphrase)
        preferences.forgetDefaultRows()
    }

    /// The same for an unencrypted JSON export.
    func restoreExport(_ json: Data, replaceEverything: Bool) async throws {
        guard replaceEverything else { throw BackupError.replaceNotConfirmed }
        try await store.restore(exportedJSON: json)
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
        cacheFolders.reduce(0) { $0 + Self.empty($1) }
    }

    // Counted file by file: the system keeps some to itself, and only what actually went counts.
    private nonisolated static func empty(_ folder: URL) -> Int64 {
        let files = FileManager.default
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .fileSizeKey]
        let inside = files.enumerator(at: folder, includingPropertiesForKeys: Array(keys))?.allObjects as? [URL] ?? []
        var freed: Int64 = 0
        var folders: [URL] = []
        for url in inside {
            let values = try? url.resourceValues(forKeys: keys)
            if values?.isDirectory == true {
                folders.append(url)
            } else if (try? files.removeItem(at: url)) != nil {
                freed += Int64(values?.fileSize ?? 0)
            }
        }
        // Deepest first. A folder that kept something stays.
        for url in folders.reversed() where (try? files.contentsOfDirectory(atPath: url.path()))?.isEmpty == true {
            try? files.removeItem(at: url)
        }
        return freed
    }
}
