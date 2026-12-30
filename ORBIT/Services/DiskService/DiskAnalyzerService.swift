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
        shouldContinue: @escaping @Sendable () -> Bool = { true },
        onProgress: @escaping @MainActor (DiskScanProgress) -> Void
    ) async -> DiskScanResult? {
        let task = Task.detached(priority: .utility) { () -> DiskScanResult? in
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
            var largeFilesByPath: [String: DiskItemRecord] = [:]
            var summaries: [DiskCategorySummary] = []
            var totalScanned = 0
            var totalSkipped = 0
            var lastProgressEmit = Date.distantPast

            for (category, urls) in roots {
                if Task.isCancelled || !shouldContinue() { return nil }
                var categoryBytes: UInt64 = 0
                var categoryCount = 0
                var categoryPartial = false

                for rootURL in urls {
                    if Task.isCancelled || !shouldContinue() { return nil }
                    guard fm.fileExists(atPath: rootURL.path) else { continue }
                    let resourceKeys: [URLResourceKey] = [
                        .isDirectoryKey,
                        .isPackageKey,
                        .isSymbolicLinkKey,
                        .fileSizeKey,
                        .totalFileAllocatedSizeKey,
                        .contentModificationDateKey
                    ]
                    // Empty options: include hidden files/folders at top level too.
                    guard let children = try? fm.contentsOfDirectory(
                        at: rootURL,
                        includingPropertiesForKeys: resourceKeys,
                        options: []
                    ) else {
                        totalSkipped += 1
                        categoryPartial = true
                        continue
                    }

                    for child in children {
                        if Task.isCancelled || !shouldContinue() { return nil }
                        guard let values = try? child.resourceValues(forKeys: Set(resourceKeys)) else {
                            totalSkipped += 1
                            categoryPartial = true
                            continue
                        }
                        if values.isSymbolicLink == true {
                            continue
                        }

                        let isDir = values.isDirectory == true
                        let isPackage = values.isPackage == true
                        let size: UInt64
                        var itemPartial = false

                        if isDir {
                            let measure = DiskScannerCore.measureDirectory(
                                at: child,
                                category: category,
                                largeFileThresholdBytes: largeFileThresholdBytes,
                                collectLargeFiles: category != .applications && !isPackage,
                                isCancelled: { Task.isCancelled || !shouldContinue() }
                            )
                            if Task.isCancelled || !shouldContinue() { return nil }
                            size = measure.bytes
                            totalSkipped += measure.skipped
                            itemPartial = measure.isPartial
                            if measure.isPartial { categoryPartial = true }
                            for lf in measure.largeFiles {
                                largeFilesByPath[lf.path] = lf
                            }
                        } else {
                            size = UInt64(max(0, values.totalFileAllocatedSize ?? values.fileSize ?? 0))
                            if size >= largeFileThresholdBytes && category != .applications && !isPackage {
                                let lf = DiskItemRecord(
                                    name: child.lastPathComponent,
                                    path: child.path,
                                    sizeBytes: size,
                                    category: .largeFiles,
                                    isDirectory: false,
                                    modifiedAt: values.contentModificationDate
                                )
                                largeFilesByPath[lf.path] = lf
                            }
                        }

                        let record = DiskItemRecord(
                            name: child.lastPathComponent,
                            path: child.path,
                            sizeBytes: size,
                            category: category,
                            isDirectory: isDir,
                            isPartialSize: itemPartial,
                            modifiedAt: values.contentModificationDate
                        )
                        allItems.append(record)
                        categoryBytes &+= size
                        categoryCount += 1
                        totalScanned += 1

                        let now = Date()
                        if now.timeIntervalSince(lastProgressEmit) >= 0.12 {
                            lastProgressEmit = now
                            let progress = DiskScanProgress(
                                currentCategory: category,
                                scannedItems: totalScanned,
                                skippedRestricted: totalSkipped
                            )
                            if !Task.isCancelled && shouldContinue() {
                                await onProgress(progress)
                            }
                        }
                    }
                }

                summaries.append(DiskCategorySummary(category: category, totalBytes: categoryBytes, itemCount: categoryCount, isPartial: categoryPartial))
            }

            if Task.isCancelled || !shouldContinue() { return nil }

            let largeFiles = Array(largeFilesByPath.values)
            let largeTotal = largeFiles.reduce(UInt64(0)) { $0 &+ $1.sizeBytes }
            summaries.append(DiskCategorySummary(category: .largeFiles, totalBytes: largeTotal, itemCount: largeFiles.count, isPartial: false))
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
        return await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
    }

    /// Safely moves a validated user item to the macOS Trash (recoverable). Never performs irreversible `removeItem`.
    static func moveToTrash(item: DiskItemRecord) throws {
        let allowedRoots = DiskCleanupValidator.defaultAllowedRoots()
        guard item.category.allowsDirectTrash,
              DiskCleanupValidator.isSafeToTrash(path: item.path, allowedRoots: allowedRoots) else {
            throw NSError(
                domain: "com.orbit.disk",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Orbit blocked removal of “\(item.name)” because it is outside user-safe cleanup folders."]
            )
        }
        let url = URL(fileURLWithPath: item.path)
        let values = try? url.resourceValues(forKeys: [.isSymbolicLinkKey])
        guard values?.isSymbolicLink != true else {
            throw NSError(
                domain: "com.orbit.disk",
                code: 2,
                userInfo: [NSLocalizedDescriptionKey: "Orbit does not delete symbolic links automatically."]
            )
        }
        var resultingURL: NSURL?
        try FileManager.default.trashItem(at: url, resultingItemURL: &resultingURL)
        OrbitLogger.monitoring.info("Moved user-approved item to Trash: \(item.name, privacy: .public)")
    }
}
