import XCTest
import CoreGraphics
@testable import OrbitCore

final class OrbitMilestone5Tests: XCTestCase {
    func testCandidateWindowFiltering() {
        let validBounds = CGRect(x: 100, y: 100, width: 1000, height: 700)
        XCTAssertTrue(
            SwitcherLogic.isCandidateWindow(
                layer: 0, alpha: 1.0, bounds: validBounds,
                ownerPID: 500, selfPID: 999, isRegularApp: true,
                bundleIdentifier: "com.apple.Safari", excludedBundleIDs: [],
                isOnScreen: true, includeOffScreen: true
            )
        )

        // Excludes ORBIT itself
        XCTAssertFalse(
            SwitcherLogic.isCandidateWindow(
                layer: 0, alpha: 1.0, bounds: validBounds,
                ownerPID: 999, selfPID: 999, isRegularApp: true,
                bundleIdentifier: "com.orbit.utility", excludedBundleIDs: [],
                isOnScreen: true, includeOffScreen: true
            )
        )

        // Excludes menu-bar strip & tiny helpers
        XCTAssertFalse(
            SwitcherLogic.isCandidateWindow(
                layer: 0, alpha: 1.0, bounds: CGRect(x: 0, y: 0, width: 1710, height: 38),
                ownerPID: 500, selfPID: 999, isRegularApp: true,
                bundleIdentifier: "com.apple.Safari", excludedBundleIDs: [],
                isOnScreen: true, includeOffScreen: true
            )
        )
        XCTAssertFalse(
            SwitcherLogic.isCandidateWindow(
                layer: 0, alpha: 1.0, bounds: CGRect(x: 0, y: 0, width: 64, height: 64),
                ownerPID: 500, selfPID: 999, isRegularApp: true,
                bundleIdentifier: "com.apple.Safari", excludedBundleIDs: [],
                isOnScreen: true, includeOffScreen: true
            )
        )

        // Excludes user-excluded bundles & off-screen when disabled
        XCTAssertFalse(
            SwitcherLogic.isCandidateWindow(
                layer: 0, alpha: 1.0, bounds: validBounds,
                ownerPID: 500, selfPID: 999, isRegularApp: true,
                bundleIdentifier: "com.secret.app", excludedBundleIDs: ["com.secret.app"],
                isOnScreen: true, includeOffScreen: true
            )
        )
        XCTAssertFalse(
            SwitcherLogic.isCandidateWindow(
                layer: 0, alpha: 1.0, bounds: validBounds,
                ownerPID: 500, selfPID: 999, isRegularApp: true,
                bundleIdentifier: "com.apple.Safari", excludedBundleIDs: [],
                isOnScreen: false, includeOffScreen: false
            )
        )

        // Excludes phantom AppKit/Electron 500x500 off-screen untitled backing windows
        XCTAssertTrue(
            SwitcherLogic.isPhantomBackingWindow(
                isOnScreen: false, bounds: CGRect(x: 0, y: 0, width: 500, height: 500), rawTitle: ""
            )
        )
        XCTAssertFalse(
            SwitcherLogic.isCandidateWindow(
                layer: 0, alpha: 1.0, bounds: CGRect(x: 0, y: 0, width: 500, height: 500),
                ownerPID: 500, selfPID: 999, isRegularApp: true,
                bundleIdentifier: "com.spotify.client", excludedBundleIDs: [],
                isOnScreen: false, includeOffScreen: true, rawTitle: ""
            )
        )
        // Keeps real 500x500 windows when on-screen OR titled
        XCTAssertFalse(
            SwitcherLogic.isPhantomBackingWindow(
                isOnScreen: true, bounds: CGRect(x: 0, y: 0, width: 500, height: 500), rawTitle: ""
            )
        )
        XCTAssertFalse(
            SwitcherLogic.isPhantomBackingWindow(
                isOnScreen: false, bounds: CGRect(x: 0, y: 0, width: 500, height: 500), rawTitle: "Preferences"
            )
        )
    }

    func testWindowSortingFilteringAndStepWrap() {
        let w1 = SwitchableWindowDescriptor(id: 1, pid: 10, appName: "Xcode", bundleIdentifier: "com.apple.dt.Xcode", rawTitle: "OrbitApp.swift", bounds: .zero, isOnScreen: true, zOrderIndex: 2, appLastActiveRank: 1)
        let w2 = SwitchableWindowDescriptor(id: 2, pid: 20, appName: "Safari", bundleIdentifier: "com.apple.Safari", rawTitle: "Apple Docs", bounds: .zero, isOnScreen: true, zOrderIndex: 1, appLastActiveRank: 0)
        let w3 = SwitchableWindowDescriptor(id: 3, pid: 10, appName: "Xcode", bundleIdentifier: "com.apple.dt.Xcode", rawTitle: "Package.swift", bounds: .zero, isOnScreen: true, zOrderIndex: 0, appLastActiveRank: 1)

        let mru = SwitcherLogic.filterAndSortWindows([w1, w2, w3], query: "", sortOrder: .recentlyUsed, excludedBundleIDs: [])
        XCTAssertEqual(mru.map(\.id), [2, 3, 1])

        let alpha = SwitcherLogic.filterAndSortWindows([w1, w2, w3], query: "", sortOrder: .alphabetical, excludedBundleIDs: [])
        XCTAssertEqual(alpha.map(\.displayTitle), ["Apple Docs", "OrbitApp.swift", "Package.swift"])

        let grouped = SwitcherLogic.filterAndSortWindows([w1, w2, w3], query: "", sortOrder: .appGrouped, excludedBundleIDs: [])
        XCTAssertEqual(grouped.map(\.id), [2, 3, 1])

        let searched = SwitcherLogic.filterAndSortWindows([w1, w2, w3], query: "orbitapp", sortOrder: .recentlyUsed, excludedBundleIDs: [])
        XCTAssertEqual(searched.map(\.id), [1])

        XCTAssertEqual(SwitcherLogic.stepIndex(current: 0, delta: -1, count: 3), 2)
        XCTAssertEqual(SwitcherLogic.stepIndex(current: 2, delta: 1, count: 3), 0)
        XCTAssertEqual(SwitcherLogic.stepIndex(current: 0, delta: 1, count: 0), 0)
    }

    func testWindowSwitcherConfigurationRoundTripAndExclusions() {
        var config = WindowSwitcherConfiguration.default
        XCTAssertFalse(config.replaceCommandTab) // Must stay opt-in
        XCTAssertEqual(config.hotkeyPreset, .optionTab)

        config.toggleExclusion(bundleIdentifier: "com.apple.Finder")
        XCTAssertTrue(config.isExcluded("com.apple.Finder"))

        config.replaceCommandTab = true
        config.layout = .grid
        config.thumbnailSize = .large
        config.monitorPlacement = .focusedDisplay

        let decoded = WindowSwitcherConfiguration.decoded(from: config.encodedString())
        XCTAssertEqual(decoded, config)

        config.toggleExclusion(bundleIdentifier: "com.apple.Finder")
        XCTAssertFalse(config.isExcluded("com.apple.Finder"))

        XCTAssertEqual(WindowSwitcherConfiguration.decoded(from: "invalid"), .default)
        XCTAssertEqual(WindowSwitcherConfiguration.default.layout, .horizontalStrip)
        XCTAssertEqual(WindowSwitcherConfiguration.default.listWidth, .regular)

        // Backward compatibility: older persisted JSON lacking `listWidth` decodes cleanly.
        let legacyJSON = """
        {
          "defaultMode": "Applications",
          "hotkeyPreset": "⌥ Tab",
          "enableGlobalHotkey": true,
          "replaceCommandTab": false,
          "layout": "List",
          "thumbnailSize": "Medium",
          "itemSpacing": "Regular",
          "sortOrder": "Recently Used",
          "monitorPlacement": "Display with Pointer",
          "showWindowThumbnails": true,
          "includeOffScreenWindows": true,
          "excludedBundleIdentifiers": []
        }
        """
        let legacyDecoded = WindowSwitcherConfiguration.decoded(from: legacyJSON)
        XCTAssertEqual(legacyDecoded.hotkeyPreset, .optionTab)
        XCTAssertEqual(legacyDecoded.listWidth, .regular)
    }

    func testSwitcherSessionLogicHoldCycleReleaseAndSearchPin() {
        // Initial selection lands on index 1 when frontmost matches index 0, otherwise 0 (e.g. ORBIT frontmost)
        XCTAssertEqual(SwitcherSessionLogic.initialSelectionIndex(itemCount: 4, firstMatchesFrontmost: true, backwards: false), 1)
        XCTAssertEqual(SwitcherSessionLogic.initialSelectionIndex(itemCount: 4, firstMatchesFrontmost: false, backwards: false), 0)
        XCTAssertEqual(SwitcherSessionLogic.initialSelectionIndex(itemCount: 4, firstMatchesFrontmost: true, backwards: true), 3)
        XCTAssertEqual(SwitcherSessionLogic.initialSelectionIndex(itemCount: 1, firstMatchesFrontmost: true, backwards: false), 0)

        // Modifier release commits ONLY when trigger modifier is lifted and search is NOT pinned
        XCTAssertFalse(SwitcherSessionLogic.shouldCommitOnModifierChange(activeTrigger: .option, currentModifiers: [.option], isPinnedForSearch: false))
        XCTAssertFalse(SwitcherSessionLogic.shouldCommitOnModifierChange(activeTrigger: .option, currentModifiers: [.option, .shift], isPinnedForSearch: false))
        XCTAssertTrue(SwitcherSessionLogic.shouldCommitOnModifierChange(activeTrigger: .option, currentModifiers: [], isPinnedForSearch: false))
        XCTAssertFalse(SwitcherSessionLogic.shouldCommitOnModifierChange(activeTrigger: .option, currentModifiers: [], isPinnedForSearch: true))
        XCTAssertFalse(SwitcherSessionLogic.shouldCommitOnModifierChange(activeTrigger: nil, currentModifiers: [], isPinnedForSearch: false))

        // Duplicate local Tab suppression when Carbon owns forward & backward chords
        XCTAssertTrue(SwitcherSessionLogic.shouldIgnoreDuplicateLocalEvent(
            carbonActive: true, backwardCarbonActive: true, preset: .optionTab, eventKeyCode: 48, eventModifiers: [.option]
        ))
        XCTAssertTrue(SwitcherSessionLogic.shouldIgnoreDuplicateLocalEvent(
            carbonActive: true, backwardCarbonActive: true, preset: .optionTab, eventKeyCode: 48, eventModifiers: [.option, .shift]
        ))
        // Bare Tab or Shift+Tab still works locally
        XCTAssertFalse(SwitcherSessionLogic.shouldIgnoreDuplicateLocalEvent(
            carbonActive: true, backwardCarbonActive: true, preset: .optionTab, eventKeyCode: 48, eventModifiers: []
        ))
        XCTAssertFalse(SwitcherSessionLogic.shouldIgnoreDuplicateLocalEvent(
            carbonActive: true, backwardCarbonActive: false, preset: .optionTab, eventKeyCode: 48, eventModifiers: [.option, .shift]
        ))

        // Hotkey preset metadata
        XCTAssertEqual(SwitcherHotkeyPreset.optionTab.triggerModifier, .option)
        XCTAssertEqual(SwitcherHotkeyPreset.optionTab.backwardCarbonModifiers, 2048 | 512)
        XCTAssertEqual(SwitcherHotkeyPreset.optionTab.backwardDisplayName, "⌥ ⇧ Tab")
        XCTAssertFalse(SwitcherHotkeyPreset.commandShiftSpace.supportsShiftBackward)
        XCTAssertNil(SwitcherHotkeyPreset.commandShiftSpace.backwardCarbonModifiers)

        // Animation speed token fallback
        XCTAssertEqual(OrbitAnimationSpeed.from(storedValue: "Fast"), .fast)
        XCTAssertEqual(OrbitAnimationSpeed.from(storedValue: "invalid"), .regular)
        XCTAssertEqual(OrbitAnimationSpeed.off.durationScale, 0.0)
    }

    func testVersionComparatorAndUpdateManifestDecoding() throws {
        XCTAssertTrue(OrbitVersionComparator.isNewer("0.2.0", than: "0.1.0"))
        XCTAssertTrue(OrbitVersionComparator.isNewer("v1.0", than: "0.9.9"))
        XCTAssertTrue(OrbitVersionComparator.isNewer("26.19.0", than: "26.18.0"))
        XCTAssertFalse(OrbitVersionComparator.isNewer("0.1.0", than: "0.1.0"))
        XCTAssertFalse(OrbitVersionComparator.isNewer("0.1.0", than: "0.2.0"))

        let json = """
        {
          "version": "0.2.0",
          "build": "2",
          "headline": "Performance and layout refinements",
          "releaseNotes": ["Faster window thumbnails", "Refined dark surfaces"],
          "downloadURL": "https://example.com/ORBIT-0.2.0.dmg",
          "publishedAt": "2027-01-10"
        }
        """.data(using: .utf8)!
        let manifest = try JSONDecoder().decode(OrbitUpdateManifest.self, from: json)
        XCTAssertEqual(manifest.version, "0.2.0")
        XCTAssertEqual(manifest.releaseNotes.count, 2)
        XCTAssertEqual(manifest.downloadURL?.scheme, "https")
    }
}
