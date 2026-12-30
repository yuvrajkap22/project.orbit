import Foundation
import XCTest
@testable import OrbitCore

final class OrbitPhase5Tests: XCTestCase {
    private var fakeHome: URL!
    private var externalDir: URL!
    private let fm = FileManager.default

    override func setUpWithError() throws {
        let base = fm.temporaryDirectory.appendingPathComponent("orbit-phase5-\(UUID().uuidString)")
        fakeHome = base.appendingPathComponent("home")
        externalDir = base.appendingPathComponent("external")
        try fm.createDirectory(at: fakeHome, withIntermediateDirectories: true)
        try fm.createDirectory(at: externalDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let parent = fakeHome?.deletingLastPathComponent() {
            try? fm.removeItem(at: parent)
        }
    }

    private func makeRoot(_ kind: DeveloperCacheKind) throws -> URL {
        let root = DeveloperCacheValidator.rootURL(for: kind, homeURL: fakeHome)
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    private func writeBytes(_ count: Int, to url: URL) throws {
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(repeating: 0x42, count: count).write(to: url)
    }

    func testDirectChildrenAllowedForAllThreeRootsOnly() throws {
        for kind in DeveloperCacheKind.allCases {
            let root = try makeRoot(kind)
            let directDir = root.appendingPathComponent("item-dir")
            let nestedFile = directDir.appendingPathComponent("nested.bin")
            try writeBytes(64, to: nestedFile)

            let directFile = root.appendingPathComponent("direct.tar.gz")
            try writeBytes(32, to: directFile)

            // Direct children allowed
            XCTAssertTrue(DeveloperCacheValidator.isSafeDirectChildToTrash(path: directDir.path, kind: kind, homeURL: fakeHome))
            XCTAssertTrue(DeveloperCacheValidator.isSafeDirectChildToTrash(path: directFile.path, kind: kind, homeURL: fakeHome))

            // Root itself rejected
            XCTAssertFalse(DeveloperCacheValidator.isSafeDirectChildToTrash(path: root.path, kind: kind, homeURL: fakeHome))

            // Nested grandchild rejected
            XCTAssertFalse(DeveloperCacheValidator.isSafeDirectChildToTrash(path: nestedFile.path, kind: kind, homeURL: fakeHome))

            // Traversal segments rejected
            XCTAssertFalse(DeveloperCacheValidator.isSafeDirectChildToTrash(path: root.path + "/item-dir/../direct.tar.gz", kind: kind, homeURL: fakeHome))
            XCTAssertFalse(DeveloperCacheValidator.isSafeDirectChildToTrash(path: root.path + "/./direct.tar.gz", kind: kind, homeURL: fakeHome))
            XCTAssertFalse(DeveloperCacheValidator.isSafeDirectChildToTrash(path: root.path + "/..", kind: kind, homeURL: fakeHome))

            // Missing direct child rejected
            let missing = root.appendingPathComponent("does-not-exist").path
            XCTAssertFalse(DeveloperCacheValidator.isSafeDirectChildToTrash(path: missing, kind: kind, homeURL: fakeHome))
        }
    }

    func testOutsidePathsSystemPrefixesAndDockerRejected() throws {
        let xcodeRoot = try makeRoot(.xcodeDerivedData)
        _ = xcodeRoot

        // Sibling outside cache root
        let sibling = fakeHome.appendingPathComponent("Documents/report.pdf")
        try writeBytes(16, to: sibling)
        XCTAssertFalse(DeveloperCacheValidator.isSafeDirectChildToTrash(path: sibling.path, kind: .xcodeDerivedData, homeURL: fakeHome))

        // Docker.raw must never be trashable
        let dockerRaw = fakeHome.appendingPathComponent("Library/Containers/com.docker.docker/Data/vms/0/data/Docker.raw")
        try writeBytes(128, to: dockerRaw)
        for kind in DeveloperCacheKind.allCases {
            XCTAssertFalse(DeveloperCacheValidator.isSafeDirectChildToTrash(path: dockerRaw.path, kind: kind, homeURL: fakeHome))
        }

        // System prefixes always rejected
        for sysPath in ["/System/Library", "/Library/Caches/Homebrew/foo", "/usr/bin/swift", "/Applications/Safari.app", "/opt/homebrew", "/etc/hosts", "relative/path", ""] {
            XCTAssertFalse(DeveloperCacheValidator.isSafeDirectChildToTrash(path: sysPath, kind: .homebrewCache, homeURL: fakeHome))
        }
    }

    func testSymlinkedRootAndAncestorReportUnsupportedAndBlockTrash() throws {
        // Case 1: Symlinked root (Homebrew)
        let targetBrew = externalDir.appendingPathComponent("real-brew")
        try fm.createDirectory(at: targetBrew, withIntermediateDirectories: true)
        let realChild = targetBrew.appendingPathComponent("formula.bottle.tar.gz")
        try writeBytes(128, to: realChild)

        let brewRoot = DeveloperCacheValidator.rootURL(for: .homebrewCache, homeURL: fakeHome)
        try fm.createDirectory(at: brewRoot.deletingLastPathComponent(), withIntermediateDirectories: true)
        try fm.createSymbolicLink(at: brewRoot, withDestinationURL: targetBrew)

        let brewStatus = DeveloperCacheValidator.checkRootStatus(for: .homebrewCache, homeURL: fakeHome)
        XCTAssertTrue(brewStatus.isUnsupported)
        if case let .unsupportedSymlink(path) = brewStatus {
            XCTAssertEqual(URL(fileURLWithPath: path).standardizedFileURL.path, brewRoot.standardizedFileURL.path)
        } else {
            XCTFail("Expected unsupportedSymlink for Homebrew root, got \(brewStatus)")
        }
        XCTAssertFalse(DeveloperCacheValidator.isSafeDirectChildToTrash(
            path: brewRoot.appendingPathComponent("formula.bottle.tar.gz").path,
            kind: .homebrewCache,
            homeURL: fakeHome
        ))

        // Case 2: Symlinked ancestor (.npm)
        let targetNpm = externalDir.appendingPathComponent("real-npm")
        try fm.createDirectory(at: targetNpm.appendingPathComponent("_cacache/item"), withIntermediateDirectories: true)
        let npmAncestor = fakeHome.appendingPathComponent(".npm")
        try fm.createSymbolicLink(at: npmAncestor, withDestinationURL: targetNpm)

        let npmStatus = DeveloperCacheValidator.checkRootStatus(for: .npmCache, homeURL: fakeHome)
        XCTAssertTrue(npmStatus.isUnsupported)
        if case let .unsupportedSymlink(path) = npmStatus {
            XCTAssertEqual(URL(fileURLWithPath: path).standardizedFileURL.path, npmAncestor.standardizedFileURL.path)
        } else {
            XCTFail("Expected unsupportedSymlink for .npm ancestor, got \(npmStatus)")
        }
    }

    func testCustomLocationOverrideReportsUnsupportedAndBlocksTrash() throws {
        let root = try makeRoot(.xcodeDerivedData)
        let child = root.appendingPathComponent("App-abc")
        try writeBytes(64, to: child.appendingPathComponent("build.db"))

        let customPath = externalDir.appendingPathComponent("CustomDerivedData").path
        let overrides: [DeveloperCacheKind: String] = [.xcodeDerivedData: customPath]

        let status = DeveloperCacheValidator.checkRootStatus(for: .xcodeDerivedData, homeURL: fakeHome, customLocationOverrides: overrides)
        XCTAssertEqual(status, .unsupportedCustomLocation(configuredPath: customPath))
        XCTAssertTrue(status.isUnsupported)
        XCTAssertFalse(DeveloperCacheValidator.isSafeDirectChildToTrash(
            path: child.path,
            kind: .xcodeDerivedData,
            homeURL: fakeHome,
            customLocationOverrides: overrides
        ))

        // Matching the default root path stays ready.
        let sameOverrides: [DeveloperCacheKind: String] = [.xcodeDerivedData: root.path]
        XCTAssertEqual(DeveloperCacheValidator.checkRootStatus(for: .xcodeDerivedData, homeURL: fakeHome, customLocationOverrides: sameOverrides), .ready)
    }

    func testSymlinkedDirectChildMarkedUnsupportedAndUnselectable() throws {
        let root = try makeRoot(.xcodeDerivedData)
        let realChild = root.appendingPathComponent("RealProject-123")
        try writeBytes(2048, to: realChild.appendingPathComponent(".hidden-index"))

        let externalTarget = externalDir.appendingPathComponent("outside-project")
        try writeBytes(4096, to: externalTarget.appendingPathComponent("data.bin"))
        let linkedChild = root.appendingPathComponent("LinkedProject-456")
        try fm.createSymbolicLink(at: linkedChild, withDestinationURL: externalTarget)

        // Internal symlink pointing to an existing downloads/ file inside cache root
        let internalTarget = root.appendingPathComponent("downloads/existing.tar.gz")
        try writeBytes(128, to: internalTarget)
        let validInternalLink = root.appendingPathComponent("valid-bottle")
        try fm.createSymbolicLink(atPath: validInternalLink.path, withDestinationPath: "downloads/existing.tar.gz")

        // Internal symlink pointing to a missing downloads/ file inside cache root
        let brokenInternalLink = root.appendingPathComponent("broken-bottle")
        try fm.createSymbolicLink(atPath: brokenInternalLink.path, withDestinationPath: "downloads/missing.tar.gz")

        XCTAssertTrue(DeveloperCacheValidator.isSafeDirectChildToTrash(path: realChild.path, kind: .xcodeDerivedData, homeURL: fakeHome))
        XCTAssertFalse(DeveloperCacheValidator.isSafeDirectChildToTrash(path: linkedChild.path, kind: .xcodeDerivedData, homeURL: fakeHome))
        XCTAssertFalse(DeveloperCacheValidator.isSafeDirectChildToTrash(path: validInternalLink.path, kind: .xcodeDerivedData, homeURL: fakeHome))
        XCTAssertFalse(DeveloperCacheValidator.isSafeDirectChildToTrash(path: brokenInternalLink.path, kind: .xcodeDerivedData, homeURL: fakeHome))

        let scan = DeveloperCacheScanner.scan(homeURL: fakeHome, runningProcessNames: [])
        let xcode = try XCTUnwrap(scan.caches.first { $0.kind == .xcodeDerivedData })
        XCTAssertEqual(xcode.status, .ready)
        XCTAssertEqual(Set(xcode.selectableChildren.map(\.name)), Set(["RealProject-123", "downloads"]))
        XCTAssertEqual(xcode.symlinkChildren.count, 3)
        XCTAssertEqual(xcode.brokenSymlinkCount, 1)
        XCTAssertNil(xcode.children.first { $0.name == "LinkedProject-456" }?.isBrokenSymlink)
        XCTAssertEqual(xcode.children.first { $0.name == "valid-bottle" }?.isBrokenSymlink, false)
        XCTAssertEqual(xcode.children.first { $0.name == "broken-bottle" }?.isBrokenSymlink, true)
        XCTAssertGreaterThan(xcode.totalBytes, 0)
    }

    func testMenuBarConfigDecodesLegacyJSONWithBatteryPercentageShown() {
        let legacy = #"{"enabledWidgets":["cpu","memory","battery"],"showInlineStats":true,"showDecimals":false,"orderedWidgets":["cpu","memory","battery"],"format":"Compact"}"#
        let decoded = MenuBarConfiguration.decoded(from: legacy)
        XCTAssertTrue(decoded.showBatteryPercentage)

        var hidden = decoded
        hidden.showBatteryPercentage = false
        let roundTripped = MenuBarConfiguration.decoded(from: hidden.encodedString())
        XCTAssertFalse(roundTripped.showBatteryPercentage)
    }

    func testRunningToolMatcherBlocksActiveCachesWithoutNodeFalsePositive() throws {
        XCTAssertEqual(DeveloperCacheValidator.matchingRunningTool(for: .xcodeDerivedData, inProcessNames: ["Safari", "xcodebuild"]), "xcodebuild")
        XCTAssertEqual(DeveloperCacheValidator.matchingRunningTool(for: .xcodeDerivedData, inProcessNames: ["Xcode"]), "Xcode")
        XCTAssertEqual(DeveloperCacheValidator.matchingRunningTool(for: .xcodeDerivedData, inProcessNames: ["swift-frontend"]), "swift-frontend")
        XCTAssertEqual(DeveloperCacheValidator.matchingRunningTool(for: .npmCache, inProcessNames: ["/opt/homebrew/bin/npm"]), "npm")
        XCTAssertEqual(DeveloperCacheValidator.matchingRunningTool(for: .homebrewCache, inProcessNames: ["brew"]), "brew")

        // `node` alone must NOT block npm cache (avoids Electron app false positives).
        XCTAssertNil(DeveloperCacheValidator.matchingRunningTool(for: .npmCache, inProcessNames: ["node", "Electron Helper"]))
        XCTAssertNil(DeveloperCacheValidator.matchingRunningTool(for: .homebrewCache, inProcessNames: ["Safari", "Finder"]))

        _ = try makeRoot(.homebrewCache)
        let brewRoot = DeveloperCacheValidator.rootURL(for: .homebrewCache, homeURL: fakeHome)
        try writeBytes(512, to: brewRoot.appendingPathComponent("downloads/foo.tar.gz"))

        let scan = DeveloperCacheScanner.scan(homeURL: fakeHome, runningProcessNames: ["brew"])
        let brew = try XCTUnwrap(scan.caches.first { $0.kind == .homebrewCache })
        XCTAssertTrue(brew.isToolRunning)
        XCTAssertNotNil(brew.runningToolReason)
        XCTAssertTrue(brew.selectableChildren.isEmpty)
    }

    func testDockerInspectionIsReadOnlyAndDetectsSymlink() throws {
        let missing = DeveloperCacheScanner.inspectDockerDisk(homeURL: fakeHome)
        XCTAssertFalse(missing.found)
        XCTAssertFalse(missing.isUnsupportedSymlink)

        let raw = fakeHome.appendingPathComponent("Library/Containers/com.docker.docker/Data/vms/0/data/Docker.raw")
        try writeBytes(4096, to: raw)
        let found = DeveloperCacheScanner.inspectDockerDisk(homeURL: fakeHome)
        XCTAssertTrue(found.found)
        XCTAssertGreaterThan(found.sizeBytes, 0)
        XCTAssertFalse(found.isUnsupportedSymlink)

        // Replace Docker.raw with a symlink and verify unsupported detection.
        try fm.removeItem(at: raw)
        let target = externalDir.appendingPathComponent("Docker.raw")
        try writeBytes(4096, to: target)
        try fm.createSymbolicLink(at: raw, withDestinationURL: target)
        let linked = DeveloperCacheScanner.inspectDockerDisk(homeURL: fakeHome)
        XCTAssertFalse(linked.found)
        XCTAssertTrue(linked.isUnsupportedSymlink)
    }

    func testCleanupCopyAndFailureAccounting() {
        XCTAssertEqual(DeveloperCacheCopy.movedToTrashMessage, "Moved to Trash. Empty Trash to reclaim space.")
        XCTAssertFalse(DeveloperCacheCopy.movedToTrashMessage.localizedCaseInsensitiveContains("freed"))
        XCTAssertEqual(DeveloperCacheCopy.dockerMainCommand, "docker system df")
        XCTAssertTrue(DeveloperCacheCopy.dockerPruneWarning.localizedCaseInsensitiveContains("permanently deletes"))

        let partial = DeveloperCacheCleanupResult(
            kind: .npmCache,
            movedCount: 2,
            movedBytes: 1024,
            movedNames: ["a", "b"],
            failed: [DeveloperCacheTrashFailure(name: "c", path: "/fake/c", reason: "Permission denied")]
        )
        let message = partial.summaryMessage ?? ""
        XCTAssertTrue(message.contains("Moved to Trash. Empty Trash to reclaim space."))
        XCTAssertTrue(message.contains("2 moved, 1 failed"))
        XCTAssertFalse(message.localizedCaseInsensitiveContains("freed"))

        let blocked = DeveloperCacheCleanupResult(
            kind: .xcodeDerivedData,
            blockedReason: "Xcode appears to be running (Xcode)."
        )
        XCTAssertEqual(blocked.summaryMessage, "Xcode appears to be running (Xcode).")
        XCTAssertTrue(DeveloperCacheCopy.closeToolsWarning.localizedCaseInsensitiveContains("Close Xcode, npm, and Homebrew"))
    }

    func testDiskBytesFormatsZeroAsZeroKB() {
        XCTAssertEqual(OrbitFormat.diskBytes(0), "0 KB")
        XCTAssertNotEqual(OrbitFormat.diskBytes(0), "Zero KB")
    }

    func testRealRunningNpmBrewAndUnrelatedNodeProcesses() throws {
        // Test real `node` process is NOT falsely treated as npm.
        if let nodeURL = findExecutable("node") {
            let nodeProc = Process()
            nodeProc.executableURL = nodeURL
            nodeProc.arguments = ["-e", "setTimeout(()=>{}, 4000)"]
            nodeProc.standardOutput = Pipe()
            nodeProc.standardError = Pipe()
            try nodeProc.run()
            defer { nodeProc.terminate(); nodeProc.waitUntilExit() }

            Thread.sleep(forTimeInterval: 0.35)
            let desc = try XCTUnwrap(RunningProcessDescriptor.inspect(pid: nodeProc.processIdentifier))
            XCTAssertNil(
                DeveloperCacheValidator.matchingRunningTool(for: .npmCache, inProcesses: [desc]),
                "Unrelated node process was falsely flagged: \(desc)"
            )
            XCTAssertNil(
                DeveloperCacheValidator.matchingRunningTool(for: .homebrewCache, inProcesses: [desc]),
                "Unrelated node process was falsely flagged as brew: \(desc)"
            )
        } else {
            throw XCTSkip("node not installed")
        }

        // Test real `npm install` (local temp package.json with preinstall sleep, offline, zero network).
        if let npmURL = findExecutable("npm") {
            let pkgDir = fakeHome.appendingPathComponent("npm-real-test")
            try fm.createDirectory(at: pkgDir, withIntermediateDirectories: true)
            let pkgJSON = #"{"name":"orbit-test","scripts":{"preinstall":"sleep 4"}}"#
            try Data(pkgJSON.utf8).write(to: pkgDir.appendingPathComponent("package.json"))

            let npmProc = Process()
            npmProc.executableURL = npmURL
            npmProc.currentDirectoryURL = pkgDir
            npmProc.arguments = ["install", "--offline", "--no-audit", "--no-fund"]
            npmProc.standardOutput = Pipe()
            npmProc.standardError = Pipe()
            try npmProc.run()
            defer { npmProc.terminate(); npmProc.waitUntilExit() }

            Thread.sleep(forTimeInterval: 0.5)
            let desc = try XCTUnwrap(RunningProcessDescriptor.inspect(pid: npmProc.processIdentifier))
            XCTAssertEqual(
                DeveloperCacheValidator.matchingRunningTool(for: .npmCache, inProcesses: [desc]),
                "npm",
                "Real npm install was NOT detected: \(desc)"
            )
        } else {
            throw XCTSkip("npm not installed")
        }

        // Test real `brew` command (both bash wrapper if still alive and portable ruby child).
        let brewPath = "/opt/homebrew/bin/brew"
        if fm.isExecutableFile(atPath: brewPath) {
            let brewProc = Process()
            brewProc.executableURL = URL(fileURLWithPath: brewPath)
            brewProc.arguments = ["ruby", "-e", "sleep 4"]
            brewProc.standardOutput = Pipe()
            brewProc.standardError = Pipe()
            try brewProc.run()
            defer { brewProc.terminate(); brewProc.waitUntilExit() }

            Thread.sleep(forTimeInterval: 0.9)
            let desc = try XCTUnwrap(RunningProcessDescriptor.inspect(pid: brewProc.processIdentifier))
            XCTAssertEqual(
                DeveloperCacheValidator.matchingRunningTool(for: .homebrewCache, inProcesses: [desc]),
                "brew",
                "Real brew process was NOT detected: \(desc)"
            )
        } else {
            throw XCTSkip("brew not installed")
        }
    }

    func testBashBrewWrapperDetectedWithoutBlockingPlainBash() {
        let brewBash = RunningProcessDescriptor(
            name: "bash",
            executablePath: "/bin/bash",
            arguments: ["/bin/bash", "-p", "/opt/homebrew/Library/Homebrew/brew.sh", "install", "wget"]
        )
        XCTAssertEqual(DeveloperCacheValidator.matchingRunningTool(for: .homebrewCache, inProcesses: [brewBash]), "brew")

        let plainBash = RunningProcessDescriptor(
            name: "bash",
            executablePath: "/bin/bash",
            arguments: ["/bin/bash", "-c", "echo brew install"]
        )
        XCTAssertNil(DeveloperCacheValidator.matchingRunningTool(for: .homebrewCache, inProcesses: [plainBash]))

        let plainRuby = RunningProcessDescriptor(
            name: "ruby",
            executablePath: "/usr/bin/ruby",
            arguments: ["/usr/bin/ruby", "my_script.rb"]
        )
        XCTAssertNil(DeveloperCacheValidator.matchingRunningTool(for: .homebrewCache, inProcesses: [plainRuby]))
    }

    private func findExecutable(_ name: String) -> URL? {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        proc.arguments = ["which", name]
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = Pipe()
        do {
            try proc.run()
            proc.waitUntilExit()
            guard proc.terminationStatus == 0 else { return nil }
            let path = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return path.isEmpty ? nil : URL(fileURLWithPath: path)
        } catch {
            return nil
        }
    }
}
