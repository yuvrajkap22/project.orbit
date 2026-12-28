import Foundation
import OrbitCore

/// Cancellable, symlink-safe disk analyzer using public Foundation APIs.
/// Never follows symlinks, never requires Full Disk Access unless a folder denies access,
/// and validates every removal path through `DiskCleanupValidator` before calling `trashItem`.
enum DiskAnalyzerService {
    static func volumeSnapshot(at path: String = "/") -> DiskVolumeSnapshot {
        let url = URL(fileURLWithPath: path)
        let keys: Set<URLResourceKey> = [
            .volumeNameKey,
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey
        ]
        guard let values = try? url.resourceValues(forKeys: keys) else {
            return .empty
        }
        let total = UInt64(max(0, values.volumeTotalCapacity ?? 0))
        let available = UInt64(max(0, values.volumeAvailableCapacity ?? 0))
        let important = UInt64(max(0, values.volumeAvailableCapacityForImportantUsage ?? Int64(available)))
        return DiskVolumeSnapshot(
            volumeName: values.volumeName ?? "Macintosh HD",
            mountPath: path,
            totalBytes: total,
            availableBytes: available,
            importantAvailableBytes: important
        )
    }

    static func scan(
        largeFileThresholdBytes: UInt64 = 100 * 1_000_000,
        onProgress: @MainActor (DiskScanProgress) -> Void
    ) async -> DiskScanResult {
        let volume = volumeSnapshot()
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser

        let roots: [(DiskCategory, [URL])] = [
            (.applications, [URL(fileURLWithPath: "/Applications"), home.appendingPathComponent("Applications")]),
            (.downloads, [home.appendingPathComponent("Downloads")]),
            (.documents, [home.appendingPathComponent("Documents")]),
            (.caches, [home.appendingPathComponent("Library/Caches")]),
            (.temporary, [URL(fileURLWithPath: NSTemporaryDirectory())])
        ]

        var allItems: [DiskItemRecord] = []
        var largeFiles: [DiskItemRecord] = []
        var summaries: [DiskCategorySummary] = []
        var totalScanned = 0
        var totalSkipped = 0

        for (category, urls) in roots {
            if Task.isCancelled { break }
            var categoryBytes: UInt64 = 0
            var categoryCount = 0

            for rootURL in urls {
                if Task.isCancelled { break }
                guard fm.fileExists(atPath: rootURL.path) else { continue }
                let resourceKeys: [URLResourceKey] = [
                    .isDirectoryKey,
                    .isSymbolicLinkKey,
                    .fileSizeKey,
                    .totalFileAllocatedSizeKey,
                    .contentModificationDateKey
                ]
                guard let children = try? fm.contentsOfDirectory(
                    at: rootURL,
                    includingPropertiesForKeys: resourceKeys,
                    options: [.skipsPackageDescendants]
                ) else {
                    totalSkipped += 1
                    continue
                }

                for child in children {
                    if Task.isCancelled { break }
                    guard let values = try? child.resourceValues(forKeys: Set(resourceKeys)) else {
                        totalSkipped += 1
                        continue
                    }
                    // Strict symlink safety: never follow symlinks during disk measurement.
                    if values.isSymbolicLink == true {
                        continue
                    }

                    let isDir = values.isDirectory ?? false
                    let size: UInt64
                    if isDir {
                        let result = directorySize(of: child, maxDepth: 5)
                        size = result.bytes
                        totalSkipped += result.skipped
                    } else {
                        size = UInt64(max(0, values.totalFileAllocatedSize ?? values.fileSize ?? 0))
                    }

                    let record = DiskItemRecord(
                        name: child.lastPathComponent,
                        path: child.path,
                        sizeBytes: size,
                        category: category,
                        isDirectory: isDir,
                        modifiedAt: values.contentModificationDate
                    )
                    allItems.append(record)
                    categoryBytes &+= size
                    categoryCount += 1
                    totalScanned += 1

                    if !isDir && size >= largeFileThresholdBytes && category != .applications {
                        largeFiles.append(
                            DiskItemRecord(
                                name: child.lastPathComponent,
                                path: child.path,
                                sizeBytes: size,
                                category: .largeFiles,
                                isDirectory: false,
                                modifiedAt: values.contentModificationDate
                            )
                        )
                    }

                    if totalScanned % 25 == 0 {
                        await onProgress(DiskScanProgress(currentCategory: category, scannedItems: totalScanned, skippedRestricted: totalSkipped))
                    }
                }
            }

            summaries.append(DiskCategorySummary(category: category, totalBytes: categoryBytes, itemCount: categoryCount))
        }

        let largeTotal = largeFiles.reduce(UInt64(0)) { $0 &+ $1.sizeBytes }
        summaries.append(DiskCategorySummary(category: .largeFiles, totalBytes: largeTotal, itemCount: largeFiles.count))
        allItems.append(contentsOf: largeFiles)
        allItems.sort { $0.sizeBytes > $1.sizeBytes }

        await onProgress(DiskScanProgress(currentCategory: nil, scannedItems: totalScanned, skippedRestricted: totalSkipped))

        return DiskScanResult(
            volume: volume,
            categorySummaries: summaries,
            items: allItems,
            skippedRestrictedCount: totalSkipped
        )
    }

    /// Safely moves a validated user item to the macOS Trash (recoverable). Never performs irreversible `removeItem`.
    static func moveToTrash(item: DiskItemRecord) throws {
        let allowedRoots = DiskCleanupValidator.defaultAllowedRoots()
        guard item.category.allowsDirectTrash,
              DiskCleanupValidator.isSafeToTrash(path: item.path, allowedRoots: allowedRoots) else {
            throw NSError(
                domain: "com.orbit.disk",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "ORBIT blocked removal of “\(item.name)” because it is outside user-safe cleanup folders."]
            )
        }
        let url = URL(fileURLWithPath: item.path)
        let values = try? url.resourceValues(forKeys: [.isSymbolicLinkKey])
        guard values?.isSymbolicLink != true else {
            throw NSError(
                domain: "com.orbit.disk",
                code: 2,
                userInfo: [NSLocalizedDescriptionKey: "ORBIT does not delete symbolic links automatically."]
            )
        }
        var resultingURL: NSURL?
        try FileManager.default.trashItem(at: url, resultingItemURL: &resultingURL)
        OrbitLogger.monitoring.info("Moved user-approved item to Trash: \(item.name, privacy: .public)")
    }

    private static func directorySize(of url: URL, maxDepth: Int) -> (bytes: UInt64, skipped: Int) {
        guard maxDepth >= 0 else { return (0, 0) }
        let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey, .totalFileAllocatedSizeKey, .fileSizeKey]
        guard let enumerator = FileManager.default.enumerator(
            at: url,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles],
            errorHandler: { _, _ in true }
        ) else {
            return (0, 1)
        }

        var bytes: UInt64 = 0
        var skipped = 0
        var visited = 0
        let visitCap = 25_000

        for case let fileURL as URL in enumerator {
            if Task.isCancelled || visited >= visitCap { break }
            visited += 1
            guard let values = try? fileURL.resourceValues(forKeys: Set(keys)) else {
                skipped += 1
                continue
            }
            if values.isSymbolicLink == true {
                enumerator.skipDescendants()
                continue
            }
            if values.isDirectory == true {
                continue
            }
            bytes &+= UInt64(max(0, values.totalFileAllocatedSize ?? values.fileSize ?? 0))
        }
        return (bytes, skipped)
    }
}
