import AppKit
import Foundation
import OrbitCore

private final class ClipboardWorkspaceObserverToken: @unchecked Sendable {
    private let token: any NSObjectProtocol
    init(token: any NSObjectProtocol) { self.token = token }
    deinit { NSWorkspace.shared.notificationCenter.removeObserver(token) }
}

/// Local-only, AES-256-GCM encrypted clipboard history monitor using `NSPasteboard.general.changeCount`.
/// - Zero uploads or network calls.
/// - Respects password-manager exclusions with a 1.5 s grace window + `org.nspasteboard.ConcealedType`.
/// - Stores images (`<= 5 MB`) as separate encrypted files with a `200 MB` total cap (pinned items never evicted).
/// - Flushes pending edits synchronously on quit and never overwrites unreadable files with an empty list.
@MainActor
final class ClipboardMonitorService: ObservableObject {
    @Published private(set) var items: [ClipboardItem] = []
    @Published var config: ClipboardConfiguration
    @Published var storageNotice: String?
    @Published var lastSkippedReason: String?
    @Published private(set) var isPersistencePaused = false
    @Published private(set) var storageStatus: ClipboardStorageStatus = .healthy
    @Published private(set) var thumbnailCache: [UUID: NSImage] = [:]

    private let preferences: any OrbitPreferencesStore
    private let engine: ClipboardStorageEngine
    private var lastChangeCount: Int
    private var lastExcludedAppActiveAt: Date?
    private var pollTask: Task<Void, Never>?
    private var saveTask: Task<Void, Never>?
    private var hasPendingSave = false
    private var imageDecodeTask: Task<Void, Never>?
    private var thumbnailInFlight: Set<UUID> = []
    private var activationObserver: ClipboardWorkspaceObserverToken?

    nonisolated private static let maxImageBytes = ClipboardLogic.defaultMaxImageBytes // 5 MB
    nonisolated private static let maxRawTiffDecodeBytes = 24 * 1024 * 1024

    init(
        preferences: any OrbitPreferencesStore = UserDefaultsPreferencesStore(),
        storageDirectoryURL: URL? = nil,
        keyStore: (any ClipboardKeyStoring)? = nil
    ) {
        self.preferences = preferences
        self.config = ClipboardConfiguration.decoded(from: preferences.string(forKey: OrbitPreferenceKey.clipboardConfiguration))
        let dir = storageDirectoryURL ?? Self.defaultStorageDirectoryURL()
        self.engine = ClipboardStorageEngine(
            directoryURL: dir,
            keyStore: keyStore ?? ClipboardKeychainStore()
        )
        self.lastChangeCount = NSPasteboard.general.changeCount
        observeExcludedAppActivations()
        loadFromDisk()
        startPolling()
    }

    deinit {
        pollTask?.cancel()
        saveTask?.cancel()
        imageDecodeTask?.cancel()
    }

    func retryStorageLoad() {
        loadFromDisk()
    }

    func updateConfig(_ newConfig: ClipboardConfiguration) {
        config = newConfig
        if let encoded = newConfig.encodedString() {
            preferences.set(encoded, forKey: OrbitPreferenceKey.clipboardConfiguration)
        }
        items = ClipboardLogic.applyRetentionAndCap(items, config: newConfig)
        scheduleSave()
    }

    func setPaused(_ paused: Bool) {
        var updated = config
        updated.isPaused = paused
        updateConfig(updated)
    }

    func imageData(for item: ClipboardItem) -> Data? {
        if let inline = item.imageData { return inline }
        guard let fileName = item.imageFileName else { return nil }
        return engine.loadImageData(fileName: fileName)
    }

    /// Decrypts and decodes an image thumbnail off the main thread, caching it strictly in memory.
    func requestThumbnail(for item: ClipboardItem) {
        guard item.kind == .image,
              thumbnailCache[item.id] == nil,
              !thumbnailInFlight.contains(item.id) else { return }
        let id = item.id
        let inline = item.imageData
        let fileName = item.imageFileName
        let eng = engine
        thumbnailInFlight.insert(id)

        Task.detached(priority: .utility) { [weak self] in
            let rawData: Data? = inline ?? fileName.flatMap { eng.loadImageData(fileName: $0) }
            let image = rawData.flatMap { NSImage(data: $0) }
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.thumbnailInFlight.remove(id)
                guard let image else { return }
                // Bound memory-only cache to 60 thumbnails.
                if self.thumbnailCache.count >= 60, let firstKey = self.thumbnailCache.keys.first {
                    self.thumbnailCache.removeValue(forKey: firstKey)
                }
                self.thumbnailCache[id] = image
            }
        }
    }

    func clearThumbnailCache() {
        thumbnailCache.removeAll()
        thumbnailInFlight.removeAll()
    }

    func copyToPasteboard(_ item: ClipboardItem) {
        let pb = NSPasteboard.general
        pb.clearContents()
        switch item.kind {
        case .image:
            if let data = imageData(for: item) {
                pb.setData(data, forType: .png)
            } else {
                lastSkippedReason = "Stored image could not be decrypted or is missing."
            }
        case .richText:
            if let rtf = item.rtfData {
                pb.setData(rtf, forType: .rtf)
            }
            if let text = item.textContent {
                pb.setString(text, forType: .string)
            }
        case .url:
            if let text = item.textContent {
                pb.setString(text, forType: .string)
                if let url = URL(string: text) {
                    pb.setString(url.absoluteString, forType: .URL)
                }
            }
        case .text:
            if let text = item.textContent {
                pb.setString(text, forType: .string)
            }
        }
        // Sync changeCount so our own re-copy doesn't trigger a redundant poll cycle.
        lastChangeCount = pb.changeCount
    }

    func togglePin(id: UUID) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        items[idx].isPinned.toggle()
        scheduleSave()
    }

    func toggleFavorite(id: UUID) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        items[idx].isFavorite.toggle()
        scheduleSave()
    }

    func deleteItem(id: UUID) {
        if let existing = items.first(where: { $0.id == id }) {
            engine.deleteImageFile(fileName: existing.imageFileName)
        }
        thumbnailCache.removeValue(forKey: id)
        thumbnailInFlight.remove(id)
        items.removeAll { $0.id == id }
        scheduleSave()
    }

    /// Clears clipboard history. When `keepPinned == false`, also deletes ALL backups,
    /// corrupt copies, encrypted image files from disk, and clears the in-memory thumbnail cache.
    func clearHistory(keepPinned: Bool = true) {
        if keepPinned {
            let removed = items.filter { !$0.isPinned }
            for item in removed {
                engine.deleteImageFile(fileName: item.imageFileName)
                thumbnailCache.removeValue(forKey: item.id)
                thumbnailInFlight.remove(item.id)
            }
            items = items.filter(\.isPinned)
            scheduleSave()
        } else {
            saveTask?.cancel()
            hasPendingSave = false
            items = []
            clearThumbnailCache()
            engine.clearAllData()
            storageStatus = .healthy
            isPersistencePaused = false
            storageNotice = nil
            lastSkippedReason = nil
        }
    }

    func tearDown() {
        pollTask?.cancel()
        pollTask = nil
        imageDecodeTask?.cancel()
        imageDecodeTask = nil
        flushPendingSave()
    }

    /// Synchronously flushes any queued edit to encrypted disk storage before quit.
    func flushPendingSave() {
        saveTask?.cancel()
        saveTask = nil
        guard hasPendingSave, !isPersistencePaused else { return }
        hasPendingSave = false
        if case .failure(let err) = engine.save(items: items) {
            storageStatus = .writeFailed(err.message)
            storageNotice = "Could not save clipboard history on quit: \(err.message)"
            OrbitLogger.app.error("Failed to flush clipboard history: \(err.message, privacy: .public)")
        }
    }

    // MARK: - Excluded App Observation (1.5 s grace window)

    private func observeExcludedAppActivations() {
        if let front = NSWorkspace.shared.frontmostApplication,
           ClipboardLogic.isExcludedApp(bundleID: front.bundleIdentifier, excluded: config.excludedBundleIdentifiers) {
            lastExcludedAppActiveAt = .now
        }
        let token = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else {
                return
            }
            let bundleID = app.bundleIdentifier
            Task { @MainActor [weak self] in
                guard let self else { return }
                if ClipboardLogic.isExcludedApp(bundleID: bundleID, excluded: self.config.excludedBundleIdentifiers) {
                    self.lastExcludedAppActiveAt = .now
                }
            }
        }
        activationObserver = ClipboardWorkspaceObserverToken(token: token)
    }

    // MARK: - Polling

    private func startPolling() {
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                let paused = self?.config.isPaused ?? true
                try? await Task.sleep(for: .milliseconds(paused ? 2_500 : 900))
                guard !Task.isCancelled, let self else { break }
                self.checkPasteboard()
            }
        }
    }

    private func checkPasteboard() {
        guard !config.isPaused else {
            lastChangeCount = NSPasteboard.general.changeCount
            return
        }
        let pb = NSPasteboard.general
        let currentCount = pb.changeCount
        guard currentCount != lastChangeCount else { return }
        lastChangeCount = currentCount

        let sourceApp = NSWorkspace.shared.frontmostApplication
        let sourceBundleID = sourceApp?.bundleIdentifier
        if ClipboardLogic.isExcludedApp(bundleID: sourceBundleID, excluded: config.excludedBundleIdentifiers) {
            lastExcludedAppActiveAt = .now
            return
        }
        // 1.5 s grace window after an excluded app (e.g. password manager) was active.
        if ClipboardLogic.isWithinExcludedGraceWindow(lastExcludedActiveAt: lastExcludedAppActiveAt) {
            lastSkippedReason = "Skipped item copied shortly after switching from an excluded app."
            return
        }

        let typeNames = (pb.types ?? []).map(\.rawValue)
        if config.ignoreConcealedTypes && ClipboardLogic.containsConcealedType(typeNames) {
            return
        }

        let sourceName = sourceApp?.localizedName
        let plainText = pb.string(forType: .string)
        let hasPlainText = !(plainText?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)

        if config.storeImages && !hasPlainText {
            if let pngData = pb.data(forType: .png), !pngData.isEmpty {
                guard pngData.count <= Self.maxImageBytes else {
                    lastSkippedReason = "Skipped image (\(OrbitFormat.memoryBytes(UInt64(pngData.count)))) — exceeds the 5 MB image limit."
                    return
                }
                insertImageItem(pngData: pngData, sourceName: sourceName, sourceBundleID: sourceBundleID)
                return
            } else if let tiffData = pb.data(forType: .tiff), !tiffData.isEmpty {
                guard tiffData.count <= Self.maxRawTiffDecodeBytes else {
                    lastSkippedReason = "Skipped image — raw TIFF exceeds decode limit."
                    return
                }
                imageDecodeTask?.cancel()
                imageDecodeTask = Task.detached(priority: .utility) { [weak self] in
                    guard let pngData = Self.compressedPNG(from: tiffData),
                          !pngData.isEmpty,
                          !Task.isCancelled else { return }
                    await MainActor.run { [weak self] in
                        guard let self, !self.config.isPaused else { return }
                        guard pngData.count <= Self.maxImageBytes else {
                            self.lastSkippedReason = "Skipped image (\(OrbitFormat.memoryBytes(UInt64(pngData.count)))) — exceeds the 5 MB image limit."
                            return
                        }
                        self.insertImageItem(pngData: pngData, sourceName: sourceName, sourceBundleID: sourceBundleID)
                    }
                }
                return
            }
        }

        var captured: ClipboardItem?
        if let rtf = pb.data(forType: .rtf), let text = plainText, !text.isEmpty {
            let trimmedText = String(text.prefix(50_000))
            captured = ClipboardItem(
                kind: .richText,
                textContent: trimmedText,
                rtfData: rtf.count <= 256 * 1024 ? rtf : nil,
                sourceAppName: sourceName,
                sourceBundleID: sourceBundleID,
                contentHash: ClipboardLogic.stableHash(for: trimmedText)
            )
        }

        if captured == nil, let raw = plainText {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return }
            let capped = String(raw.prefix(50_000))
            let isURL = Self.isWebURL(trimmed)
            captured = ClipboardItem(
                kind: isURL ? .url : .text,
                textContent: capped,
                sourceAppName: sourceName,
                sourceBundleID: sourceBundleID,
                contentHash: ClipboardLogic.stableHash(for: capped)
            )
        }

        guard let item = captured else { return }
        let capResult = ClipboardLogic.enforceStorageCap(existing: items, newItemBytes: item.sizeBytes)
        guard capResult.canFitNewItem else {
            lastSkippedReason = "Skipped item — pinned items fill the 200 MB clipboard storage cap."
            return
        }
        for evicted in capResult.evicted {
            engine.deleteImageFile(fileName: evicted.imageFileName)
        }
        lastSkippedReason = nil
        items = ClipboardLogic.deduplicateAndInsert(item, into: capResult.kept, config: config)
        scheduleSave()
    }

    private func insertImageItem(pngData: Data, sourceName: String?, sourceBundleID: String?) {
        let capResult = ClipboardLogic.enforceStorageCap(existing: items, newItemBytes: pngData.count)
        guard capResult.canFitNewItem else {
            lastSkippedReason = "Skipped image — pinned items fill the 200 MB clipboard storage cap."
            return
        }
        let id = UUID()
        let fileName = "\(id.uuidString).enc"
        if !isPersistencePaused {
            if case .failure(let err) = engine.saveImageData(pngData, fileName: fileName) {
                lastSkippedReason = "Skipped image — \(err.message)"
                return
            }
        }
        for evicted in capResult.evicted {
            engine.deleteImageFile(fileName: evicted.imageFileName)
        }
        let item = ClipboardItem(
            id: id,
            kind: .image,
            imageData: nil,
            imageFileName: fileName,
            imageByteCount: pngData.count,
            sourceAppName: sourceName,
            sourceBundleID: sourceBundleID,
            contentHash: ClipboardLogic.stableHash(for: pngData)
        )
        lastSkippedReason = nil
        items = ClipboardLogic.deduplicateAndInsert(item, into: capResult.kept, config: config)
        scheduleSave()
    }

    nonisolated private static func compressedPNG(from tiffData: Data?) -> Data? {
        guard let tiffData, let rep = NSBitmapImageRep(data: tiffData) else { return nil }
        return rep.representation(using: .png, properties: [:])
    }

    private static func isWebURL(_ candidate: String) -> Bool {
        guard !candidate.contains("\n"),
              !candidate.contains(" "),
              let url = URL(string: candidate),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            return false
        }
        return url.host != nil
    }

    // MARK: - Encrypted Local Persistence

    private static func defaultStorageDirectoryURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("ORBIT", isDirectory: true)
    }

    private func loadFromDisk() {
        let result = engine.load(config: config)
        items = result.items
        storageStatus = result.status
        storageNotice = result.notice
        isPersistencePaused = result.isPersistencePaused
    }

    private func scheduleSave() {
        guard !isPersistencePaused else {
            lastSkippedReason = "Changes are kept in memory only while clipboard encryption is unavailable."
            return
        }
        hasPendingSave = true
        saveTask?.cancel()
        let snapshot = items
        let eng = engine
        saveTask = Task.detached(priority: .utility) { [weak self] in
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            let result = eng.save(items: snapshot)
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.hasPendingSave = false
                if case .failure(let err) = result {
                    self.storageStatus = .writeFailed(err.message)
                    self.storageNotice = "Could not save encrypted clipboard history: \(err.message)"
                    OrbitLogger.app.error("Failed to save clipboard history: \(err.message, privacy: .public)")
                }
            }
        }
    }
}
