import Foundation
import CoreGraphics

public struct SwitchableAppDescriptor: Equatable, Identifiable, Sendable {
    public let id: Int32
    public let name: String
    public let bundleIdentifier: String?
    public let lastActiveRank: Int
    public let windowCount: Int

    public init(
        id: Int32,
        name: String,
        bundleIdentifier: String?,
        lastActiveRank: Int,
        windowCount: Int = 0
    ) {
        self.id = id
        self.name = name
        self.bundleIdentifier = bundleIdentifier
        self.lastActiveRank = lastActiveRank
        self.windowCount = windowCount
    }
}

public struct SwitchableWindowDescriptor: Equatable, Identifiable, Sendable {
    public let id: UInt32
    public let pid: Int32
    public let appName: String
    public let bundleIdentifier: String?
    public let rawTitle: String
    public let bounds: CGRect
    public let isOnScreen: Bool
    public let zOrderIndex: Int
    public let appLastActiveRank: Int

    public var displayTitle: String {
        let trimmed = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? appName : trimmed
    }

    public var hasDistinctTitle: Bool {
        let trimmed = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && trimmed != appName
    }

    public init(
        id: UInt32,
        pid: Int32,
        appName: String,
        bundleIdentifier: String?,
        rawTitle: String,
        bounds: CGRect,
        isOnScreen: Bool,
        zOrderIndex: Int,
        appLastActiveRank: Int
    ) {
        self.id = id
        self.pid = pid
        self.appName = appName
        self.bundleIdentifier = bundleIdentifier
        self.rawTitle = rawTitle
        self.bounds = bounds
        self.isOnScreen = isOnScreen
        self.zOrderIndex = zOrderIndex
        self.appLastActiveRank = appLastActiveRank
    }
}

public enum SwitcherLogic {
    /// Detects phantom unmapped AppKit/Electron backing windows (off-screen, empty title,
    /// sentinel 500×500 frame) that produce blank grey "Space" duplicates in window lists.
    public static func isPhantomBackingWindow(
        isOnScreen: Bool,
        bounds: CGRect,
        rawTitle: String
    ) -> Bool {
        guard !isOnScreen else { return false }
        let trimmed = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty && abs(bounds.width - 500) < 1 && abs(bounds.height - 500) < 1
    }

    /// Rejects tiny helper strips, menu bars, phantom backing windows, and ORBIT's own windows.
    public static func isCandidateWindow(
        layer: Int,
        alpha: Double,
        bounds: CGRect,
        ownerPID: Int32,
        selfPID: Int32,
        isRegularApp: Bool,
        bundleIdentifier: String?,
        excludedBundleIDs: Set<String>,
        isOnScreen: Bool,
        includeOffScreen: Bool,
        rawTitle: String = ""
    ) -> Bool {
        guard layer == 0,
              alpha > 0.05,
              ownerPID > 0,
              ownerPID != selfPID,
              isRegularApp else {
            return false
        }
        if !includeOffScreen && !isOnScreen {
            return false
        }
        if isPhantomBackingWindow(isOnScreen: isOnScreen, bounds: bounds, rawTitle: rawTitle) {
            return false
        }
        if let bundleIdentifier, excludedBundleIDs.contains(bundleIdentifier) {
            return false
        }
        // Reject menu-bar strips (e.g. 1710x38) and tiny utility popups (e.g. 64x64).
        guard bounds.width >= 120, bounds.height >= 80 else {
            return false
        }
        return true
    }

    public static func filterAndSortWindows(
        _ windows: [SwitchableWindowDescriptor],
        query: String,
        sortOrder: SwitcherSortOrder,
        excludedBundleIDs: Set<String>
    ) -> [SwitchableWindowDescriptor] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered = windows.filter { win in
            if let bid = win.bundleIdentifier, excludedBundleIDs.contains(bid) { return false }
            guard !trimmed.isEmpty else { return true }
            return win.appName.localizedCaseInsensitiveContains(trimmed)
                || win.rawTitle.localizedCaseInsensitiveContains(trimmed)
                || (win.bundleIdentifier?.localizedCaseInsensitiveContains(trimmed) ?? false)
        }

        switch sortOrder {
        case .recentlyUsed:
            return filtered.sorted { lhs, rhs in
                if lhs.appLastActiveRank != rhs.appLastActiveRank {
                    return lhs.appLastActiveRank < rhs.appLastActiveRank
                }
                if lhs.zOrderIndex != rhs.zOrderIndex {
                    return lhs.zOrderIndex < rhs.zOrderIndex
                }
                return lhs.id < rhs.id
            }
        case .alphabetical:
            return filtered.sorted { lhs, rhs in
                let cmp = lhs.displayTitle.localizedStandardCompare(rhs.displayTitle)
                if cmp != .orderedSame { return cmp == .orderedAscending }
                return lhs.appName.localizedStandardCompare(rhs.appName) == .orderedAscending
            }
        case .appGrouped:
            return filtered.sorted { lhs, rhs in
                let appCmp = lhs.appName.localizedStandardCompare(rhs.appName)
                if appCmp != .orderedSame { return appCmp == .orderedAscending }
                if lhs.zOrderIndex != rhs.zOrderIndex { return lhs.zOrderIndex < rhs.zOrderIndex }
                return lhs.displayTitle.localizedStandardCompare(rhs.displayTitle) == .orderedAscending
            }
        }
    }

    public static func stepIndex(current: Int, delta: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        let mod = (current + delta) % count
        return mod < 0 ? mod + count : mod
    }
}

/// Pure, unit-testable state helpers for native hold-to-cycle / release-to-commit switching.
public enum SwitcherSessionLogic {
    /// Selects the previous app/window (index 1) when the frontmost app matches index 0,
    /// otherwise index 0 (for example when ORBIT itself is frontmost and excluded from the list).
    public static func initialSelectionIndex(
        itemCount: Int,
        firstMatchesFrontmost: Bool,
        backwards: Bool
    ) -> Int {
        guard itemCount > 0 else { return 0 }
        if backwards { return itemCount - 1 }
        if firstMatchesFrontmost && itemCount > 1 { return 1 }
        return 0
    }

    /// Returns true when the trigger modifier that opened the switcher has been released
    /// and the user has NOT pinned the overlay open for searching.
    public static func shouldCommitOnModifierChange(
        activeTrigger: SwitcherModifierFlags?,
        currentModifiers: SwitcherModifierFlags,
        isPinnedForSearch: Bool
    ) -> Bool {
        guard let activeTrigger, !activeTrigger.isEmpty, !isPinnedForSearch else {
            return false
        }
        return !currentModifiers.contains(activeTrigger)
    }

    /// Prevents double-stepping when Carbon handles the hotkey chord globally and AppKit also
    /// delivers the keyDown event to the focused switcher panel.
    public static func shouldIgnoreDuplicateLocalEvent(
        carbonActive: Bool,
        backwardCarbonActive: Bool,
        preset: SwitcherHotkeyPreset,
        eventKeyCode: UInt32,
        eventModifiers: SwitcherModifierFlags
    ) -> Bool {
        guard carbonActive, eventKeyCode == preset.keyCode else { return false }
        let relevant = eventModifiers.intersection([.shift, .control, .option, .command])
        if relevant == preset.chordModifiers {
            return true
        }
        if backwardCarbonActive && preset.supportsShiftBackward {
            let backwardChord = preset.chordModifiers.union(.shift)
            if relevant == backwardChord {
                return true
            }
        }
        return false
    }
}
