import Foundation

public enum ClipboardContentKind: String, CaseIterable, Codable, Identifiable, Sendable {
    case text = "Text"
    case richText = "Rich Text"
    case url = "URL"
    case image = "Image"

    public var id: String { rawValue }

    public var symbol: String {
        switch self {
        case .text: "text.alignleft"
        case .richText: "doc.richtext"
        case .url: "link"
        case .image: "photo"
        }
    }
}

public enum ClipboardRetentionPolicy: String, CaseIterable, Codable, Identifiable, Sendable {
    case oneHour = "1 hour"
    case oneDay = "24 hours"
    case sevenDays = "7 days"
    case thirtyDays = "30 days"
    case forever = "Keep pinned/cap"

    public var id: String { rawValue }

    public var durationSeconds: TimeInterval? {
        switch self {
        case .oneHour: 3_600
        case .oneDay: 86_400
        case .sevenDays: 7 * 86_400
        case .thirtyDays: 30 * 86_400
        case .forever: nil
        }
    }
}

public struct ClipboardConfiguration: Equatable, Codable, Sendable {
    public var isPaused: Bool
    public var maxItems: Int
    public var retention: ClipboardRetentionPolicy
    public var ignoreConcealedTypes: Bool
    public var storeImages: Bool
    public var excludedBundleIdentifiers: [String]

    public static let defaultExcludedPasswordManagers: [String] = [
        "com.1password.1password",
        "com.agilebits.onepassword7",
        "com.apple.keychainaccess",
        "com.bitwarden.desktop",
        "com.dashlane.dashlanephonefinal",
        "com.enpass.Enpass",
        "com.lastpass.LastPass",
        "org.keepassxc.keepassxc"
    ]

    public static let `default` = ClipboardConfiguration(
        isPaused: false,
        maxItems: 100,
        retention: .sevenDays,
        ignoreConcealedTypes: true,
        storeImages: true,
        excludedBundleIdentifiers: defaultExcludedPasswordManagers
    )

    public init(
        isPaused: Bool = false,
        maxItems: Int = 100,
        retention: ClipboardRetentionPolicy = .sevenDays,
        ignoreConcealedTypes: Bool = true,
        storeImages: Bool = true,
        excludedBundleIdentifiers: [String] = defaultExcludedPasswordManagers
    ) {
        self.isPaused = isPaused
        self.maxItems = min(max(maxItems, 10), 500)
        self.retention = retention
        self.ignoreConcealedTypes = ignoreConcealedTypes
        self.storeImages = storeImages
        self.excludedBundleIdentifiers = excludedBundleIdentifiers
    }

    public mutating func toggleExclusion(bundleIdentifier: String) {
        if let idx = excludedBundleIdentifiers.firstIndex(of: bundleIdentifier) {
            excludedBundleIdentifiers.remove(at: idx)
        } else {
            excludedBundleIdentifiers.append(bundleIdentifier)
            excludedBundleIdentifiers.sort()
        }
    }

    public func encodedString() -> String? {
        guard let data = try? JSONEncoder().encode(self) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func decoded(from string: String?) -> ClipboardConfiguration {
        guard let string,
              let data = string.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(ClipboardConfiguration.self, from: data) else {
            return .default
        }
        return decoded
    }
}

public struct ClipboardItem: Identifiable, Equatable, Codable, Sendable {
    public let id: UUID
    public let kind: ClipboardContentKind
    public let textContent: String?
    public let rtfData: Data?
    public let imageData: Data?
    public let sourceAppName: String?
    public let sourceBundleID: String?
    public let createdAt: Date
    public var isPinned: Bool
    public var isFavorite: Bool
    public let contentHash: String

    public init(
        id: UUID = UUID(),
        kind: ClipboardContentKind,
        textContent: String? = nil,
        rtfData: Data? = nil,
        imageData: Data? = nil,
        sourceAppName: String? = nil,
        sourceBundleID: String? = nil,
        createdAt: Date = .now,
        isPinned: Bool = false,
        isFavorite: Bool = false,
        contentHash: String
    ) {
        self.id = id
        self.kind = kind
        self.textContent = textContent
        self.rtfData = rtfData
        self.imageData = imageData
        self.sourceAppName = sourceAppName
        self.sourceBundleID = sourceBundleID
        self.createdAt = createdAt
        self.isPinned = isPinned
        self.isFavorite = isFavorite
        self.contentHash = contentHash
    }

    public var previewText: String {
        switch kind {
        case .image:
            let kb = max(1, (imageData?.count ?? 0) / 1024)
            return "Image (\(kb) KB)"
        case .url, .text, .richText:
            let trimmed = (textContent ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? kind.rawValue : trimmed
        }
    }

    public var sizeBytes: Int {
        (textContent?.utf8.count ?? 0) + (rtfData?.count ?? 0) + (imageData?.count ?? 0)
    }
}

public enum ClipboardLogic {
    /// Standard NSPasteboard conventions used by password managers & transient clipboard tools.
    public static let concealedTypeIdentifiers: Set<String> = [
        "org.nspasteboard.ConcealedType",
        "org.nspasteboard.AutoGeneratedType",
        "org.nspasteboard.TransientType",
        "com.agilebits.onepassword",
        "de.petermaurer.TransientPasteboardType"
    ]

    public static func containsConcealedType(_ typeIdentifiers: [String]) -> Bool {
        typeIdentifiers.contains { concealedTypeIdentifiers.contains($0) }
    }

    public static func isExcludedApp(bundleID: String?, excluded: [String]) -> Bool {
        guard let bundleID, !bundleID.isEmpty else { return false }
        return excluded.contains { $0.caseInsensitiveCompare(bundleID) == .orderedSame }
    }

    public static func stableHash(for text: String) -> String {
        // Lightweight deterministic FNV-1a 64-bit hash (zero extra dependencies, cross-launch stable).
        var hash: UInt64 = 14695981039346656037
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 1099511628211
        }
        return String(format: "%016llx", hash)
    }

    public static func stableHash(for data: Data) -> String {
        var hash: UInt64 = 14695981039346656037
        for byte in data {
            hash ^= UInt64(byte)
            hash = hash &* 1099511628211
        }
        return String(format: "%016llx", hash)
    }

    public static func deduplicateAndInsert(
        _ newItem: ClipboardItem,
        into items: [ClipboardItem],
        config: ClipboardConfiguration,
        now: Date = .now
    ) -> [ClipboardItem] {
        var updated = items
        // Move duplicate to top while preserving pin/favorite state.
        if let existingIdx = updated.firstIndex(where: { $0.contentHash == newItem.contentHash && $0.kind == newItem.kind }) {
            let existing = updated.remove(at: existingIdx)
            let refreshed = ClipboardItem(
                id: existing.id,
                kind: newItem.kind,
                textContent: newItem.textContent,
                rtfData: newItem.rtfData,
                imageData: newItem.imageData,
                sourceAppName: newItem.sourceAppName ?? existing.sourceAppName,
                sourceBundleID: newItem.sourceBundleID ?? existing.sourceBundleID,
                createdAt: now,
                isPinned: existing.isPinned,
                isFavorite: existing.isFavorite,
                contentHash: newItem.contentHash
            )
            updated.insert(refreshed, at: 0)
        } else {
            updated.insert(newItem, at: 0)
        }
        return applyRetentionAndCap(updated, config: config, now: now)
    }

    public static func applyRetentionAndCap(
        _ items: [ClipboardItem],
        config: ClipboardConfiguration,
        now: Date = .now
    ) -> [ClipboardItem] {
        let filtered: [ClipboardItem]
        if let maxAge = config.retention.durationSeconds {
            let cutoff = now.addingTimeInterval(-maxAge)
            filtered = items.filter { $0.isPinned || $0.createdAt >= cutoff }
        } else {
            filtered = items
        }

        let pinned = filtered.filter(\.isPinned).sorted { $0.createdAt > $1.createdAt }
        let unpinned = filtered.filter { !$0.isPinned }.sorted { $0.createdAt > $1.createdAt }
        let allowedUnpinned = max(0, config.maxItems - pinned.count)
        return pinned + Array(unpinned.prefix(allowedUnpinned))
    }

    public static func filterAndSort(
        _ items: [ClipboardItem],
        query: String,
        kind: ClipboardContentKind?,
        favoritesOnly: Bool
    ) -> [ClipboardItem] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return items.filter { item in
            if favoritesOnly && !item.isFavorite { return false }
            if let kind, item.kind != kind { return false }
            if !trimmed.isEmpty {
                let inText = item.previewText.localizedCaseInsensitiveContains(trimmed)
                let inApp = item.sourceAppName?.localizedCaseInsensitiveContains(trimmed) ?? false
                return inText || inApp
            }
            return true
        }
        .sorted { lhs, rhs in
            if lhs.isPinned != rhs.isPinned { return lhs.isPinned }
            return lhs.createdAt > rhs.createdAt
        }
    }
}
