import Foundation
import XCTest
@testable import OrbitCore

final class OrbitPhase4Tests: XCTestCase {
    func testClipboardConfigMigratesLegacyJSONWithDefaultQuickPasteHotkey() {
        let legacyJSON = #"{"isPaused":false,"maxItems":100,"retention":"7 days","ignoreConcealedTypes":true,"storeImages":true,"excludedBundleIdentifiers":[]}"#
        let decoded = ClipboardConfiguration.decoded(from: legacyJSON)
        XCTAssertTrue(decoded.quickPasteEnabled)
        XCTAssertEqual(decoded.quickPasteHotkey, ClipboardConfiguration.defaultQuickPasteHotkey)
        XCTAssertEqual(decoded.quickPasteHotkey?.displayName, "⌃ ⌥ V")
        XCTAssertEqual(decoded.quickPasteHotkey?.keyCode, 9)
    }

    func testQuickPasteHotkeyConflictsBidirectionallyWithSnapAndSwitcher() {
        let qp = ClipboardConfiguration.defaultQuickPasteHotkey
        // Does NOT conflict with default switcher (⌥ Tab) or default snap chords (arrows / Return).
        XCTAssertFalse(qp.conflicts(with: .optionTab))
        for (_, snap) in WindowSnapHotkeyBinding.defaultBindings {
            XCTAssertFalse(qp.matches(keyCode: snap.keyCode, carbonModifiers: snap.carbonModifiers))
        }

        // Detects conflict when set to same chord as Left Half.
        let leftHalf = WindowSnapHotkeyBinding.defaultBindings[.leftHalf]!
        XCTAssertTrue(leftHalf.matches(keyCode: leftHalf.keyCode, carbonModifiers: leftHalf.carbonModifiers))

        // Detects conflict with switcher chord.
        let switcherClash = WindowSnapHotkeyBinding(
            keyCode: SwitcherHotkeyPreset.optionSpace.keyCode,
            carbonModifiers: SwitcherHotkeyPreset.optionSpace.carbonModifiers,
            displayName: "⌥ Space"
        )
        XCTAssertTrue(switcherClash.conflicts(with: .optionSpace))
    }

    func testQuickPasteMoveSelectionWrapsAndHandlesEmptyList() {
        XCTAssertEqual(ClipboardQuickPasteLogic.moveSelection(currentIndex: 0, delta: 1, count: 0), 0)
        XCTAssertEqual(ClipboardQuickPasteLogic.moveSelection(currentIndex: 0, delta: -1, count: 4), 3)
        XCTAssertEqual(ClipboardQuickPasteLogic.moveSelection(currentIndex: 3, delta: 1, count: 4), 0)
        XCTAssertEqual(ClipboardQuickPasteLogic.moveSelection(currentIndex: 1, delta: 1, count: 4), 2)
    }

    func testQuickPasteFilterKeepsPinnedFirstAndMatchesQuery() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let unpinnedNew = ClipboardItem(kind: .text, textContent: "orbit notes", sourceAppName: "Notes", createdAt: now, isPinned: false, contentHash: "1")
        let pinnedOld = ClipboardItem(kind: .text, textContent: "orbit key", sourceAppName: "Safari", createdAt: now.addingTimeInterval(-300), isPinned: true, contentHash: "2")
        let other = ClipboardItem(kind: .text, textContent: "shopping list", sourceAppName: "Reminders", createdAt: now, isPinned: false, contentHash: "3")

        let results = ClipboardLogic.filterAndSort([unpinnedNew, pinnedOld, other], query: "orbit", kind: nil, favoritesOnly: false)
        XCTAssertEqual(results.map(\.id), [pinnedOld.id, unpinnedNew.id])
    }
}
