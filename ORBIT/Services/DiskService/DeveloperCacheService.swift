import AppKit
import Darwin
import Foundation
import OrbitCore

/// Live service wrapping `DeveloperCacheScanner` and `DeveloperCacheValidator`.
/// - Queries running processes via `libproc` + `NSWorkspace` both at scan time AND immediately before Trash.
/// - Moves validated direct children via `FileManager.default.trashItem` — never calls `removeItem`, never empties Trash.
enum DeveloperCacheService {
    /// Collects current custom cache location overrides from user environment/preferences for the real user home.
    /// Unit tests bypass this by calling `DeveloperCacheScanner`/`DeveloperCacheValidator` directly with an injectable `homeURL`.
    static func currentCustomLocationOverrides() -> [DeveloperCacheKind: String] {
        var overrides: [DeveloperCacheKind: String] = [:]
        if let brewCache = ProcessInfo.processInfo.environment["HOMEBREW_CACHE"], !brewCache.isEmpty {
            overrides[.homebrewCache] = brewCache
        }
        if let npmCache = ProcessInfo.processInfo.environment["npm_config_cache"]
            ?? ProcessInfo.processInfo.environment["NPM_CONFIG_CACHE"],
           !npmCache.isEmpty {
            let clean = npmCache.hasSuffix("/_cacache") ? npmCache : npmCache + "/_cacache"
            overrides[.npmCache] = clean
        }
        if let xcodeDefaults = UserDefaults(suiteName: "com.apple.dt.Xcode"),
           let customDerived = xcodeDefaults.string(forKey: "IDECustomDerivedDataLocation"),
           !customDerived.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            overrides[.xcodeDerivedData] = customDerived
        }
        return overrides
    }

    static func scan(
        homeURL: URL = FileManager.default.homeDirectoryForCurrentUser,
        customLocationOverrides: [DeveloperCacheKind: String]? = nil,
        shouldContinue: @escaping @Sendable () -> Bool = { true }
    ) async -> DeveloperCacheScanResult? {
        let overrides = customLocationOverrides ?? currentCustomLocationOverrides()
        let appNames = await MainActor.run { activeWorkspaceToolNames() }

        let task = Task.detached(priority: .utility) { () -> DeveloperCacheScanResult? in
            if Task.isCancelled || !shouldContinue() { return nil }
            let processes = runningProcesses() + appNames.map { RunningProcessDescriptor(name: $0) }
            let result = DeveloperCacheScanner.scan(
                homeURL: homeURL,
                runningProcesses: processes,
                customLocationOverrides: overrides,
                isCancelled: { Task.isCancelled || !shouldContinue() }
            )
            if Task.isCancelled || !shouldContinue() { return nil }
            return result
        }
        return await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
    }

    @MainActor
    static func moveToTrash(
        items: [DeveloperCacheChild],
        kind: DeveloperCacheKind,
        homeURL: URL = FileManager.default.homeDirectoryForCurrentUser,
        customLocationOverrides: [DeveloperCacheKind: String]? = nil
    ) -> DeveloperCacheCleanupResult {
        let overrides = customLocationOverrides ?? currentCustomLocationOverrides()

        // Re-check running processes immediately before moving anything to Trash.
        let activeProcesses = runningProcesses() + activeWorkspaceToolNames().map { RunningProcessDescriptor(name: $0) }
        if let runningTool = DeveloperCacheValidator.matchingRunningTool(for: kind, inProcesses: activeProcesses) {
            return DeveloperCacheCleanupResult(
                kind: kind,
                blockedReason: "\(kind.toolDisplayName) appears to be running (\(runningTool)). Quit it before moving this cache to Trash."
            )
        }

        // Re-check root status (symlinks / custom locations) right before moving.
        let rootStatus = DeveloperCacheValidator.checkRootStatus(
            for: kind,
            homeURL: homeURL,
            customLocationOverrides: overrides
        )
        guard rootStatus == .ready else {
            let reason: String = switch rootStatus {
            case .unsupportedSymlink, .unsupportedCustomLocation:
                DeveloperCacheCopy.unsupportedSymlinkMessage
            case .missing:
                "\(kind.title) folder is no longer present."
            case let .unreadable(msg):
                msg
            case .ready:
                ""
            }
            return DeveloperCacheCleanupResult(kind: kind, blockedReason: reason)
        }

        var movedCount = 0
        var movedBytes: UInt64 = 0
        var movedNames: [String] = []
        var failed: [DeveloperCacheTrashFailure] = []

        for item in items {
            guard DeveloperCacheValidator.isSafeDirectChildToTrash(
                path: item.path,
                kind: kind,
                homeURL: homeURL,
                customLocationOverrides: overrides
            ) else {
                failed.append(
                    DeveloperCacheTrashFailure(
                        name: item.name,
                        path: item.path,
                        reason: "Blocked because this path is not a safe direct child of \(kind.title)."
                    )
                )
                continue
            }

            let url = URL(fileURLWithPath: item.path)
            var resultingURL: NSURL?
            do {
                try FileManager.default.trashItem(at: url, resultingItemURL: &resultingURL)
                movedCount += 1
                movedBytes &+= item.sizeBytes
                movedNames.append(item.name)
                OrbitLogger.monitoring.info("Moved developer cache child to Trash (\(kind.rawValue, privacy: .public)): \(item.name, privacy: .public)")
            } catch {
                failed.append(
                    DeveloperCacheTrashFailure(
                        name: item.name,
                        path: item.path,
                        reason: error.localizedDescription
                    )
                )
            }
        }

        return DeveloperCacheCleanupResult(
            kind: kind,
            movedCount: movedCount,
            movedBytes: movedBytes,
            movedNames: movedNames,
            failed: failed
        )
    }

    @MainActor
    private static func activeWorkspaceToolNames() -> [String] {
        var names: [String] = []
        for app in NSWorkspace.shared.runningApplications where !app.isTerminated {
            if app.bundleIdentifier == "com.apple.dt.Xcode" {
                names.append("Xcode")
            } else if let localized = app.localizedName {
                names.append(localized)
            }
        }
        return names
    }

    private static func runningProcesses() -> [RunningProcessDescriptor] {
        let estimatedBytes = proc_listpids(UInt32(PROC_ALL_PIDS), 0, nil, 0)
        guard estimatedBytes > 0 else { return [] }
        let capacity = Int(estimatedBytes) / MemoryLayout<pid_t>.size + 64
        var buffer = [pid_t](repeating: 0, count: capacity)
        let bytes = buffer.withUnsafeMutableBytes { ptr in
            proc_listpids(UInt32(PROC_ALL_PIDS), 0, ptr.baseAddress, Int32(ptr.count))
        }
        guard bytes > 0 else { return [] }
        let actualCount = Int(bytes) / MemoryLayout<pid_t>.size

        var descriptors: [RunningProcessDescriptor] = []
        descriptors.reserveCapacity(actualCount)

        for pid in buffer.prefix(actualCount) where pid > 0 {
            if let descriptor = RunningProcessDescriptor.inspect(pid: pid) {
                descriptors.append(descriptor)
            }
        }
        return descriptors
    }
}
