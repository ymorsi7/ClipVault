import Foundation
import CryptoKit
import Security
import CommonCrypto

enum CryptoError: LocalizedError {
    case invalidPassword
    case corruptData
    case notUnlocked
    case keychainFailed

    var errorDescription: String? {
        switch self {
        case .invalidPassword: return "Wrong unlock passphrase."
        case .corruptData: return "Vault data is corrupt or unreadable."
        case .notUnlocked: return "Vault is locked."
        case .keychainFailed: return "Could not access the Keychain."
        }
    }
}

struct VaultMeta: Codable {
    let version: Int
    let salt: Data
    let verifier: Data
    let iterations: Int
}

enum CryptoBox {
    static let iterations = 600_000
    private static let keychainService = "com.clipvault.local"
    private static let keychainAccount = "master-key"

    static func randomSalt() -> Data {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return Data(bytes)
    }

    static func deriveKey(passphrase: String, salt: Data, iterations: Int = iterations) throws -> SymmetricKey {
        let passwordData = Data(passphrase.utf8)
        var derived = [UInt8](repeating: 0, count: 32)
        let status = passwordData.withUnsafeBytes { passPtr -> Int32 in
            salt.withUnsafeBytes { saltPtr -> Int32 in
                CCKeyDerivationPBKDF(
                    CCPBKDFAlgorithm(kCCPBKDF2),
                    passPtr.bindMemory(to: Int8.self).baseAddress,
                    passwordData.count,
                    saltPtr.bindMemory(to: UInt8.self).baseAddress,
                    salt.count,
                    CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                    UInt32(iterations),
                    &derived,
                    derived.count
                )
            }
        }
        guard status == kCCSuccess else { throw CryptoError.corruptData }
        return SymmetricKey(data: Data(derived))
    }

    static func makeVerifier(key: SymmetricKey) throws -> Data {
        let payload = Data("clipvault-ok-v1".utf8)
        return try seal(payload, with: key)
    }

    static func verify(key: SymmetricKey, verifier: Data) -> Bool {
        (try? open(verifier, with: key)) == Data("clipvault-ok-v1".utf8)
    }

    static func seal(_ plaintext: Data, with key: SymmetricKey) throws -> Data {
        let sealed = try AES.GCM.seal(plaintext, using: key)
        guard let combined = sealed.combined else { throw CryptoError.corruptData }
        return combined
    }

    static func open(_ blob: Data, with key: SymmetricKey) throws -> Data {
        let box = try AES.GCM.SealedBox(combined: blob)
        return try AES.GCM.open(box, using: key)
    }

    static func saveKeyToKeychain(_ key: SymmetricKey) throws {
        let raw = key.withUnsafeBytes { Data($0) }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount
        ]
        SecItemDelete(query as CFDictionary)
        var add = query
        add[kSecValueData as String] = raw
        add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let status = SecItemAdd(add as CFDictionary, nil)
        guard status == errSecSuccess else { throw CryptoError.keychainFailed }
    }

    static func loadKeyFromKeychain() -> SymmetricKey? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else { return nil }
        return SymmetricKey(data: data)
    }

    static func clearKeychain() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount
        ]
        SecItemDelete(query as CFDictionary)
    }
}
