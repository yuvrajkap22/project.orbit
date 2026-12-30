import Foundation

/// Pure, testable recursive disk scanner used by `DiskAnalyzerService`.
/// - Includes hidden files (`options: []`) in directory/package sizes.
/// - Counts package contents (e.g. `.photoslibrary`) in folder sizes, but NEVER lists files inside a package as separate large files.
/// - Never follows symbolic links.
/// - Has no silent entry cap; marks `isPartialSize = true` only when an entry could not be read.
/// - Discovers large files recursively across subdirectories without double-counting them in `uniqueTotalBytes`.
public enum DiskScannerCore {
    public struct DirectoryMeasure: Equatable, Sendable {
        public let bytes: UInt64
        public let skipped: Int
        public let largeFiles: [DiskItemRecord]
        public let isPartial: Bool

        public init(bytes: UInt64, skipped: Int, largeFiles: [DiskItemRecord], isPartial: Bool) {
            self.bytes = bytes
            self.skipped = skipped
            self.largeFiles = largeFiles
            self.isPartial = isPartial
        }
    }

    public static func measureDirectory(
        at rootURL: URL,
        category: DiskCategory,
        largeFileThresholdBytes: UInt64,
        collectLargeFiles: Bool,
        isCancelled: () -> Bool = { Task.isCancelled }
    ) -> DirectoryMeasure {
        let keys: [URLResourceKey] = [
            .isDirectoryKey,
            .isPackageKey,
            .isSymbolicLinkKey,
            .totalFileAllocatedSizeKey,
            .fileSizeKey,
            .contentModificationDateKey
        ]
        let keySet = Set(keys)

        // Check if root itself is a package (e.g., Photos Library.photoslibrary or Foo.app).
        let rootValues = try? rootURL.resourceValues(forKeys: [.isPackageKey])
        let rootIsPackage = rootValues?.isPackage == true

        var bytes: UInt64 = 0
        var skipped = 0
        var largeFiles: [DiskItemRecord] = []

        func walk(_ dirURL: URL, insidePackage: Bool) {
            if isCancelled() { return }
            let children: [URL]
            do {
                // Empty options: includes hidden dotfiles AND descends into packages for accurate size.
                children = try FileManager.default.contentsOfDirectory(
                    at: dirURL,
                    includingPropertiesForKeys: keys,
                    options: []
                )
            } catch {
                skipped += 1
                return
            }

            for child in children {
                if isCancelled() { return }
                guard let values = try? child.resourceValues(forKeys: keySet) else {
                    skipped += 1
                    continue
                }
                // Strict symlink safety: never follow symlinks.
                if values.isSymbolicLink == true {
                    continue
                }
                let isDir = values.isDirectory == true
                let isPackage = values.isPackage == true
                if isDir {
                    walk(child, insidePackage: insidePackage || isPackage)
                } else {
                    let size = UInt64(max(0, values.totalFileAllocatedSize ?? values.fileSize ?? 0))
                    bytes &+= size
                    // Never list files inside a package (.photoslibrary, .app, etc.) as separate large files.
                    if collectLargeFiles && !insidePackage && !isPackage && size >= largeFileThresholdBytes {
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
                }
            }
        }

        walk(rootURL, insidePackage: rootIsPackage)
        return DirectoryMeasure(
            bytes: bytes,
            skipped: skipped,
            largeFiles: largeFiles,
            isPartial: skipped > 0
        )
    }
}
