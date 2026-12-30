import CryptoKit
import Foundation
import Security
import OrbitCore

/// Local-only macOS Keychain key store for Orbit's AES-256-GCM clipboard master key.
/// Never syncs to iCloud Keychain (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`) and never logs key bytes.
final class ClipboardKeychainStore: ClipboardKeyStoring, @unchecked Sendable {
    private let service: String
    private let account: String

    init(
        service: String = "com.orbit.utility.clipboard",
        account: String = "aes-gcm-master-key"
    ) {
        self.service = service
        self.account = account
    }

    func loadKey() -> ClipboardKeyFetchResult {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        switch status {
        case errSecSuccess:
            guard let data = result as? Data, data.count == 32 else {
                return .failed("Stored Keychain key has unexpected length.")
            }
            return .found(SymmetricKey(data: data))
        case errSecItemNotFound:
            return .notFound
        default:
            let message = (SecCopyErrorMessageString(status, nil) as String?) ?? "OSStatus \(status)"
            return .failed(message)
        }
    }

    func saveKey(_ key: SymmetricKey) -> Result<Void, ClipboardKeyStoreError> {
        let keyData = key.withUnsafeBytes { Data($0) }
        let addQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            kSecAttrSynchronizable as String: false,
            kSecValueData as String: keyData
        ]
        let status = SecItemAdd(addQuery as CFDictionary, nil)
        if status == errSecSuccess {
            return .success(())
        }
        let message = (SecCopyErrorMessageString(status, nil) as String?) ?? "OSStatus \(status)"
        return .failure(ClipboardKeyStoreError(message))
    }
}
