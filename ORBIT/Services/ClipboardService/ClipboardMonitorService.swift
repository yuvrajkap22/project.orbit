import AppKit
import Foundation
import OrbitCore

/// Local-only clipboard history monitor using `NSPasteboard.general.changeCount`.
/// - Zero uploads or network calls.
/// - Respects password-manager exclusions and `org.nspasteboard.ConcealedType` / `TransientType`.
/// - Caps stored image size so memory & disk stay lightweight.
@MainActor
final class ClipboardMonitorService: ObservableObject {
    @Published private(set) var items: [ClipboardItem] = []
    @Published var config: ClipboardConfiguration

    private let preferences: any OrbitPreferencesStore
    private let storageURL: URL
    private var lastChangeCount: Int
    private var pollTask: Task<Void, Never>?
    private var saveTask: Task<Void, Never>?
    private var imageDecodeTask: Task<Void, Never>?

    nonisolated private static let maxImageBytes = 512 * 1024
    nonisolated private static let maxRawTiffDecodeBytes = 8 * 1024 * 1024

    init(
        preferences: any OrbitPreferencesStore = UserDefaultsPreferencesStore(),
        storageURL: URL? = nil
    ) {
        self.preferences = preferences
        self.config = ClipboardConfiguration.decoded(from: preferences.string(forKey: OrbitPreferenceKey.clipboardConfiguration))
        self.storageURL = storageURL ?? Self.defaultStorageURL()
        self.lastChangeCount = NSPasteboard.general.changeCount
        loadFromDisk()
        startPolling()
    }

    deinit {
        pollTask?.cancel()
        saveTask?.cancel()
        imageDecodeTask?.cancel()
    }

    func updateConfig(_ newConfig: ClipboardConfiguration) {
        config = newConfig
        if let encoded = newConfig.encodedString() {
            preferences.set(encoded, forKey: OrbitPreferenceKey.clipboardConfiguration)
        }
        items = ClipboardLogic.applyRetentionAndCap(items, config: newConfig)
        saveToDisk()
    }

    func setPaused(_ paused: Bool) {
        var updated = config
        updated.isPaused = paused
        updateConfig(updated)
    }

    func copyToPasteboard(_ item: ClipboardItem) {
        let pb = NSPasteboard.general
        pb.clearContents()
        switch item.kind {
        case .image:
            if let data = item.imageData {
                pb.setData(data, forType: .png)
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
        saveToDisk()
    }

    func toggleFavorite(id: UUID) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        items[idx].isFavorite.toggle()
        saveToDisk()
    }

    func deleteItem(id: UUID) {
        items.removeAll { $0.id == id }
        saveToDisk()
    }

    func clearHistory(keepPinned: Bool = true) {
        items = keepPinned ? items.filter(\.isPinned) : []
        saveToDisk()
    }

    func tearDown() {
        pollTask?.cancel()
        pollTask = nil
        imageDecodeTask?.cancel()
        imageDecodeTask = nil
        saveTask?.cancel()
        saveTask = nil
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

        // Check source app exclusions (e.g., 1Password, Bitwarden, Keychain Access).
        let sourceApp = NSWorkspace.shared.frontmostApplication
        let sourceBundleID = sourceApp?.bundleIdentifier
        if ClipboardLogic.isExcludedApp(bundleID: sourceBundleID, excluded: config.excludedBundleIdentifiers) {
            return
        }

        // Check sensitive/concealed pasteboard type markers.
        let typeNames = (pb.types ?? []).map(\.rawValue)
        if config.ignoreConcealedTypes && ClipboardLogic.containsConcealedType(typeNames) {
            return
        }

        let sourceName = sourceApp?.localizedName
        var captured: ClipboardItem?
        let plainText = pb.string(forType: .string)
        let hasPlainText = !(plainText?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)

        // Prefer image only when there is no plain text (avoids duplicating rich web selections
        // and avoids stalling @MainActor decoding large TIFF screenshots).
        if config.storeImages && !hasPlainText {
            if let pngData = pb.data(forType: .png), !pngData.isEmpty, pngData.count <= Self.maxImageBytes {
                captured = ClipboardItem(
                    kind: .image,
                    imageData: pngData,
                    sourceAppName: sourceName,
                    sourceBundleID: sourceBundleID,
                    contentHash: ClipboardLogic.stableHash(for: pngData)
                )
            } else if let tiffData = pb.data(forType: .tiff), !tiffData.isEmpty, tiffData.count <= Self.maxRawTiffDecodeBytes {
                let currentConfig = config
                imageDecodeTask?.cancel()
                imageDecodeTask = Task.detached(priority: .utility) { [weak self] in
                    guard let pngData = Self.compressedPNG(from: tiffData),
                          !pngData.isEmpty,
                          pngData.count <= Self.maxImageBytes,
                          !Task.isCancelled else { return }
                    let hash = ClipboardLogic.stableHash(for: pngData)
                    let item = ClipboardItem(
                        kind: .image,
                        imageData: pngData,
                        sourceAppName: sourceName,
                        sourceBundleID: sourceBundleID,
                        contentHash: hash
                    )
                    await MainActor.run { [weak self] in
                        guard let self, !self.config.isPaused else { return }
                        self.items = ClipboardLogic.deduplicateAndInsert(item, into: self.items, config: currentConfig)
                        self.saveToDisk()
                    }
                }
                return
            }
        }

        if captured == nil, let rtf = pb.data(forType: .rtf), let text = plainText, !text.isEmpty {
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
        items = ClipboardLogic.deduplicateAndInsert(item, into: items, config: config)
        saveToDisk()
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

    // MARK: - Local JSON Persistence

    private static func defaultStorageURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base
            .appendingPathComponent("ORBIT", isDirectory: true)
            .appendingPathComponent("clipboard-history.json", isDirectory: false)
    }

    private func loadFromDisk() {
        guard let data = try? Data(contentsOf: storageURL),
              let decoded = try? JSONDecoder().decode([ClipboardItem].self, from: data) else {
            items = []
            return
        }
        items = ClipboardLogic.applyRetentionAndCap(decoded, config: config)
    }

    private func saveToDisk() {
        saveTask?.cancel()
        let snapshot = items
        let url = storageURL
        saveTask = Task.detached(priority: .utility) {
            // Coalesce rapid pin/favorite/delete edits so writes stay ordered and lightweight.
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            do {
                let parent = url.deletingLastPathComponent()
                try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
                let data = try JSONEncoder().encode(snapshot)
                try data.write(to: url, options: [.atomic])
            } catch {
                OrbitLogger.app.error("Failed to save clipboard history: \(error.localizedDescription, privacy: .public)")
            }
        }
    }
}
