import CommonCrypto
import CryptoKit
import Foundation

public enum BackupError: Error, Equatable {
    case passphraseTooShort
    case notABackup
    /// GCM cannot tell these apart.
    case wrongPassphraseOrDamaged
    case replaceNotConfirmed
    case deleteNotConfirmed
}

/// The encrypted backup file, byte for byte as Android writes it: "ZNTHBAK1", a 16-byte salt, a 12-byte IV, then
/// the AES-256-GCM ciphertext of the JSON export with its 16-byte tag. The key is PBKDF2-HMAC-SHA256 of the
/// passphrase.
// shortcut: CryptoKit does not stream, so the whole file is held in memory. Chunking would need a new file format.
public enum ZenithBackup {
    public static let minimumPassphraseLength = 8

    private static let magic = Data("ZNTHBAK1".utf8)
    private static let saltLength = 16
    private static let ivLength = 12
    private static let tagLength = 16
    private static let iterations: UInt32 = 210_000

    public static func seal(_ plaintext: Data, passphrase: String) throws -> Data {
        let salt = SymmetricKey(size: .bits128).withUnsafeBytes { Data($0) }
        return try seal(plaintext, passphrase: passphrase, salt: salt, iv: Data(AES.GCM.Nonce()))
    }

    static func seal(_ plaintext: Data, passphrase: String, salt: Data, iv: Data) throws -> Data {
        // Counted as Android counts, in UTF-16 units.
        guard passphrase.utf16.count >= minimumPassphraseLength else { throw BackupError.passphraseTooShort }
        let box = try AES.GCM.seal(
            plaintext, using: try key(passphrase, salt: salt), nonce: AES.GCM.Nonce(data: iv)
        )
        return magic + salt + iv + box.ciphertext + box.tag
    }

    /// The export inside. Nothing comes out unless the whole file is intact.
    public static func open(_ file: Data, passphrase: String) throws -> Data {
        let headerLength = magic.count + saltLength + ivLength
        guard file.count >= headerLength + tagLength, file.starts(with: magic) else { throw BackupError.notABackup }
        let bytes = Data(file)
        let salt = bytes.subdata(in: magic.count..<magic.count + saltLength)
        let iv = bytes.subdata(in: magic.count + saltLength..<headerLength)
        let key = try key(passphrase, salt: salt)
        do {
            let box = try AES.GCM.SealedBox(
                nonce: AES.GCM.Nonce(data: iv),
                ciphertext: bytes.subdata(in: headerLength..<bytes.count - tagLength),
                tag: bytes.suffix(tagLength)
            )
            return try AES.GCM.open(box, using: key)
        } catch {
            throw BackupError.wrongPassphraseOrDamaged
        }
    }

    private static func key(_ passphrase: String, salt: Data) throws -> SymmetricKey {
        var derived = [UInt8](repeating: 0, count: 32)
        let password = Array(passphrase.utf8CString.dropLast())
        let status = salt.withUnsafeBytes { salt in
            CCKeyDerivationPBKDF(
                CCPBKDFAlgorithm(kCCPBKDF2), password, password.count,
                salt.bindMemory(to: UInt8.self).baseAddress, salt.count,
                CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), iterations, &derived, derived.count
            )
        }
        guard status == kCCSuccess else { throw CocoaError(.coderInvalidValue) }
        return SymmetricKey(data: derived)
    }
}
