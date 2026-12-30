import Foundation
import AppKit
import OrbitCore

/// Local-first, provider-neutral update manager.
/// - Shows real "ORBIT Updated to vX.Y.Z" notices whenever the installed app version increases.
/// - Supports an optional HTTPS JSON `OrbitUpdateManifest` feed URL (empty by default: zero hidden network calls).
@MainActor
final class OrbitUpdateService: ObservableObject {
    @Published private(set) var checkState: UpdateCheckState = .idle
    @Published var feedURLString: String
    @Published var autoCheckEnabled: Bool

    let currentVersion: String
    private let preferences: any OrbitPreferencesStore
    var onPresentNotice: ((OrbitUpdateNotice) -> Void)?

    init(
        currentVersion: String,
        preferences: any OrbitPreferencesStore = UserDefaultsPreferencesStore(),
        bundle: Bundle = .main
    ) {
        self.currentVersion = currentVersion
        self.preferences = preferences
        let plistFeed = bundle.object(forInfoDictionaryKey: "ORBITUpdateFeedURL") as? String
        let savedFeed = preferences.string(forKey: OrbitPreferenceKey.updateFeedURL)?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.feedURLString = (savedFeed?.isEmpty == false ? savedFeed : nil) ?? plistFeed ?? ""
        self.autoCheckEnabled = preferences.bool(forKey: OrbitPreferenceKey.autoCheckUpdates) ?? true
    }

    func handleAppLaunch() {
        let lastVersion = preferences.string(forKey: OrbitPreferenceKey.lastLaunchedAppVersion)
        if let lastVersion, OrbitVersionComparator.isNewer(currentVersion, than: lastVersion) {
            let notes = OrbitReleaseHistory.current(version: currentVersion)
            let notice = OrbitUpdateNotice(
                version: currentVersion,
                headline: "Exciting new updates are here!",
                highlights: notes.highlights,
                dateLabel: notes.dateLabel,
                kind: .postUpdate
            )
            onPresentNotice?(notice)
        }
        preferences.set(currentVersion, forKey: OrbitPreferenceKey.lastLaunchedAppVersion)

        if autoCheckEnabled && !feedURLString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            Task { await checkForUpdates(userInitiated: false) }
        }
    }

    func updateFeedURL(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        feedURLString = trimmed
        preferences.set(trimmed, forKey: OrbitPreferenceKey.updateFeedURL)
    }

    func setAutoCheck(_ enabled: Bool) {
        autoCheckEnabled = enabled
        preferences.set(enabled, forKey: OrbitPreferenceKey.autoCheckUpdates)
    }

    /// Preview helper so the user can inspect the exact native post-update floating toast on demand.
    func previewPostUpdateNotice() {
        let notes = OrbitReleaseHistory.current(version: currentVersion)
        let notice = OrbitUpdateNotice(
            version: currentVersion,
            headline: "Exciting new updates are here!",
            highlights: notes.highlights,
            dateLabel: notes.dateLabel,
            kind: .postUpdate
        )
        onPresentNotice?(notice)
    }

    func checkForUpdates(userInitiated: Bool) async {
        let trimmed = feedURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            checkState = .feedNotConfigured
            return
        }
        guard let url = URL(string: trimmed), url.scheme?.lowercased() == "https" else {
            checkState = .failed("Update feed URL must use HTTPS.")
            return
        }

        checkState = .checking
        do {
            var request = URLRequest(url: url, timeoutInterval: 12)
            request.cachePolicy = .reloadIgnoringLocalCacheData
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                checkState = .failed("Update server returned an unexpected response.")
                return
            }
            let manifest = try JSONDecoder().decode(OrbitUpdateManifest.self, from: data)
            if OrbitVersionComparator.isNewer(manifest.version, than: currentVersion) {
                let safeDownloadURL = manifest.downloadURL.flatMap {
                    OrbitUpdateValidator.isTrustedDownloadURL($0) ? $0 : nil
                }
                let safeSHA256 = OrbitUpdateValidator.normalizedSHA256(manifest.sha256)
                let notice = OrbitUpdateNotice(
                    version: manifest.version,
                    headline: manifest.headline,
                    highlights: manifest.releaseNotes,
                    dateLabel: manifest.publishedAt ?? "",
                    kind: .updateAvailable(downloadURL: safeDownloadURL, sha256: safeSHA256)
                )
                checkState = .updateAvailable(notice)
                onPresentNotice?(notice)
            } else {
                checkState = .upToDate(currentVersion: currentVersion)
            }
        } catch {
            OrbitLogger.app.warning("Update check failed: \(error.localizedDescription, privacy: .public)")
            if userInitiated {
                checkState = .failed("Could not reach the update feed. Check your connection or feed URL.")
            } else {
                checkState = .idle
            }
        }
    }
}
