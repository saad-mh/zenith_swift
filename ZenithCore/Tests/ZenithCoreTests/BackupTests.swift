import Foundation
import Testing
@testable import ZenithCore

private func resource(_ name: String) throws -> Data {
    let url = try #require(Bundle.module.url(forResource: name, withExtension: nil, subdirectory: "Fixtures"))
    return try Data(contentsOf: url)
}

private let passphrase = "correct horse bättery"
private let salt = Data(0..<16)
private let iv = Data(100..<112)

struct BackupTests {
    /// The vector was made with Node's crypto from the layout and parameters Android uses, so it checks this code
    /// against a second implementation in both directions.
    @Test func matchesAnIndependentImplementationBothWays() throws {
        let vector = try resource("android-backup.znthbak")
        let export = try resource("android-export.json")

        #expect(try ZenithBackup.open(vector, passphrase: passphrase) == export)
        #expect(try ZenithBackup.seal(export, passphrase: passphrase, salt: salt, iv: iv) == vector)
        #expect(try Snapshot(exportedJSON: ZenithBackup.open(vector, passphrase: passphrase)).transactions.count == 9)
    }

    @Test func eachBackupHasItsOwnSaltAndIV() throws {
        let one = try ZenithBackup.seal(Data("x".utf8), passphrase: passphrase)
        let two = try ZenithBackup.seal(Data("x".utf8), passphrase: passphrase)

        #expect(one[8..<24] != two[8..<24])
        #expect(one[24..<36] != two[24..<36])
        #expect(try ZenithBackup.open(two, passphrase: passphrase) == Data("x".utf8))
    }

    @Test func aWrongPassphraseOrAnyFlippedByteIsRejected() throws {
        let vector = try resource("android-backup.znthbak")

        #expect(throws: BackupError.wrongPassphraseOrDamaged) {
            try ZenithBackup.open(vector, passphrase: "wrong passphrase")
        }
        // Salt, IV, ciphertext and tag.
        for index in [8, 24, 36, vector.count - 1] {
            var damaged = vector
            damaged[index] ^= 1
            #expect(throws: BackupError.wrongPassphraseOrDamaged) {
                try ZenithBackup.open(damaged, passphrase: passphrase)
            }
        }
        var other = vector
        other[0] ^= 1
        #expect(throws: BackupError.notABackup) { try ZenithBackup.open(other, passphrase: passphrase) }
        #expect(throws: BackupError.notABackup) { try ZenithBackup.open(vector.prefix(40), passphrase: passphrase) }
    }

    @Test func opensASliceOfALargerBuffer() throws {
        let padded = Data("xx".utf8) + (try resource("android-backup.znthbak"))

        #expect(try ZenithBackup.open(padded.dropFirst(2), passphrase: passphrase) == resource("android-export.json"))
    }

    @Test func shortPassphrasesAreRefused() {
        #expect(throws: BackupError.passphraseTooShort) { try ZenithBackup.seal(Data(), passphrase: "1234567") }
    }
}
