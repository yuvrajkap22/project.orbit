import CryptoKit
import Foundation

public enum ClipboardKeyFetchResult: Sendable {
    case found(SymmetricKey)
    case notFound
    case failed(String)
}

public protocol ClipboardKeyStoring: Sendable {
    func loadKey() -> ClipboardKeyFetchResult
    func saveKey(_ key: SymmetricKey) -> Result<Void, ClipboardKeyStoreError>
}

public struct ClipboardKeyStoreError: Error, Equatable, Sendable {
    public let message: String
    public init(_ message: String) { self.message = message }
}

public enum ClipboardCryptoBox {
    private static let magicHeader = Data("ORBE1".utf8)

    public enum CryptoError: Error, Equatable, Sendable {
        case invalidHeader
        case sealedBoxFailed
        case decryptionFailed
    }

    public static func seal(_ plaintext: Data, using key: SymmetricKey) throws -> Data {
        do {
            let box = try AES.GCM.seal(plaintext, using: key)
            guard let combined = box.combined else {
                throw CryptoError.sealedBoxFailed
            }
            var payload = Data()
            payload.reserveCapacity(magicHeader.count + combined.count)
            payload.append(magicHeader)
            payload.append(combined)
            return payload
        } catch let err as CryptoError {
            throw err
        } catch {
            throw CryptoError.sealedBoxFailed
        }
    }

    public static func open(_ payload: Data, using key: SymmetricKey) throws -> Data {
        guard payload.count > magicHeader.count,
              payload.prefix(magicHeader.count) == magicHeader else {
            throw CryptoError.invalidHeader
        }
        do {
            let combined = payload.dropFirst(magicHeader.count)
            let box = try AES.GCM.SealedBox(combined: combined)
            return try AES.GCM.open(box, using: key)
        } catch {
            throw CryptoError.decryptionFailed
        }
    }
}

public enum ClipboardStorageStatus: Equatable, Sendable {
    case healthy
    case keychainUnavailable(String)
    case keyMissingForEncryptedData(backupPath: String)
    case corruptFileBackedUp(backupPath: String)
    case writeFailed(String)
}

public struct ClipboardStorageLoadResult: Sendable {
    public let items: [ClipboardItem]
    public let status: ClipboardStorageStatus
    public let notice: String?
    public let isPersistencePaused: Bool

    public init(
        items: [ClipboardItem],
        status: ClipboardStorageStatus,
        notice: String? = nil,
        isPersistencePaused: Bool = false
    ) {
        self.items = items
        self.status = status
        self.notice = notice
        self.isPersistencePaused = isPersistencePaused
    }
}

/// Core encrypted clipboard storage & migration engine with an injectable key store.
/// Guarantees:
/// - Never writes unencrypted plaintext JSON after migration.
/// - Creates exactly ONE plaintext backup (`clipboard-history.legacy.json.bak`, mode `0600`) during migration.
/// - Automatically deletes that plaintext backup on a LATER launch once encrypted history loads & decrypts cleanly.
/// - Never overwrites corrupt or unreadable files with an empty list.
/// - `clearAllData()` removes manifest, all `.bak` / corrupt copies, legacy JSON, and all encrypted image files.
public final class ClipboardStorageEngine: @unchecked Sendable {
    public let directoryURL: URL
    public let encryptedManifestURL: URL
    public let legacyPlaintextURL: URL
    public let legacyBackupURL: URL
    public let imagesDirectoryURL: URL
    private let keyStore: any ClipboardKeyStoring
    private var cachedKey: SymmetricKey?

    public init(
        directoryURL: URL,
        keyStore: any ClipboardKeyStoring
    ) {
        self.directoryURL = directoryURL
        self.encryptedManifestURL = directoryURL.appendingPathComponent("clipboard-history.enc", isDirectory: false)
        self.legacyPlaintextURL = directoryURL.appendingPathComponent("clipboard-history.json", isDirectory: false)
        self.legacyBackupURL = directoryURL.appendingPathComponent("clipboard-history.legacy.json.bak", isDirectory: false)
        self.imagesDirectoryURL = directoryURL.appendingPathComponent("clipboard-images", isDirectory: true)
        self.keyStore = keyStore
    }

    public func load(config: ClipboardConfiguration, now: Date = .now) -> ClipboardStorageLoadResult {
        let fm = FileManager.default
        let hasEncrypted = fm.fileExists(atPath: encryptedManifestURL.path)
        let hasLegacy = fm.fileExists(atPath: legacyPlaintextURL.path)

        if hasEncrypted {
            return loadEncrypted(config: config, now: now)
        }
        if hasLegacy {
            return migrateLegacyPlaintext(config: config, now: now)
        }
        // Fresh install — make sure we can load or create a key, but never fail launch destructively.
        switch resolveOrCreateKey(allowCreate: true) {
        case .success:
            return ClipboardStorageLoadResult(items: [], status: .healthy)
        case .failure(let err):
            return ClipboardStorageLoadResult(
                items: [],
                status: .keychainUnavailable(err.message),
                notice: "Clipboard encryption key unavailable (\(err.message)). History will stay in memory until Keychain is accessible.",
                isPersistencePaused: true
            )
        }
    }

    public func save(items: [ClipboardItem]) -> Result<Void, ClipboardKeyStoreError> {
        let key: SymmetricKey
        switch resolveOrCreateKey(allowCreate: true) {
        case .success(let k): key = k
        case .failure(let err): return .failure(err)
        }

        do {
            try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
            let manifest = items.map { item -> ClipboardItem in
                if item.kind == .image && item.imageFileName != nil {
                    return item.withoutInlineImageData()
                }
                return item
            }
            let encoded = try JSONEncoder().encode(manifest)
            let sealed = try ClipboardCryptoBox.seal(encoded, using: key)
            try sealed.write(to: encryptedManifestURL, options: [.atomic])
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: encryptedManifestURL.path)
            return .success(())
        } catch {
            return .failure(ClipboardKeyStoreError("Encryption or disk write failed: \(error.localizedDescription)"))
        }
    }

    public func saveImageData(_ data: Data, fileName: String) -> Result<Void, ClipboardKeyStoreError> {
        let key: SymmetricKey
        switch resolveOrCreateKey(allowCreate: true) {
        case .success(let k): key = k
        case .failure(let err): return .failure(err)
        }
        do {
            try FileManager.default.createDirectory(at: imagesDirectoryURL, withIntermediateDirectories: true)
            let sealed = try ClipboardCryptoBox.seal(data, using: key)
            let fileURL = imagesDirectoryURL.appendingPathComponent(fileName, isDirectory: false)
            try sealed.write(to: fileURL, options: [.atomic])
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
            return .success(())
        } catch {
            return .failure(ClipboardKeyStoreError("Could not encrypt clipboard image: \(error.localizedDescription)"))
        }
    }

    public func loadImageData(fileName: String) -> Data? {
        guard case .success(let key) = resolveOrCreateKey(allowCreate: false) else { return nil }
        let fileURL = imagesDirectoryURL.appendingPathComponent(fileName, isDirectory: false)
        guard let sealed = try? Data(contentsOf: fileURL) else { return nil }
        return try? ClipboardCryptoBox.open(sealed, using: key)
    }

    public func deleteImageFile(fileName: String?) {
        guard let fileName, !fileName.isEmpty else { return }
        let fileURL = imagesDirectoryURL.appendingPathComponent(fileName, isDirectory: false)
        try? FileManager.default.removeItem(at: fileURL)
    }

    /// Removes the encrypted manifest, legacy plaintext file, ALL `.bak` / corrupt copies, and all stored images.
    public func clearAllData() {
        let fm = FileManager.default
        if let entries = try? fm.contentsOfDirectory(at: directoryURL, includingPropertiesForKeys: nil) {
            for url in entries {
                let name = url.lastPathComponent
                if name == "clipboard-history.enc"
                    || name == "clipboard-history.json"
                    || name.hasPrefix("clipboard-history.") && name.hasSuffix(".bak") {
                    try? fm.removeItem(at: url)
                }
            }
        }
        try? fm.removeItem(at: imagesDirectoryURL)
    }

    // MARK: - Private

    private func loadEncrypted(config: ClipboardConfiguration, now: Date) -> ClipboardStorageLoadResult {
        switch keyStore.loadKey() {
        case .failed(let msg):
            return ClipboardStorageLoadResult(
                items: [],
                status: .keychainUnavailable(msg),
                notice: "Keychain is unavailable (\(msg)). Existing encrypted clipboard history was left untouched.",
                isPersistencePaused: true
            )
        case .notFound:
            // NEVER mint a replacement key over an existing encrypted file!
            return ClipboardStorageLoadResult(
                items: [],
                status: .keyMissingForEncryptedData(backupPath: encryptedManifestURL.path),
                notice: "Encryption key is missing from Keychain. Existing encrypted history was preserved and will not be overwritten.",
                isPersistencePaused: true
            )
        case .found(let key):
            cachedKey = key
            let data: Data
            do {
                data = try Data(contentsOf: encryptedManifestURL)
            } catch {
                let backupPath = backupCorruptFile(at: encryptedManifestURL, suffix: "unreadable.enc.bak")
                return ClipboardStorageLoadResult(
                    items: [],
                    status: .corruptFileBackedUp(backupPath: backupPath),
                    notice: "Could not read encrypted clipboard history. Backed up to \(URL(fileURLWithPath: backupPath).lastPathComponent).",
                    isPersistencePaused: true
                )
            }

            do {
                let plaintext = try ClipboardCryptoBox.open(data, using: key)
                let decoded = try JSONDecoder().decode([ClipboardItem].self, from: plaintext)
                let retained = ClipboardLogic.applyRetentionAndCap(decoded, config: config, now: now)

                // On a later launch after migration, delete the single plaintext migration backup automatically!
                var notice: String?
                let fm = FileManager.default
                if fm.fileExists(atPath: legacyBackupURL.path) {
                    try? fm.removeItem(at: legacyBackupURL)
                    notice = "Encrypted clipboard history verified — removed the temporary plaintext migration backup."
                }
                return ClipboardStorageLoadResult(
                    items: retained,
                    status: .healthy,
                    notice: notice,
                    isPersistencePaused: false
                )
            } catch {
                let backupPath = backupCorruptFile(at: encryptedManifestURL, suffix: "corrupt.enc.bak")
                return ClipboardStorageLoadResult(
                    items: [],
                    status: .corruptFileBackedUp(backupPath: backupPath),
                    notice: "Encrypted clipboard history could not be decrypted and was backed up to \(URL(fileURLWithPath: backupPath).lastPathComponent). Existing file was not overwritten.",
                    isPersistencePaused: true
                )
            }
        }
    }

    private func migrateLegacyPlaintext(config: ClipboardConfiguration, now: Date) -> ClipboardStorageLoadResult {
        let fm = FileManager.default

        // 1. Ensure Keychain key is available BEFORE touching legacy plaintext data.
        let key: SymmetricKey
        switch resolveOrCreateKey(allowCreate: true) {
        case .success(let k): key = k
        case .failure(let err):
            let readOnlyItems = (try? Data(contentsOf: legacyPlaintextURL))
                .flatMap { try? JSONDecoder().decode([ClipboardItem].self, from: $0) }
                .map { ClipboardLogic.applyRetentionAndCap($0, config: config, now: now) } ?? []
            return ClipboardStorageLoadResult(
                items: readOnlyItems,
                status: .keychainUnavailable(err.message),
                notice: "Keychain unavailable (\(err.message)). Kept legacy clipboard-history.json untouched and paused saves.",
                isPersistencePaused: true
            )
        }

        // 2. Create ONE plaintext backup (0600) before migration.
        do {
            try fm.createDirectory(at: directoryURL, withIntermediateDirectories: true)
            if fm.fileExists(atPath: legacyBackupURL.path) {
                try fm.removeItem(at: legacyBackupURL)
            }
            try fm.copyItem(at: legacyPlaintextURL, to: legacyBackupURL)
            try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: legacyBackupURL.path)
        } catch {
            return ClipboardStorageLoadResult(
                items: [],
                status: .writeFailed("Could not create migration backup: \(error.localizedDescription)"),
                notice: "Could not back up legacy clipboard history. Original file was left untouched.",
                isPersistencePaused: true
            )
        }

        // 3. Decode legacy JSON; if corrupt, rename to corrupt backup and stop.
        let legacyData: Data
        let decoded: [ClipboardItem]
        do {
            legacyData = try Data(contentsOf: legacyPlaintextURL)
            decoded = try JSONDecoder().decode([ClipboardItem].self, from: legacyData)
        } catch {
            let backupPath = backupCorruptFile(at: legacyPlaintextURL, suffix: "corrupt.json.bak")
            return ClipboardStorageLoadResult(
                items: [],
                status: .corruptFileBackedUp(backupPath: backupPath),
                notice: "Legacy clipboard history was unreadable and backed up to \(URL(fileURLWithPath: backupPath).lastPathComponent).",
                isPersistencePaused: true
            )
        }

        // 4. Extract inline images to separate encrypted files (<= 5 MB), enforce 200 MB cap keeping pinned items.
        var migratedItems: [ClipboardItem] = []
        let retained = ClipboardLogic.applyRetentionAndCap(decoded, config: config, now: now)
        let capped = ClipboardLogic.enforceStorageCap(existing: retained, newItemBytes: 0)
        for item in capped.kept {
            if item.kind == .image, let rawImage = item.imageData, !rawImage.isEmpty {
                guard rawImage.count <= ClipboardLogic.defaultMaxImageBytes else { continue }
                let fileName = "\(item.id.uuidString).enc"
                if case .success = saveImageData(rawImage, fileName: fileName) {
                    var updated = item.withoutInlineImageData()
                    updated.imageFileName = fileName
                    updated.imageByteCount = rawImage.count
                    migratedItems.append(updated)
                }
            } else {
                migratedItems.append(item)
            }
        }

        // 5. Save encrypted manifest and verify read-back round-trip before removing original plaintext file.
        if case .failure(let err) = save(items: migratedItems) {
            return ClipboardStorageLoadResult(
                items: retained,
                status: .writeFailed(err.message),
                notice: "Could not encrypt clipboard history (\(err.message)). Original file left untouched.",
                isPersistencePaused: true
            )
        }

        guard let verifyBytes = try? Data(contentsOf: encryptedManifestURL),
              let verifyPlain = try? ClipboardCryptoBox.open(verifyBytes, using: key),
              let verifiedItems = try? JSONDecoder().decode([ClipboardItem].self, from: verifyPlain),
              verifiedItems.count == migratedItems.count else {
            return ClipboardStorageLoadResult(
                items: retained,
                status: .writeFailed("Encrypted verification check failed."),
                notice: "Migration verification failed. Original plaintext file left untouched.",
                isPersistencePaused: true
            )
        }

        // Remove the original plaintext file so ONLY ONE plaintext backup (`legacyBackupURL`) remains.
        try? fm.removeItem(at: legacyPlaintextURL)

        return ClipboardStorageLoadResult(
            items: verifiedItems,
            status: .healthy,
            notice: "Clipboard history encrypted. One temporary plaintext backup will be removed automatically on the next launch.",
            isPersistencePaused: false
        )
    }

    private func resolveOrCreateKey(allowCreate: Bool) -> Result<SymmetricKey, ClipboardKeyStoreError> {
        if let cachedKey {
            return .success(cachedKey)
        }
        switch keyStore.loadKey() {
        case .found(let key):
            cachedKey = key
            return .success(key)
        case .failed(let msg):
            return .failure(ClipboardKeyStoreError(msg))
        case .notFound:
            guard allowCreate else {
                return .failure(ClipboardKeyStoreError("Key not found in Keychain."))
            }
            let newKey = SymmetricKey(size: .bits256)
            switch keyStore.saveKey(newKey) {
            case .success:
                cachedKey = newKey
                return .success(newKey)
            case .failure(let err):
                return .failure(err)
            }
        }
    }

    private func backupCorruptFile(at source: URL, suffix: String) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let stamp = formatter.string(from: .now)
        let dest = directoryURL.appendingPathComponent("clipboard-history.\(stamp).\(suffix)", isDirectory: false)
        let fm = FileManager.default
        if fm.fileExists(atPath: source.path) {
            try? fm.copyItem(at: source, to: dest)
            try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: dest.path)
        }
        return dest.path
    }
}
