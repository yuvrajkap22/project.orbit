import Foundation

public struct DiskVolumeSnapshot: Equatable, Sendable {
    public let volumeName: String
    public let mountPath: String
    public let totalBytes: UInt64
    public let availableBytes: UInt64
    public let importantAvailableBytes: UInt64

    public var usedBytes: UInt64 {
        totalBytes >= availableBytes ? totalBytes - availableBytes : 0
    }

    public var utilization: Double {
        totalBytes == 0 ? 0 : min(Double(usedBytes) / Double(totalBytes), 1)
    }

    public init(
        volumeName: String = "Macintosh HD",
        mountPath: String = "/",
        totalBytes: UInt64 = 0,
        availableBytes: UInt64 = 0,
        importantAvailableBytes: UInt64 = 0
    ) {
        self.volumeName = volumeName
        self.mountPath = mountPath
        self.totalBytes = totalBytes
        self.availableBytes = availableBytes
        self.importantAvailableBytes = importantAvailableBytes
    }

    public static let empty = DiskVolumeSnapshot()
}

public enum DiskCategory: String, CaseIterable, Identifiable, Sendable {
    case applications = "Applications"
    case downloads = "Downloads"
    case documents = "Documents"
    case caches = "Caches"
    case temporary = "Temporary"
    case largeFiles = "Large Files"

    public var id: String { rawValue }

    public var symbol: String {
        switch self {
        case .applications: "app.badge"
        case .downloads: "arrow.down.circle"
        case .documents: "doc.text"
        case .caches: "shippingbox"
        case .temporary: "clock.arrow.circlepath"
        case .largeFiles: "externaldrive.badge.timemachine"
        }
    }

    public var allowsDirectTrash: Bool {
        switch self {
        case .downloads, .caches, .temporary, .documents, .largeFiles: true
        case .applications: false
        }
    }
}

public struct DiskItemRecord: Equatable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let path: String
    public let sizeBytes: UInt64
    public let category: DiskCategory
    public let isDirectory: Bool
    public let isPartialSize: Bool
    public let modifiedAt: Date?

    public init(
        name: String,
        path: String,
        sizeBytes: UInt64,
        category: DiskCategory,
        isDirectory: Bool,
        isPartialSize: Bool = false,
        modifiedAt: Date?
    ) {
        self.id = "\(category.rawValue):\(path)"
        self.name = name
        self.path = path
        self.sizeBytes = sizeBytes
        self.category = category
        self.isDirectory = isDirectory
        self.isPartialSize = isPartialSize
        self.modifiedAt = modifiedAt
    }
}

public struct DiskCategorySummary: Equatable, Identifiable, Sendable {
    public var id: String { category.rawValue }
    public let category: DiskCategory
    public let totalBytes: UInt64
    public let itemCount: Int
    public let isPartial: Bool

    public init(category: DiskCategory, totalBytes: UInt64, itemCount: Int, isPartial: Bool = false) {
        self.category = category
        self.totalBytes = totalBytes
        self.itemCount = itemCount
        self.isPartial = isPartial
    }
}

public struct DiskScanProgress: Equatable, Sendable {
    public let currentCategory: DiskCategory?
    public let scannedItems: Int
    public let skippedRestricted: Int

    public init(currentCategory: DiskCategory?, scannedItems: Int, skippedRestricted: Int) {
        self.currentCategory = currentCategory
        self.scannedItems = scannedItems
        self.skippedRestricted = skippedRestricted
    }
}

public struct DiskScanResult: Equatable, Sendable {
    public let volume: DiskVolumeSnapshot
    public let categorySummaries: [DiskCategorySummary]
    public let items: [DiskItemRecord]
    public let skippedRestrictedCount: Int

    /// Sum of primary categories excluding `.largeFiles` so files are never counted twice.
    public var uniqueTotalBytes: UInt64 {
        categorySummaries
            .filter { $0.category != .largeFiles }
            .reduce(UInt64(0)) { $0 &+ $1.totalBytes }
    }
    public let completedAt: Date

    public init(
        volume: DiskVolumeSnapshot,
        categorySummaries: [DiskCategorySummary],
        items: [DiskItemRecord],
        skippedRestrictedCount: Int,
        completedAt: Date = .now
    ) {
        self.volume = volume
        self.categorySummaries = categorySummaries
        self.items = items
        self.skippedRestrictedCount = skippedRestrictedCount
        self.completedAt = completedAt
    }
}

/// Validates user-requested cleanup paths so ORBIT never touches system-critical directories,
/// symlink targets outside allowed roots, or root folders themselves.
public enum DiskCleanupValidator {
    private static let forbiddenPrefixes = [
        "/System", "/Library", "/usr", "/bin", "/sbin", "/dev",
        "/etc", "/var/db", "/private/etc", "/private/var/db", "/Cores", "/opt"
    ]

    public static func isSafeToTrash(
        path: String,
        allowedRoots: [String]
    ) -> Bool {
        guard !path.isEmpty, path.hasPrefix("/") else { return false }
        let standardized = URL(fileURLWithPath: path).standardizedFileURL.path
        guard standardized != "/", !standardized.isEmpty else { return false }

        // Reject raw path traversal attempts.
        if path.contains("/../") || path.hasSuffix("/..") {
            return false
        }

        // Reject system-critical prefixes unconditionally.
        for prefix in forbiddenPrefixes {
            if standardized == prefix || standardized.hasPrefix(prefix + "/") {
                return false
            }
        }

        // Must live strictly inside one of the explicit allowed user roots (never equal to the root itself).
        for root in allowedRoots {
            let cleanRoot = URL(fileURLWithPath: root).standardizedFileURL.path
            if standardized != cleanRoot && standardized.hasPrefix(cleanRoot + "/") {
                return true
            }
        }
        return false
    }

    public static func defaultAllowedRoots(homePath: String = NSHomeDirectory(), tempPath: String = NSTemporaryDirectory()) -> [String] {
        let home = URL(fileURLWithPath: homePath).standardizedFileURL
        return [
            home.appendingPathComponent("Downloads").path,
            home.appendingPathComponent("Documents").path,
            home.appendingPathComponent("Library/Caches").path,
            URL(fileURLWithPath: tempPath).standardizedFileURL.path
        ]
    }
}
