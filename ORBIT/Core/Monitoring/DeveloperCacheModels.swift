import Darwin
import Foundation

/// Explicit allow-list of developer caches Orbit can inspect and move to Trash (direct children only).
public enum DeveloperCacheKind: String, CaseIterable, Identifiable, Sendable {
    case xcodeDerivedData
    case npmCache
    case homebrewCache

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .xcodeDerivedData: "Xcode DerivedData"
        case .npmCache: "npm Cache"
        case .homebrewCache: "Homebrew Cache"
        }
    }

    public var symbol: String {
        switch self {
        case .xcodeDerivedData: "hammer.fill"
        case .npmCache: "shippingbox.fill"
        case .homebrewCache: "mug.fill"
        }
    }

    /// Relative path components inside the user's home directory.
    public var relativeComponents: [String] {
        switch self {
        case .xcodeDerivedData: ["Library", "Developer", "Xcode", "DerivedData"]
        case .npmCache: [".npm", "_cacache"]
        case .homebrewCache: ["Library", "Caches", "Homebrew"]
        }
    }

    public var relativePath: String {
        relativeComponents.joined(separator: "/")
    }

    public var effectDescription: String {
        switch self {
        case .xcodeDerivedData:
            "Build artifacts and index data. Xcode rebuilds them automatically the next time you open or build a project."
        case .npmCache:
            "Downloaded npm package tarballs and metadata. Packages are fetched again the next time you run npm install."
        case .homebrewCache:
            "Downloaded Homebrew bottles and formula archives. Homebrew re-downloads anything needed on the next upgrade."
        }
    }

    /// Process names considered active usage of this cache. Exact case-insensitive match only
    /// (intentionally omits `node` to avoid false positives from unrelated Electron apps).
    public var blockingProcessNames: [String] {
        switch self {
        case .xcodeDerivedData: ["Xcode", "xcodebuild", "swift-build", "swift-frontend"]
        case .npmCache: ["npm", "npx"]
        case .homebrewCache: ["brew"]
        }
    }

    public var toolDisplayName: String {
        switch self {
        case .xcodeDerivedData: "Xcode"
        case .npmCache: "npm"
        case .homebrewCache: "Homebrew"
        }
    }
}

public struct RunningProcessDescriptor: Equatable, Sendable {
    public let name: String
    public let executablePath: String
    public let arguments: [String]

    public init(name: String, executablePath: String = "", arguments: [String] = []) {
        self.name = name
        self.executablePath = executablePath
        self.arguments = arguments
    }

    /// Reads `executablePath` and `argv[]` from a raw macOS `KERN_PROCARGS2` buffer.
    public static func parseProcArgs2(_ data: Data) -> (executablePath: String, arguments: [String])? {
        guard data.count >= 4 else { return nil }
        let argc = data.withUnsafeBytes { $0.loadUnaligned(as: Int32.self) }
        guard argc >= 0, argc <= 1024 else { return nil }

        let bytes = Array(data)
        var pos = 4
        guard let execEnd = bytes[pos...].firstIndex(of: 0) else { return nil }
        let execPath = String(decoding: bytes[pos..<execEnd], as: UTF8.self)
        pos = execEnd

        while pos < bytes.count && bytes[pos] == 0 {
            pos += 1
        }

        var args: [String] = []
        args.reserveCapacity(Int(argc))
        for _ in 0..<argc {
            guard pos < bytes.count else { break }
            let end = bytes[pos...].firstIndex(of: 0) ?? bytes.count
            args.append(String(decoding: bytes[pos..<end], as: UTF8.self))
            pos = end + 1
        }
        return (execPath, args)
    }

    /// Queries `proc_name`, `proc_pidpath`, and `KERN_PROCARGS2` for a live PID.
    public static func inspect(pid: pid_t) -> RunningProcessDescriptor? {
        var nameBuf = [CChar](repeating: 0, count: Int(MAXPATHLEN))
        let nameLen = proc_name(pid, &nameBuf, UInt32(nameBuf.count))
        let name: String = {
            guard nameLen > 0 else { return "" }
            return nameBuf.withUnsafeBufferPointer { ptr in
                guard let base = ptr.baseAddress else { return "" }
                return String(cString: base)
            }
        }()

        var pathBuf = [CChar](repeating: 0, count: Int(MAXPATHLEN))
        let pathLen = proc_pidpath(pid, &pathBuf, UInt32(pathBuf.count))
        let pidPath: String = {
            guard pathLen > 0 else { return "" }
            return pathBuf.withUnsafeBufferPointer { ptr in
                guard let base = ptr.baseAddress else { return "" }
                return String(cString: base)
            }
        }()

        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        var execPath = pidPath
        var args: [String] = []
        if sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > 4, size <= 1_048_576 {
            var buffer = Data(count: size)
            let ok = buffer.withUnsafeMutableBytes { raw -> Bool in
                guard let base = raw.baseAddress else { return false }
                return sysctl(&mib, 3, base, &size, nil, 0) == 0
            }
            if ok, let parsed = parseProcArgs2(buffer.prefix(size)) {
                if !parsed.executablePath.isEmpty {
                    execPath = parsed.executablePath
                }
                args = parsed.arguments
            }
        }

        guard !name.isEmpty || !execPath.isEmpty || !args.isEmpty else { return nil }
        return RunningProcessDescriptor(name: name, executablePath: execPath, arguments: args)
    }
}

public enum DeveloperCacheCopy {
    public static let movedToTrashMessage = "Moved to Trash. Empty Trash to reclaim space."
    public static let unsupportedSymlinkMessage = "Symlinked or custom cache location isn't supported."
    public static let closeToolsWarning = "Close Xcode, npm, and Homebrew before continuing. Automatic detection inspects process arguments and may miss very short-lived or wrapped commands."
    public static let dockerMainCommand = "docker system df"
    public static let dockerPruneCommand = "docker system prune"
    public static let dockerPruneWarning = "Warning: docker system prune permanently deletes unused containers, networks, and dangling images. It cannot be undone."
}

public enum DeveloperCacheRootStatus: Equatable, Sendable {
    case ready
    case missing
    case unsupportedSymlink(path: String)
    case unsupportedCustomLocation(configuredPath: String)
    case unreadable(reason: String)

    public var isUnsupported: Bool {
        switch self {
        case .unsupportedSymlink, .unsupportedCustomLocation: true
        default: false
        }
    }
}

public struct DeveloperCacheChild: Equatable, Identifiable, Sendable {
    public var id: String { path }
    public let name: String
    public let path: String
    public let sizeBytes: UInt64
    public let isPartialSize: Bool
    public let isDirectory: Bool
    public let isSymlink: Bool
    /// `true`/`false` only when the symlink's lexical target stays strictly inside the cache root; `nil` otherwise.
    public let isBrokenSymlink: Bool?

    public init(
        name: String,
        path: String,
        sizeBytes: UInt64,
        isPartialSize: Bool = false,
        isDirectory: Bool,
        isSymlink: Bool,
        isBrokenSymlink: Bool? = nil
    ) {
        self.name = name
        self.path = path
        self.sizeBytes = sizeBytes
        self.isPartialSize = isPartialSize
        self.isDirectory = isDirectory
        self.isSymlink = isSymlink
        self.isBrokenSymlink = isBrokenSymlink
    }
}

public struct DeveloperCacheSummary: Equatable, Identifiable, Sendable {
    public var id: DeveloperCacheKind { kind }
    public let kind: DeveloperCacheKind
    public let rootPath: String
    public let status: DeveloperCacheRootStatus
    public let children: [DeveloperCacheChild]
    public let totalBytes: UInt64
    public let isPartial: Bool
    public let runningToolName: String?

    public var isToolRunning: Bool { runningToolName != nil }

    public var runningToolReason: String? {
        guard let runningToolName else { return nil }
        return "\(kind.toolDisplayName) appears to be running (\(runningToolName)). Quit it before moving this cache to Trash."
    }

    public var nonSymlinkChildren: [DeveloperCacheChild] {
        children.filter { !$0.isSymlink }
    }

    public var symlinkChildren: [DeveloperCacheChild] {
        children.filter(\.isSymlink)
    }

    public var brokenSymlinkCount: Int {
        children.reduce(0) { $0 + (($1.isSymlink && $1.isBrokenSymlink == true) ? 1 : 0) }
    }

    public var selectableChildren: [DeveloperCacheChild] {
        guard status == .ready, !isToolRunning else { return [] }
        return nonSymlinkChildren
    }

    public init(
        kind: DeveloperCacheKind,
        rootPath: String,
        status: DeveloperCacheRootStatus,
        children: [DeveloperCacheChild],
        totalBytes: UInt64,
        isPartial: Bool,
        runningToolName: String?
    ) {
        self.kind = kind
        self.rootPath = rootPath
        self.status = status
        self.children = children
        self.totalBytes = totalBytes
        self.isPartial = isPartial
        self.runningToolName = runningToolName
    }
}

public struct DockerDiskInfo: Equatable, Sendable {
    public let found: Bool
    public let sizeBytes: UInt64
    public let rawPath: String?
    public let isUnsupportedSymlink: Bool

    public init(
        found: Bool = false,
        sizeBytes: UInt64 = 0,
        rawPath: String? = nil,
        isUnsupportedSymlink: Bool = false
    ) {
        self.found = found
        self.sizeBytes = sizeBytes
        self.rawPath = rawPath
        self.isUnsupportedSymlink = isUnsupportedSymlink
    }

    public static let notFound = DockerDiskInfo()
}

public struct DeveloperCacheScanResult: Equatable, Sendable {
    public let caches: [DeveloperCacheSummary]
    public let docker: DockerDiskInfo
    public let completedAt: Date

    public init(
        caches: [DeveloperCacheSummary],
        docker: DockerDiskInfo,
        completedAt: Date = .now
    ) {
        self.caches = caches
        self.docker = docker
        self.completedAt = completedAt
    }
}

public struct DeveloperCacheTrashFailure: Equatable, Identifiable, Sendable {
    public var id: String { path }
    public let name: String
    public let path: String
    public let reason: String

    public init(name: String, path: String, reason: String) {
        self.name = name
        self.path = path
        self.reason = reason
    }
}

public struct DeveloperCacheCleanupResult: Equatable, Sendable {
    public let kind: DeveloperCacheKind
    public let movedCount: Int
    public let movedBytes: UInt64
    public let movedNames: [String]
    public let failed: [DeveloperCacheTrashFailure]
    public let blockedReason: String?

    public init(
        kind: DeveloperCacheKind,
        movedCount: Int = 0,
        movedBytes: UInt64 = 0,
        movedNames: [String] = [],
        failed: [DeveloperCacheTrashFailure] = [],
        blockedReason: String? = nil
    ) {
        self.kind = kind
        self.movedCount = movedCount
        self.movedBytes = movedBytes
        self.movedNames = movedNames
        self.failed = failed
        self.blockedReason = blockedReason
    }

    public var summaryMessage: String? {
        if let blockedReason { return blockedReason }
        if movedCount > 0 && failed.isEmpty {
            return "\(DeveloperCacheCopy.movedToTrashMessage) (\(movedCount) \(movedCount == 1 ? "item" : "items"))."
        }
        if movedCount > 0 && !failed.isEmpty {
            return "\(DeveloperCacheCopy.movedToTrashMessage) (\(movedCount) moved, \(failed.count) failed)."
        }
        if !failed.isEmpty {
            return "Could not move \(failed.count) \(failed.count == 1 ? "item" : "items") to Trash."
        }
        return nil
    }
}

/// Pure path validation, symlink checking, and running-tool checks for Phase 5 developer caches.
/// Every method accepts an injectable `homeURL` so unit tests never touch real user caches.
public enum DeveloperCacheValidator {
    private static let forbiddenPrefixes = [
        "/System", "/Library", "/usr", "/bin", "/sbin", "/dev",
        "/etc", "/var/db", "/private/etc", "/private/var/db",
        "/Cores", "/opt", "/Applications"
    ]

    public static func rootURL(for kind: DeveloperCacheKind, homeURL: URL) -> URL {
        var url = homeURL.standardizedFileURL
        for component in kind.relativeComponents {
            url = url.appendingPathComponent(component)
        }
        return url
    }

    /// Returns true if `path` exists as a symbolic link (even if dangling). Uses `lstat` so symlinks are never followed.
    public static func isSymbolicLink(atPath path: String) -> Bool {
        var statBuf = stat()
        guard lstat(path, &statBuf) == 0 else { return false }
        return (statBuf.st_mode & S_IFMT) == S_IFLNK
    }

    private static func isDirectoryNoFollow(atPath path: String) -> Bool {
        var statBuf = stat()
        guard lstat(path, &statBuf) == 0 else { return false }
        return (statBuf.st_mode & S_IFMT) == S_IFDIR
    }

    private static func existsNoFollow(atPath path: String) -> Bool {
        var statBuf = stat()
        return lstat(path, &statBuf) == 0
    }

    /// Inspects every path component strictly beneath `homeURL` up to the cache root.
    /// Checking strictly below `homeURL` avoids false positives from macOS `/var -> /private/var` temp paths.
    public static func firstSymlinkComponent(for kind: DeveloperCacheKind, homeURL: URL) -> String? {
        var current = homeURL.standardizedFileURL
        for component in kind.relativeComponents {
            current = current.appendingPathComponent(component)
            if isSymbolicLink(atPath: current.path) {
                return current.path
            }
        }
        return nil
    }

    public static func checkRootStatus(
        for kind: DeveloperCacheKind,
        homeURL: URL,
        customLocationOverrides: [DeveloperCacheKind: String] = [:]
    ) -> DeveloperCacheRootStatus {
        let defaultRoot = rootURL(for: kind, homeURL: homeURL)

        if let rawOverride = customLocationOverrides[kind]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !rawOverride.isEmpty {
            let expanded = (rawOverride as NSString).expandingTildeInPath
            let overrideStd = URL(fileURLWithPath: expanded).standardizedFileURL.path
            let defaultStd = defaultRoot.standardizedFileURL.path
            let defaultResolved = homeURL.resolvingSymlinksInPath().standardizedFileURL
                .appendingPathComponent(kind.relativePath).standardizedFileURL.path
            if overrideStd != defaultStd && overrideStd != defaultResolved {
                return .unsupportedCustomLocation(configuredPath: rawOverride)
            }
        }

        if let symlinkPath = firstSymlinkComponent(for: kind, homeURL: homeURL) {
            return .unsupportedSymlink(path: symlinkPath)
        }

        let path = defaultRoot.path
        guard existsNoFollow(atPath: path) else {
            return .missing
        }
        guard isDirectoryNoFollow(atPath: path) else {
            return .unreadable(reason: "Expected a directory at \(path).")
        }

        do {
            _ = try FileManager.default.contentsOfDirectory(atPath: path)
            return .ready
        } catch {
            return .unreadable(reason: error.localizedDescription)
        }
    }

    /// Strict allow-list guard: ONLY existing, non-symlink **direct children** of one of the 3 cache roots may be trashed.
    public static func isSafeDirectChildToTrash(
        path: String,
        kind: DeveloperCacheKind,
        homeURL: URL,
        customLocationOverrides: [DeveloperCacheKind: String] = [:]
    ) -> Bool {
        guard !path.isEmpty, path.hasPrefix("/") else { return false }

        // Reject raw traversal segments before any standardization.
        if path.contains("/../") || path.hasSuffix("/..") || path.contains("/./") || path.hasSuffix("/.") {
            return false
        }

        // Root or any ancestor below homeURL must be ready (not symlinked, not custom location).
        guard checkRootStatus(for: kind, homeURL: homeURL, customLocationOverrides: customLocationOverrides) == .ready else {
            return false
        }

        let candidateURL = URL(fileURLWithPath: path).standardizedFileURL
        let standardized = candidateURL.path
        guard standardized != "/" else { return false }

        // Reject system-critical prefixes unconditionally.
        for prefix in forbiddenPrefixes {
            if standardized == prefix || standardized.hasPrefix(prefix + "/") {
                return false
            }
        }

        // Require exact direct-child parent match against the canonical root.
        let allowedRoot = rootURL(for: kind, homeURL: homeURL).standardizedFileURL.path
        let allowedRootResolved = homeURL.resolvingSymlinksInPath().standardizedFileURL
            .appendingPathComponent(kind.relativePath).standardizedFileURL.path
        let parentPath = candidateURL.deletingLastPathComponent().standardizedFileURL.path

        guard standardized != allowedRoot, standardized != allowedRootResolved else {
            return false
        }
        guard parentPath == allowedRoot || parentPath == allowedRootResolved else {
            return false
        }

        // Reject missing targets and symbolic links via lstat (never follows symlinks).
        var statBuf = stat()
        guard lstat(standardized, &statBuf) == 0 else { return false }
        let fileType = statBuf.st_mode & S_IFMT
        guard fileType != S_IFLNK else { return false }

        return true
    }

    /// Returns the first matching running process name blocking this cache, or `nil` if safe to clean.
    public static func matchingRunningTool(
        for kind: DeveloperCacheKind,
        inProcessNames processNames: [String]
    ) -> String? {
        let descriptors = processNames.map { RunningProcessDescriptor(name: $0) }
        return matchingRunningTool(for: kind, inProcesses: descriptors)
    }

    /// Inspects process names, executable paths, and `argv` so real `npm` (Node rewriting `argv[0]`)
    /// and `brew` (bash wrapper + portable ruby) commands are detected without blocking unrelated Node/Ruby/bash apps.
    public static func matchingRunningTool(
        for kind: DeveloperCacheKind,
        inProcesses processes: [RunningProcessDescriptor]
    ) -> String? {
        let targets = Set(kind.blockingProcessNames.map { $0.lowercased() })

        for proc in processes {
            let cleanName = proc.name.trimmingCharacters(in: .whitespacesAndNewlines)
            let nameBase = cleanName.isEmpty ? "" : URL(fileURLWithPath: cleanName).lastPathComponent.lowercased()
            let execBase = proc.executablePath.isEmpty ? "" : URL(fileURLWithPath: proc.executablePath).lastPathComponent.lowercased()
            let execLower = proc.executablePath.lowercased()
            let argv0 = proc.arguments.first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let argv0Lower = argv0.lowercased()

            // Direct name or executable basename match (covers Xcode, xcodebuild, swift-build, swift-frontend, npm, npx, brew).
            if targets.contains(nameBase) {
                return URL(fileURLWithPath: cleanName).lastPathComponent
            }
            if targets.contains(execBase) {
                return URL(fileURLWithPath: proc.executablePath).lastPathComponent
            }

            switch kind {
            case .xcodeDerivedData:
                if execLower.hasSuffix("/xcode.app/contents/macos/xcode") {
                    return "Xcode"
                }

            case .npmCache:
                // Real npm/npx run under `node` and rewrite argv[0] to e.g. "npm install" / "npm exec ...".
                // Match strictly on Node processes so unrelated Electron apps and plain `node server.js` are never blocked.
                let isNode = nameBase == "node" || execBase == "node" || nameBase.hasPrefix("npm ") || nameBase.hasPrefix("npx ")
                guard isNode else { continue }

                let argv0Base = argv0Lower.isEmpty ? "" : URL(fileURLWithPath: argv0Lower).lastPathComponent
                if argv0Lower == "npm" || argv0Lower.hasPrefix("npm ") || argv0Base == "npm" || nameBase.hasPrefix("npm ") {
                    return "npm"
                }
                if argv0Lower == "npx" || argv0Lower.hasPrefix("npx ") || argv0Base == "npx" || nameBase.hasPrefix("npx ") {
                    return "npx"
                }
                for arg in proc.arguments {
                    let trimmed = arg.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                    guard !trimmed.isEmpty else { continue }
                    let argBase = URL(fileURLWithPath: trimmed).lastPathComponent
                    if argBase == "npm-cli.js" || trimmed.hasSuffix("/node_modules/npm/bin/npm") {
                        return "npm"
                    }
                    if argBase == "npx-cli.js" || trimmed.hasSuffix("/node_modules/npm/bin/npx") {
                        return "npx"
                    }
                }

            case .homebrewCache:
                // Homebrew runs via `/bin/bash -p .../Library/Homebrew/brew.sh` and portable ruby under `.../Library/Homebrew/vendor/portable-ruby/...`.
                if execLower.contains("/library/homebrew/") {
                    return "brew"
                }
                let isShellOrRuby = ["bash", "sh", "zsh", "ruby"].contains(nameBase)
                    || ["bash", "sh", "zsh", "ruby"].contains(execBase)
                guard isShellOrRuby else { continue }
                for arg in proc.arguments {
                    let trimmed = arg.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                    if trimmed.contains("/library/homebrew/brew.sh")
                        || trimmed.contains("/library/homebrew/brew.rb")
                        || trimmed.hasSuffix("/bin/brew") {
                        return "brew"
                    }
                }
            }
        }
        return nil
    }
}

/// Pure, testable scanner for the 3 allow-listed developer caches + read-only Docker disk image usage.
public enum DeveloperCacheScanner {
    public static func scan(
        homeURL: URL,
        runningProcessNames: [String],
        customLocationOverrides: [DeveloperCacheKind: String] = [:],
        isCancelled: () -> Bool = { Task.isCancelled }
    ) -> DeveloperCacheScanResult {
        scan(
            homeURL: homeURL,
            runningProcesses: runningProcessNames.map { RunningProcessDescriptor(name: $0) },
            customLocationOverrides: customLocationOverrides,
            isCancelled: isCancelled
        )
    }

    public static func scan(
        homeURL: URL,
        runningProcesses: [RunningProcessDescriptor],
        customLocationOverrides: [DeveloperCacheKind: String] = [:],
        isCancelled: () -> Bool = { Task.isCancelled }
    ) -> DeveloperCacheScanResult {
        var summaries: [DeveloperCacheSummary] = []

        for kind in DeveloperCacheKind.allCases {
            if isCancelled() { break }
            let root = DeveloperCacheValidator.rootURL(for: kind, homeURL: homeURL)
            let status = DeveloperCacheValidator.checkRootStatus(
                for: kind,
                homeURL: homeURL,
                customLocationOverrides: customLocationOverrides
            )
            let runningTool = DeveloperCacheValidator.matchingRunningTool(for: kind, inProcesses: runningProcesses)

            guard status == .ready else {
                summaries.append(
                    DeveloperCacheSummary(
                        kind: kind,
                        rootPath: root.path,
                        status: status,
                        children: [],
                        totalBytes: 0,
                        isPartial: false,
                        runningToolName: runningTool
                    )
                )
                continue
            }

            let keys: [URLResourceKey] = [
                .isDirectoryKey,
                .isSymbolicLinkKey,
                .totalFileAllocatedSizeKey,
                .fileSizeKey
            ]
            let keySet = Set(keys)

            var childrenRecords: [DeveloperCacheChild] = []
            var totalBytes: UInt64 = 0
            var anyPartial = false

            let urls: [URL]
            do {
                urls = try FileManager.default.contentsOfDirectory(
                    at: root,
                    includingPropertiesForKeys: keys,
                    options: []
                )
            } catch {
                summaries.append(
                    DeveloperCacheSummary(
                        kind: kind,
                        rootPath: root.path,
                        status: .unreadable(reason: error.localizedDescription),
                        children: [],
                        totalBytes: 0,
                        isPartial: false,
                        runningToolName: runningTool
                    )
                )
                continue
            }

            for childURL in urls {
                if isCancelled() { break }
                let name = childURL.lastPathComponent
                // Never include Finder metadata? Keep real size honest; include hidden files/dirs.
                let isLink = DeveloperCacheValidator.isSymbolicLink(atPath: childURL.path)
                if isLink {
                    let broken = checkSymlinkBrokenInsideRoot(symlinkURL: childURL, rootURL: root)
                    childrenRecords.append(
                        DeveloperCacheChild(
                            name: name,
                            path: childURL.path,
                            sizeBytes: 0,
                            isPartialSize: false,
                            isDirectory: false,
                            isSymlink: true,
                            isBrokenSymlink: broken
                        )
                    )
                    continue
                }

                guard let values = try? childURL.resourceValues(forKeys: keySet) else {
                    anyPartial = true
                    continue
                }

                let isDir = values.isDirectory == true
                let size: UInt64
                let partial: Bool

                if isDir {
                    let measure = DiskScannerCore.measureDirectory(
                        at: childURL,
                        category: .caches,
                        largeFileThresholdBytes: .max,
                        collectLargeFiles: false,
                        isCancelled: isCancelled
                    )
                    size = measure.bytes
                    partial = measure.isPartial
                } else {
                    size = UInt64(max(0, values.totalFileAllocatedSize ?? values.fileSize ?? 0))
                    partial = false
                }

                if partial { anyPartial = true }
                totalBytes &+= size
                childrenRecords.append(
                    DeveloperCacheChild(
                        name: name,
                        path: childURL.path,
                        sizeBytes: size,
                        isPartialSize: partial,
                        isDirectory: isDir,
                        isSymlink: false
                    )
                )
            }

            childrenRecords.sort { $0.sizeBytes > $1.sizeBytes }
            summaries.append(
                DeveloperCacheSummary(
                    kind: kind,
                    rootPath: root.path,
                    status: .ready,
                    children: childrenRecords,
                    totalBytes: totalBytes,
                    isPartial: anyPartial,
                    runningToolName: runningTool
                )
            )
        }

        let docker = inspectDockerDisk(homeURL: homeURL)
        return DeveloperCacheScanResult(caches: summaries, docker: docker)
    }

    /// Checks whether a symlink's destination is broken ONLY if its lexical target stays strictly inside `rootURL`.
    /// Never follows symlinks or touches anything outside the cache root.
    private static func checkSymlinkBrokenInsideRoot(symlinkURL: URL, rootURL: URL) -> Bool? {
        guard let rawTarget = try? FileManager.default.destinationOfSymbolicLink(atPath: symlinkURL.path),
              !rawTarget.isEmpty else {
            return nil
        }
        let parentPath = (symlinkURL.deletingLastPathComponent().path as NSString).standardizingPath
        let stdRoot = (rootURL.path as NSString).standardizingPath
        let combined = rawTarget.hasPrefix("/")
            ? rawTarget
            : (parentPath as NSString).appendingPathComponent(rawTarget)
        let stdTarget = (combined as NSString).standardizingPath
        guard stdTarget.hasPrefix(parentPath + "/") || stdTarget.hasPrefix(stdRoot + "/") else {
            // Target points outside the cache root — do not inspect it.
            return nil
        }
        var statBuf = stat()
        return lstat(stdTarget, &statBuf) != 0
    }

    public static func inspectDockerDisk(homeURL: URL) -> DockerDiskInfo {
        let base = homeURL.standardizedFileURL
        let candidates: [[String]] = [
            ["Library", "Containers", "com.docker.docker", "Data", "vms", "0", "data", "Docker.raw"],
            ["Library", "Containers", "com.docker.docker", "Data", "vms", "0", "Docker.raw"]
        ]

        for components in candidates {
            var current = base
            var foundSymlink = false
            for component in components {
                current = current.appendingPathComponent(component)
                if DeveloperCacheValidator.isSymbolicLink(atPath: current.path) {
                    foundSymlink = true
                    break
                }
            }
            if foundSymlink {
                return DockerDiskInfo(found: false, sizeBytes: 0, rawPath: current.path, isUnsupportedSymlink: true)
            }

            var statBuf = stat()
            guard lstat(current.path, &statBuf) == 0 else { continue }
            guard (statBuf.st_mode & S_IFMT) == S_IFREG else { continue }

            let values = try? current.resourceValues(forKeys: [.totalFileAllocatedSizeKey, .fileSizeKey])
            let size = UInt64(max(0, values?.totalFileAllocatedSize ?? values?.fileSize ?? Int(statBuf.st_size)))
            return DockerDiskInfo(found: true, sizeBytes: size, rawPath: current.path, isUnsupportedSymlink: false)
        }

        return .notFound
    }
}
