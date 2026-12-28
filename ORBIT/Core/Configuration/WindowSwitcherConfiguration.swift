import Foundation

public struct SwitcherModifierFlags: OptionSet, Equatable, Sendable {
    public let rawValue: UInt

    public init(rawValue: UInt) {
        self.rawValue = rawValue
    }

    public static let shift = SwitcherModifierFlags(rawValue: 1 << 0)
    public static let control = SwitcherModifierFlags(rawValue: 1 << 1)
    public static let option = SwitcherModifierFlags(rawValue: 1 << 2)
    public static let command = SwitcherModifierFlags(rawValue: 1 << 3)
}

public enum SwitcherHotkeyPreset: String, CaseIterable, Codable, Identifiable, Sendable {
    case optionTab = "⌥ Tab"
    case optionSpace = "⌥ Space"
    case controlTab = "⌃ Tab"
    case controlSpace = "⌃ Space"
    case commandShiftSpace = "⇧ ⌘ Space"

    public var id: String { rawValue }

    public var displayName: String { rawValue }

    public var backwardDisplayName: String? {
        switch self {
        case .optionTab: "⌥ ⇧ Tab"
        case .optionSpace: "⌥ ⇧ Space"
        case .controlTab: "⌃ ⇧ Tab"
        case .controlSpace: "⌃ ⇧ Space"
        case .commandShiftSpace: nil
        }
    }

    /// Carbon virtual key code (matches `HIToolbox/Events.h`).
    public var keyCode: UInt32 {
        switch self {
        case .optionTab, .controlTab: 48      // kVK_Tab
        case .optionSpace, .controlSpace, .commandShiftSpace: 49 // kVK_Space
        }
    }

    /// Carbon modifier flags (cmdKey=256, shiftKey=512, optionKey=2048, controlKey=4096).
    public var carbonModifiers: UInt32 {
        switch self {
        case .optionTab, .optionSpace: 2048          // optionKey
        case .controlTab, .controlSpace: 4096        // controlKey
        case .commandShiftSpace: 256 | 512           // cmdKey | shiftKey
        }
    }

    /// Primary hold modifier whose release commits selection in hold-to-cycle mode.
    public var triggerModifier: SwitcherModifierFlags {
        switch self {
        case .optionTab, .optionSpace: .option
        case .controlTab, .controlSpace: .control
        case .commandShiftSpace: .command
        }
    }

    /// Modifiers required for the forward chord (without backward Shift).
    public var chordModifiers: SwitcherModifierFlags {
        switch self {
        case .optionTab, .optionSpace: .option
        case .controlTab, .controlSpace: .control
        case .commandShiftSpace: [.command, .shift]
        }
    }

    /// Whether `Shift` + chord can be registered as a distinct backward-cycle hotkey.
    public var supportsShiftBackward: Bool {
        !chordModifiers.contains(.shift)
    }

    public var backwardCarbonModifiers: UInt32? {
        supportsShiftBackward ? (carbonModifiers | 512) : nil
    }
}

public enum SwitcherListWidth: String, CaseIterable, Codable, Identifiable, Sendable {
    case compact = "Compact"
    case regular = "Regular"
    case wide = "Wide"

    public var id: String { rawValue }

    public var points: CGFloat {
        switch self {
        case .compact: 336
        case .regular: 382
        case .wide: 448
        }
    }
}

public enum SwitcherLayoutStyle: String, CaseIterable, Codable, Identifiable, Sendable {
    case horizontalStrip = "Strip"
    case grid = "Grid"
    case compactList = "List"

    public var id: String { rawValue }
}

public enum SwitcherThumbnailSize: String, CaseIterable, Codable, Identifiable, Sendable {
    case small = "Small"
    case medium = "Medium"
    case large = "Large"

    public var id: String { rawValue }

    public var cardWidth: CGFloat {
        switch self {
        case .small: 156
        case .medium: 204
        case .large: 252
        }
    }

    public var previewHeight: CGFloat {
        switch self {
        case .small: 96
        case .medium: 124
        case .large: 152
        }
    }
}

public enum SwitcherItemSpacing: String, CaseIterable, Codable, Identifiable, Sendable {
    case tight = "Tight"
    case regular = "Regular"
    case relaxed = "Relaxed"

    public var id: String { rawValue }

    public var points: CGFloat {
        switch self {
        case .tight: 8
        case .regular: 12
        case .relaxed: 18
        }
    }
}

public enum SwitcherSortOrder: String, CaseIterable, Codable, Identifiable, Sendable {
    case recentlyUsed = "Recently Used"
    case alphabetical = "Alphabetical"
    case appGrouped = "Grouped by App"

    public var id: String { rawValue }
}

public enum SwitcherMonitorPlacement: String, CaseIterable, Codable, Identifiable, Sendable {
    case pointerDisplay = "Display with Pointer"
    case mainDisplay = "Primary Display"
    case focusedDisplay = "Display with Active Window"

    public var id: String { rawValue }
}

public struct WindowSwitcherConfiguration: Equatable, Codable, Sendable {
    public var defaultMode: SwitcherMode
    public var hotkeyPreset: SwitcherHotkeyPreset
    public var enableGlobalHotkey: Bool
    /// Optional Accessibility-gated `CGEventTap` intercepting system `⌘ + Tab` / `⌘ + ⇧ + Tab`.
    /// Defaults to `false` so Orbit never hijacks system shortcuts without explicit user opt-in.
    public var replaceCommandTab: Bool
    public var layout: SwitcherLayoutStyle
    public var listWidth: SwitcherListWidth
    public var thumbnailSize: SwitcherThumbnailSize
    public var itemSpacing: SwitcherItemSpacing
    public var sortOrder: SwitcherSortOrder
    public var monitorPlacement: SwitcherMonitorPlacement
    public var showWindowThumbnails: Bool
    public var includeOffScreenWindows: Bool
    public var excludedBundleIdentifiers: [String]

    public static let `default` = WindowSwitcherConfiguration(
        defaultMode: .applications,
        hotkeyPreset: .optionTab,
        enableGlobalHotkey: true,
        replaceCommandTab: false,
        layout: .horizontalStrip,
        listWidth: .regular,
        thumbnailSize: .medium,
        itemSpacing: .regular,
        sortOrder: .recentlyUsed,
        monitorPlacement: .pointerDisplay,
        showWindowThumbnails: false,
        includeOffScreenWindows: true,
        excludedBundleIdentifiers: []
    )

    public init(
        defaultMode: SwitcherMode,
        hotkeyPreset: SwitcherHotkeyPreset,
        enableGlobalHotkey: Bool,
        replaceCommandTab: Bool,
        layout: SwitcherLayoutStyle,
        listWidth: SwitcherListWidth = .regular,
        thumbnailSize: SwitcherThumbnailSize,
        itemSpacing: SwitcherItemSpacing,
        sortOrder: SwitcherSortOrder,
        monitorPlacement: SwitcherMonitorPlacement,
        showWindowThumbnails: Bool,
        includeOffScreenWindows: Bool,
        excludedBundleIdentifiers: [String]
    ) {
        self.defaultMode = defaultMode
        self.hotkeyPreset = hotkeyPreset
        self.enableGlobalHotkey = enableGlobalHotkey
        self.replaceCommandTab = replaceCommandTab
        self.layout = layout
        self.listWidth = listWidth
        self.thumbnailSize = thumbnailSize
        self.itemSpacing = itemSpacing
        self.sortOrder = sortOrder
        self.monitorPlacement = monitorPlacement
        self.showWindowThumbnails = showWindowThumbnails
        self.includeOffScreenWindows = includeOffScreenWindows
        self.excludedBundleIdentifiers = excludedBundleIdentifiers
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = WindowSwitcherConfiguration.default
        self.defaultMode = try c.decodeIfPresent(SwitcherMode.self, forKey: .defaultMode) ?? d.defaultMode
        self.hotkeyPreset = try c.decodeIfPresent(SwitcherHotkeyPreset.self, forKey: .hotkeyPreset) ?? d.hotkeyPreset
        self.enableGlobalHotkey = try c.decodeIfPresent(Bool.self, forKey: .enableGlobalHotkey) ?? d.enableGlobalHotkey
        self.replaceCommandTab = try c.decodeIfPresent(Bool.self, forKey: .replaceCommandTab) ?? d.replaceCommandTab
        self.layout = try c.decodeIfPresent(SwitcherLayoutStyle.self, forKey: .layout) ?? d.layout
        self.listWidth = try c.decodeIfPresent(SwitcherListWidth.self, forKey: .listWidth) ?? d.listWidth
        self.thumbnailSize = try c.decodeIfPresent(SwitcherThumbnailSize.self, forKey: .thumbnailSize) ?? d.thumbnailSize
        self.itemSpacing = try c.decodeIfPresent(SwitcherItemSpacing.self, forKey: .itemSpacing) ?? d.itemSpacing
        self.sortOrder = try c.decodeIfPresent(SwitcherSortOrder.self, forKey: .sortOrder) ?? d.sortOrder
        self.monitorPlacement = try c.decodeIfPresent(SwitcherMonitorPlacement.self, forKey: .monitorPlacement) ?? d.monitorPlacement
        self.showWindowThumbnails = try c.decodeIfPresent(Bool.self, forKey: .showWindowThumbnails) ?? d.showWindowThumbnails
        self.includeOffScreenWindows = try c.decodeIfPresent(Bool.self, forKey: .includeOffScreenWindows) ?? d.includeOffScreenWindows
        self.excludedBundleIdentifiers = try c.decodeIfPresent([String].self, forKey: .excludedBundleIdentifiers) ?? d.excludedBundleIdentifiers
    }

    public mutating func toggleExclusion(bundleIdentifier: String) {
        if let idx = excludedBundleIdentifiers.firstIndex(of: bundleIdentifier) {
            excludedBundleIdentifiers.remove(at: idx)
        } else {
            excludedBundleIdentifiers.append(bundleIdentifier)
            excludedBundleIdentifiers.sort()
        }
    }

    public func isExcluded(_ bundleIdentifier: String?) -> Bool {
        guard let bundleIdentifier else { return false }
        return excludedBundleIdentifiers.contains(bundleIdentifier)
    }

    public func encodedString() -> String? {
        guard let data = try? JSONEncoder().encode(self) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func decoded(from string: String?) -> WindowSwitcherConfiguration {
        guard let string,
              let data = string.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(WindowSwitcherConfiguration.self, from: data) else {
            return .default
        }
        return decoded
    }
}

extension SwitcherMode: Codable {}
