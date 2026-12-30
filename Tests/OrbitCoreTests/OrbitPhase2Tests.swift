import CryptoKit
import Foundation
import XCTest
@testable import OrbitCore

private final class MockClipboardKeyStore: ClipboardKeyStoring, @unchecked Sendable {
    var storedKey: SymmetricKey?
    var failLoadWith: String?
    var failSaveWith: String?
    var saveCount = 0

    func loadKey() -> ClipboardKeyFetchResult {
        if let failLoadWith { return .failed(failLoadWith) }
        if let storedKey { return .found(storedKey) }
        return .notFound
    }

    func saveKey(_ key: SymmetricKey) -> Result<Void, ClipboardKeyStoreError> {
        if let failSaveWith { return .failure(ClipboardKeyStoreError(failSaveWith)) }
        saveCount += 1
        storedKey = key
        return .success(())
    }
}

final class OrbitPhase2Tests: XCTestCase {
    private func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("orbit-phase2-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    // MARK: - Disk Scanner Core

    func testDiskScannerIncludesHiddenFilesFindsNestedLargeFilesAndSkipsSymlinks() throws {
        let root = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: root) }

        let nested = root.appendingPathComponent("Projects/Nested", isDirectory: true)
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)

        let hiddenFile = root.appendingPathComponent(".hidden-cache")
        let hiddenData = Data(repeating: 0xAA, count: 4096)
        try hiddenData.write(to: hiddenFile)

        let largeNested = nested.appendingPathComponent("big-video.bin")
        let largeData = Data(repeating: 0xBB, count: 20_000)
        try largeData.write(to: largeNested)

        // Symlink pointing back to root (must be skipped safely without looping).
        let loopLink = nested.appendingPathComponent("loop-to-root")
        try? FileManager.default.createSymbolicLink(at: loopLink, withDestinationURL: root)

        let measure = DiskScannerCore.measureDirectory(
            at: root,
            category: .documents,
            largeFileThresholdBytes: 10_000,
            collectLargeFiles: true
        )

        XCTAssertGreaterThanOrEqual(measure.bytes, UInt64(hiddenData.count + largeData.count))
        XCTAssertEqual(measure.largeFiles.count, 1)
        XCTAssertEqual(measure.largeFiles.first?.name, "big-video.bin")
        XCTAssertFalse(measure.isPartial)
    }

    func testDiskScannerCountsPackageSizeButExcludesPackageChildrenFromLargeFiles() throws {
        let root = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: root) }

        // `.rtfd` / `.photoslibrary` / `.app` are recognized as packages on macOS.
        let pkg = root.appendingPathComponent("Sample.app", isDirectory: true)
        let contents = pkg.appendingPathComponent("Contents/MacOS", isDirectory: true)
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let insidePkgFile = contents.appendingPathComponent("huge-binary")
        let pkgData = Data(repeating: 0xCC, count: 25_000)
        try pkgData.write(to: insidePkgFile)

        let measure = DiskScannerCore.measureDirectory(
            at: root,
            category: .documents,
            largeFileThresholdBytes: 10_000,
            collectLargeFiles: true
        )

        XCTAssertGreaterThanOrEqual(measure.bytes, UInt64(pkgData.count))
        XCTAssertTrue(measure.largeFiles.isEmpty, "Files inside a package must never be listed as separate large files.")
    }

    func testDiskScanResultUniqueTotalBytesExcludesLargeFiles() {
        let summaries = [
            DiskCategorySummary(category: .downloads, totalBytes: 500, itemCount: 2),
            DiskCategorySummary(category: .documents, totalBytes: 300, itemCount: 1),
            DiskCategorySummary(category: .largeFiles, totalBytes: 400, itemCount: 1)
        ]
        let result = DiskScanResult(
            volume: .empty,
            categorySummaries: summaries,
            items: [],
            skippedRestrictedCount: 0
        )
        XCTAssertEqual(result.uniqueTotalBytes, 800)
    }

    // MARK: - Metrics History Rollups

    func testHistoryRollupsPreserveAveragesPeaksRetentionAndClear() async {
        let store = MetricsHistoryStore(inMemory: true, retentionPolicy: .sevenDays)
        let now = Date(timeIntervalSince1970: 1_800_000_000)

        // Two samples in the same minute bucket 2 days ago (older than 24h raw window).
        let oldBucketBase = now.addingTimeInterval(-2 * 86_400)
        let old1 = HistorySample(timestamp: oldBucketBase.addingTimeInterval(5), cpuTotal: 0.20, cpuUser: 0.15, cpuSystem: 0.05, memoryUsedBytes: 4_000, memoryPhysicalBytes: 16_000, swapUsedBytes: 0, pressureLevel: .normal)
        let old2 = HistorySample(timestamp: oldBucketBase.addingTimeInterval(25), cpuTotal: 0.80, cpuUser: 0.60, cpuSystem: 0.20, memoryUsedBytes: 6_000, memoryPhysicalBytes: 16_000, swapUsedBytes: 0, pressureLevel: .warning)

        // One sample 10 days ago (outside 7-day retention).
        let expired = HistorySample(timestamp: now.addingTimeInterval(-10 * 86_400), cpuTotal: 0.90, cpuUser: 0.70, cpuSystem: 0.20, memoryUsedBytes: 8_000, memoryPhysicalBytes: 16_000, swapUsedBytes: 0, pressureLevel: .critical)

        // One recent sample (inside 24h raw window).
        let recent = HistorySample(timestamp: now.addingTimeInterval(-60), cpuTotal: 0.30, cpuUser: 0.20, cpuSystem: 0.10, memoryUsedBytes: 5_000, memoryPhysicalBytes: 16_000, swapUsedBytes: 0, pressureLevel: .normal)

        await store.append(old1)
        await store.append(old2)
        await store.append(expired)
        await store.append(recent)
        await store.prune(now: now)

        let rawCount = await store.sampleCount()
        let rollupCount = await store.rollupCount()
        XCTAssertEqual(rawCount, 1)
        XCTAssertEqual(rollupCount, 1)

        let queried = await store.query(range: .sevenDays, now: now, maxPoints: 50)
        XCTAssertEqual(queried.count, 2)
        XCTAssertEqual(queried[0].cpuTotal, 0.50, accuracy: 0.001)
        XCTAssertEqual(queried[0].cpuTotalPeak ?? 0, 0.80, accuracy: 0.001)
        XCTAssertEqual(queried[0].pressureLevel, .warning)
        XCTAssertEqual(queried[1].cpuTotal, 0.30, accuracy: 0.001)

        // Shrinking retention to 1 hour purges rollups too.
        await store.updateRetention(.oneHour)
        let rollupsAfterShrink = await store.rollupCount()
        XCTAssertEqual(rollupsAfterShrink, 0)

        // Clear removes both tables.
        await store.clear()
        let finalRaw = await store.sampleCount()
        let finalRollup = await store.rollupCount()
        XCTAssertEqual(finalRaw, 0)
        XCTAssertEqual(finalRollup, 0)
    }

    func testHistoryRangeSupportedByRetentionPolicy() {
        XCTAssertTrue(HistoryRange.fiveMinutes.isSupported(by: .oneHour))
        XCTAssertTrue(HistoryRange.oneHour.isSupported(by: .oneHour))
        XCTAssertFalse(HistoryRange.oneDay.isSupported(by: .oneHour))
        XCTAssertFalse(HistoryRange.sevenDays.isSupported(by: .oneDay))
        XCTAssertTrue(HistoryRange.sevenDays.isSupported(by: .sevenDays))
        XCTAssertTrue(HistoryRange.sevenDays.isSupported(by: .thirtyDays))
    }

    // MARK: - Clipboard Crypto, Migration & Failure Modes

    func testClipboardCryptoBoxRoundTripAndTamperRejection() throws {
        let key = SymmetricKey(size: .bits256)
        let secret = Data("hello orbit secret".utf8)
        let sealed = try ClipboardCryptoBox.seal(secret, using: key)
        XCTAssertNotEqual(sealed, secret)
        XCTAssertEqual(try ClipboardCryptoBox.open(sealed, using: key), secret)

        var tampered = sealed
        tampered[tampered.count - 1] ^= 0xFF
        XCTAssertThrowsError(try ClipboardCryptoBox.open(tampered, using: key))
    }

    func testLegacyMigrationCreatesSingleBackupThenDeletesItOnLaterLaunch() throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let keyStore = MockClipboardKeyStore()
        let engine = ClipboardStorageEngine(directoryURL: dir, keyStore: keyStore)

        let pngBytes = Data(repeating: 0x11, count: 1024)
        let legacyItems = [
            ClipboardItem(kind: .text, textContent: "migrated text", contentHash: ClipboardLogic.stableHash(for: "migrated text")),
            ClipboardItem(kind: .image, imageData: pngBytes, contentHash: ClipboardLogic.stableHash(for: pngBytes))
        ]
        let legacyData = try JSONEncoder().encode(legacyItems)
        try legacyData.write(to: engine.legacyPlaintextURL)

        // First launch: migrates, removes original plaintext, keeps ONE plaintext backup.
        let firstLoad = engine.load(config: .default)
        XCTAssertEqual(firstLoad.status, .healthy)
        XCTAssertEqual(firstLoad.items.count, 2)
        XCTAssertFalse(FileManager.default.fileExists(atPath: engine.legacyPlaintextURL.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: engine.encryptedManifestURL.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: engine.legacyBackupURL.path))

        // Image stored as separate encrypted file.
        let migratedImage = firstLoad.items.first { $0.kind == .image }
        XCTAssertNotNil(migratedImage?.imageFileName)
        XCTAssertNil(migratedImage?.imageData)
        XCTAssertEqual(engine.loadImageData(fileName: migratedImage!.imageFileName!), pngBytes)

        // Second launch: encrypted history loads cleanly & auto-deletes the single plaintext backup.
        let engine2 = ClipboardStorageEngine(directoryURL: dir, keyStore: keyStore)
        let secondLoad = engine2.load(config: .default)
        XCTAssertEqual(secondLoad.status, .healthy)
        XCTAssertEqual(secondLoad.items.count, 2)
        XCTAssertFalse(FileManager.default.fileExists(atPath: engine2.legacyBackupURL.path))
        XCTAssertNotNil(secondLoad.notice)
    }

    func testKeychainFailureAndMissingKeyAndCorruptFileNeverOverwriteData() throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        // 1. Keychain locked during legacy migration keeps plaintext intact & pauses persistence.
        let lockedStore = MockClipboardKeyStore()
        lockedStore.failLoadWith = "Keychain locked"
        let engineLocked = ClipboardStorageEngine(directoryURL: dir, keyStore: lockedStore)
        let sampleItem = [ClipboardItem(kind: .text, textContent: "keep me", contentHash: "abc")]
        try JSONEncoder().encode(sampleItem).write(to: engineLocked.legacyPlaintextURL)

        let lockedResult = engineLocked.load(config: .default)
        XCTAssertTrue(lockedResult.isPersistencePaused)
        XCTAssertEqual(lockedResult.items.count, 1)
        XCTAssertTrue(FileManager.default.fileExists(atPath: engineLocked.legacyPlaintextURL.path))

        // 2. Missing key over existing encrypted manifest refuses to overwrite or mint a new key.
        let workingStore = MockClipboardKeyStore()
        let engineEnc = ClipboardStorageEngine(directoryURL: dir, keyStore: workingStore)
        try? FileManager.default.removeItem(at: engineEnc.legacyPlaintextURL)
        _ = engineEnc.save(items: sampleItem)
        XCTAssertTrue(FileManager.default.fileExists(atPath: engineEnc.encryptedManifestURL.path))

        let emptyStore = MockClipboardKeyStore()
        let missingKeyEngine = ClipboardStorageEngine(directoryURL: dir, keyStore: emptyStore)
        let missingKeyResult = missingKeyEngine.load(config: .default)
        XCTAssertTrue(missingKeyResult.isPersistencePaused)
        XCTAssertEqual(emptyStore.saveCount, 0)
        if case .keyMissingForEncryptedData = missingKeyResult.status { } else {
            XCTFail("Expected keyMissingForEncryptedData, got \(missingKeyResult.status)")
        }

        // 3. Corrupt ciphertext backs up file and pauses persistence instead of wiping.
        try Data("corrupted-not-valid".utf8).write(to: engineEnc.encryptedManifestURL)
        let corruptResult = engineEnc.load(config: .default)
        XCTAssertTrue(corruptResult.isPersistencePaused)
        if case .corruptFileBackedUp(let backupPath) = corruptResult.status {
            XCTAssertTrue(FileManager.default.fileExists(atPath: backupPath))
        } else {
            XCTFail("Expected corruptFileBackedUp, got \(corruptResult.status)")
        }

        // 4. clearAllData deletes manifest, backups, corrupt copies, and images.
        _ = engineEnc.saveImageData(Data([1, 2, 3]), fileName: "test.enc")
        engineEnc.clearAllData()
        XCTAssertFalse(FileManager.default.fileExists(atPath: engineEnc.encryptedManifestURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: engineEnc.imagesDirectoryURL.path))
        let remaining = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        XCTAssertTrue(remaining.isEmpty, "Expected all backups and images deleted, found: \(remaining)")
    }

    func testClipboardStorageCapNeverEvictsPinnedItemsAndGraceWindow() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let pinned = ClipboardItem(kind: .image, imageByteCount: 150, createdAt: now.addingTimeInterval(-100), isPinned: true, contentHash: "p1")
        let oldUnpinned = ClipboardItem(kind: .image, imageByteCount: 40, createdAt: now.addingTimeInterval(-50), isPinned: false, contentHash: "u1")

        // New item (40B) fits by evicting oldUnpinned (40B): 150 + 40 <= 200.
        let fit = ClipboardLogic.enforceStorageCap(existing: [pinned, oldUnpinned], newItemBytes: 40, maxTotalBytes: 200)
        XCTAssertTrue(fit.canFitNewItem)
        XCTAssertEqual(fit.evicted.map(\.id), [oldUnpinned.id])
        XCTAssertEqual(fit.kept.map(\.id), [pinned.id])

        // New item (60B) cannot fit without evicting pinned (150 + 60 > 200) -> skip new item.
        let tooBig = ClipboardLogic.enforceStorageCap(existing: [pinned, oldUnpinned], newItemBytes: 60, maxTotalBytes: 200)
        XCTAssertFalse(tooBig.canFitNewItem)
        XCTAssertTrue(tooBig.evicted.isEmpty)

        // Excluded-app 1.5s grace window.
        XCTAssertTrue(ClipboardLogic.isWithinExcludedGraceWindow(lastExcludedActiveAt: now.addingTimeInterval(-1.0), now: now))
        XCTAssertFalse(ClipboardLogic.isWithinExcludedGraceWindow(lastExcludedActiveAt: now.addingTimeInterval(-1.6), now: now))
        XCTAssertFalse(ClipboardLogic.isWithinExcludedGraceWindow(lastExcludedActiveAt: nil, now: now))
    }
}
