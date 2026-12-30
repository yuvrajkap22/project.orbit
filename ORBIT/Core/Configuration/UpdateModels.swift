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
    public let sha256: String?
    public let publishedAt: String?

    public init(
        version: String,
        build: String? = nil,
        headline: String,
        releaseNotes: [String],
        downloadURL: URL? = nil,
        sha256: String? = nil,
        publishedAt: String? = nil
    ) {
        self.version = version
        self.build = build
        self.headline = headline
        self.releaseNotes = releaseNotes
        self.downloadURL = downloadURL
        self.sha256 = sha256
        self.publishedAt = publishedAt
    }
}

public enum OrbitUpdateValidator {
    /// Allows HTTPS downloads only from the public Orbit GitHub Releases path.
    public static func isTrustedDownloadURL(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https",
              url.host?.lowercased() == "github.com" else {
            return false
        }
        return url.path.hasPrefix("/yuvrajkap22/project.orbit/releases/")
    }

    /// Returns a normalized lowercase 64-character SHA-256 hex digest, or `nil` if malformed.
    public static func normalizedSHA256(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard trimmed.count == 64 else { return nil }
        let isHex = trimmed.utf8.allSatisfy { byte in
            (byte >= 48 && byte <= 57) || (byte >= 97 && byte <= 102)
        }
        return isHex ? trimmed : nil
    }
}

public struct OrbitUpdateNotice: Equatable, Identifiable, Sendable {
    public enum Kind: Equatable, Sendable {
        case postUpdate
        case updateAvailable(downloadURL: URL?, sha256: String? = nil)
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
            dateLabel: "30 December 2026",
            headline: "Orbit v1.2.0 — free release with polished switching, cache cleanup, and release hardening.",
            highlights: [
                "Unified ⌥ Tab switcher now shows Orbit when open, supports mouse hover-to-select, and adds ⌥ Q to quit or close windows.",
                "Developer Cache cleanup (Xcode DerivedData, npm Cache, Homebrew Cache) with KERN_PROCARGS2 process checks, collapsed Homebrew shortcuts, and read-only Docker usage.",
                "Quick-Paste Clipboard (⌃ ⌥ V) with AES-256-GCM Keychain encryption and Accessibility-aware auto-paste fallback.",
                "Fixed menu bar click routing, equal ink-aligned spacing with fixed-width digits, Hide battery percentage option, fullscreen popover, and Esc/outside-click dismissal.",
                "Switches out of Dock and ⌘ Tab when the last window closes; removed duplicate Settings window; solo first-launch Onboarding; Grant Access buttons in Settings → Privacy.",
                "Self-signed release builds with SHA-256 checksum verification in Release Notes (1-hr idle soak: 0.87% avg CPU, 107.55 MB max RSS)."
            ]
        )
    }
}
