import XCTest
@testable import OrbitCore

final class OrbitMilestone7Tests: XCTestCase {
    func testConcealedTypeAndPasswordManagerExclusions() {
        XCTAssertTrue(ClipboardLogic.containsConcealedType(["public.utf8-plain-text", "org.nspasteboard.ConcealedType"]))
        XCTAssertTrue(ClipboardLogic.containsConcealedType(["org.nspasteboard.TransientType"]))
        XCTAssertFalse(ClipboardLogic.containsConcealedType(["public.utf8-plain-text"]))

        let excluded = ClipboardConfiguration.defaultExcludedPasswordManagers
        XCTAssertTrue(ClipboardLogic.isExcludedApp(bundleID: "com.1password.1password", excluded: excluded))
        XCTAssertTrue(ClipboardLogic.isExcludedApp(bundleID: "COM.APPLE.KEYCHAINACCESS", excluded: excluded))
        XCTAssertFalse(ClipboardLogic.isExcludedApp(bundleID: "com.apple.Safari", excluded: excluded))
    }

    func testDeduplicationPreservesPinAndFavorite() {
        let cfg = ClipboardConfiguration(maxItems: 10, retention: .sevenDays)
        let hash = ClipboardLogic.stableHash(for: "hello orbit")
        let first = ClipboardItem(
            kind: .text,
            textContent: "hello orbit",
            createdAt: Date(timeIntervalSince1970: 100),
            isPinned: true,
            isFavorite: true,
            contentHash: hash
        )
        let second = ClipboardItem(
            kind: .text,
            textContent: "second item",
            createdAt: Date(timeIntervalSince1970: 150),
            contentHash: ClipboardLogic.stableHash(for: "second item")
        )
        let duplicate = ClipboardItem(
            kind: .text,
            textContent: "hello orbit",
            createdAt: Date(timeIntervalSince1970: 200),
            contentHash: hash
        )

        let result = ClipboardLogic.deduplicateAndInsert(duplicate, into: [second, first], config: cfg, now: Date(timeIntervalSince1970: 200))
        XCTAssertEqual(result.count, 2)
        XCTAssertEqual(result[0].textContent, "hello orbit")
        XCTAssertTrue(result[0].isPinned)
        XCTAssertTrue(result[0].isFavorite)
    }

    func testRetentionAndCapKeepPinnedItems() {
        let now = Date(timeIntervalSince1970: 10_000)
        let oldPinned = ClipboardItem(
            kind: .text,
            textContent: "pinned",
            createdAt: Date(timeIntervalSince1970: 10),
            isPinned: true,
            contentHash: "a"
        )
        let oldUnpinned = ClipboardItem(
            kind: .text,
            textContent: "expired",
            createdAt: Date(timeIntervalSince1970: 10),
            contentHash: "b"
        )
        let fresh = ClipboardItem(
            kind: .text,
            textContent: "fresh",
            createdAt: now.addingTimeInterval(-60),
            contentHash: "c"
        )
        let cfg = ClipboardConfiguration(maxItems: 10, retention: .oneHour)
        let kept = ClipboardLogic.applyRetentionAndCap([oldPinned, oldUnpinned, fresh], config: cfg, now: now)
        XCTAssertEqual(kept.count, 2)
        XCTAssertTrue(kept.contains(where: { $0.textContent == "pinned" }))
        XCTAssertTrue(kept.contains(where: { $0.textContent == "fresh" }))
        XCTAssertFalse(kept.contains(where: { $0.textContent == "expired" }))
    }

    func testFilterAndSortOrdersPinnedFirst() {
        let now = Date()
        let unpinned = ClipboardItem(kind: .url, textContent: "https://apple.com", createdAt: now, contentHash: "1")
        let pinned = ClipboardItem(kind: .text, textContent: "apple notes", createdAt: now.addingTimeInterval(-500), isPinned: true, contentHash: "2")
        let other = ClipboardItem(kind: .text, textContent: "banana", createdAt: now, isFavorite: true, contentHash: "3")

        let searched = ClipboardLogic.filterAndSort([unpinned, pinned, other], query: "apple", kind: nil, favoritesOnly: false)
        XCTAssertEqual(searched.map(\.contentHash), ["2", "1"])

        let favs = ClipboardLogic.filterAndSort([unpinned, pinned, other], query: "", kind: nil, favoritesOnly: true)
        XCTAssertEqual(favs.map(\.contentHash), ["3"])
    }
}
