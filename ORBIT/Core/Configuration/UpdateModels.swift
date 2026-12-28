import Foundation

public struct OrbitReleaseNotes: Equatable, Codable, Identifiable, Sendable {
    public var id: String { version }
    public let version: String
    public let dateLabel: String
    public let headline: String
    public let highlights: [String]

    public init(version: String, dateLabel: String, headline: String, highlights: [String]) {
        self.version = version
        self.dateLabel = dateLabel
        self.headline = headline
        self.highlights = highlights
    }
}

public struct OrbitUpdateManifest: Equatable, Codable, Sendable {
    public let version: String
    public let build: String?
    public let headline: String
    public let releaseNotes: [String]
    public let downloadURL: URL?
    public let publishedAt: String?

    public init(
        version: String,
        build: String? = nil,
        headline: String,
        releaseNotes: [String],
        downloadURL: URL? = nil,
        publishedAt: String? = nil
    ) {
        self.version = version
        self.build = build
        self.headline = headline
        self.releaseNotes = releaseNotes
        self.downloadURL = downloadURL
        self.publishedAt = publishedAt
    }
}

public struct OrbitUpdateNotice: Equatable, Identifiable, Sendable {
    public enum Kind: Equatable, Sendable {
        case postUpdate
        case updateAvailable(downloadURL: URL?)
    }

    public let id = UUID()
    public let version: String
    public let headline: String
    public let highlights: [String]
    public let dateLabel: String
    public let kind: Kind

    public init(
        version: String,
        headline: String,
        highlights: [String],
        dateLabel: String = "",
        kind: Kind
    ) {
        self.version = version
        self.headline = headline
        self.highlights = highlights
        self.dateLabel = dateLabel
        self.kind = kind
    }

    public var titleText: String {
        switch kind {
        case .postUpdate: "Orbit Updated to v\(version)"
        case .updateAvailable: "Orbit v\(version) Available"
        }
    }
}

public enum UpdateCheckState: Equatable, Sendable {
    case idle
    case checking
    case upToDate(currentVersion: String)
    case updateAvailable(OrbitUpdateNotice)
    case feedNotConfigured
    case failed(String)
}

/// Safe semantic version comparator (handles `0.1.0`, `0.2`, `26.19.0`, optional leading `v`).
public enum OrbitVersionComparator {
    public static func components(of version: String) -> [Int] {
        let cleaned = version
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: #"^[vV]"#, with: "", options: .regularExpression)
        let core = cleaned.split(separator: "-", maxSplits: 1).first.map(String.init) ?? cleaned
        return core.split(separator: ".").compactMap { Int($0) }
    }

    /// Returns `true` when `lhs` represents a strictly newer version than `rhs`.
    public static func isNewer(_ lhs: String, than rhs: String) -> Bool {
        let a = components(of: lhs)
        let b = components(of: rhs)
        guard !a.isEmpty, !b.isEmpty else { return false }
        let count = max(a.count, b.count)
        for idx in 0..<count {
            let av = idx < a.count ? a[idx] : 0
            let bv = idx < b.count ? b[idx] : 0
            if av != bv { return av > bv }
        }
        return false
    }
}

public enum OrbitReleaseHistory {
    public static func current(version: String) -> OrbitReleaseNotes {
        OrbitReleaseNotes(
            version: version,
            dateLabel: "29 December 2026",
            headline: "Orbit Bento UI audit, zero-space clipboard drawer, and v1.1.5 polish.",
            highlights: [
                "Added dedicated ⌥ Tab sidebar section with animated Horizontal Strip, Compact Grid, and Vertical List layout previews.",
                "Added App icons vs. Live thumbnails toggle, hotkey picker, optional ⌘+Tab replacement, sorting, display placement, and excluded apps.",
                "Removed Switch windows button and ⌥ Tab HUD toggle from the main Overview dashboard to keep it focused on CPU & RAM.",
                "Added optional local battery alerts, flat Orbit Bento pill pickers, and bounded icon caching.",
                "Verified live Check for Updates against https://raw.githubusercontent.com/yuvrajkap22/project.orbit/main/updates.json."
            ]
        )
    }
}
