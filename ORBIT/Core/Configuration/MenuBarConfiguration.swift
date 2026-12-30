import Foundation

public enum MenuBarWidgetKind: String, CaseIterable, Codable, Identifiable, Sendable {
    case cpu
    case memory
    case gpu
    case networkDown
    case networkUp
    case battery
    case storage

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .cpu: "CPU"
        case .memory: "Memory"
        case .gpu: "GPU"
        case .networkDown: "Download Speed"
        case .networkUp: "Upload Speed"
        case .battery: "Battery"
        case .storage: "Storage"
        }
    }

    public var compactLabel: String {
        switch self {
        case .cpu: "CPU"
        case .memory: "MEM"
        case .gpu: "GPU"
        case .networkDown: "DN"
        case .networkUp: "UP"
        case .battery: "BAT"
        case .storage: "DSK"
        }
    }

    /// Crisp SF Symbol rendered as a monochrome template icon in the macOS menu bar.
    public var symbol: String {
        switch self {
        case .cpu: "cpu"
        case .memory: "memorychip"
        case .gpu: "cube.transparent"
        case .networkDown: "arrow.down.circle"
        case .networkUp: "arrow.up.circle"
        case .battery: "battery.100percent"
        case .storage: "internaldrive"
        }
    }
}

public enum MenuBarDisplayFormat: String, CaseIterable, Codable, Identifiable, Sendable {
    case iconOnly = "Icon only"
    case compact = "Compact"
    case expanded = "Expanded"

    public var id: String { rawValue }
}

public struct MenuBarConfiguration: Equatable, Codable, Sendable {
    public var orderedWidgets: [MenuBarWidgetKind]
    public var enabledWidgets: Set<MenuBarWidgetKind>
    public var format: MenuBarDisplayFormat
    public var showDecimals: Bool
    /// Explicit user switch matching OneMenu-style choice: hide all inline stats (icon only) vs show live values.
    public var showInlineStats: Bool
    /// Controls whether the numeric percentage is shown next to the battery symbol in the menu bar.
    public var showBatteryPercentage: Bool

    public static let `default` = MenuBarConfiguration(
        orderedWidgets: MenuBarWidgetKind.allCases,
        enabledWidgets: [.cpu, .memory],
        format: .compact,
        showDecimals: false,
        showInlineStats: true,
        showBatteryPercentage: true
    )

    public init(
        orderedWidgets: [MenuBarWidgetKind],
        enabledWidgets: Set<MenuBarWidgetKind>,
        format: MenuBarDisplayFormat,
        showDecimals: Bool,
        showInlineStats: Bool = true,
        showBatteryPercentage: Bool = true
    ) {
        self.orderedWidgets = orderedWidgets
        self.enabledWidgets = enabledWidgets
        self.format = format
        self.showDecimals = showDecimals
        self.showInlineStats = showInlineStats
        self.showBatteryPercentage = showBatteryPercentage
    }

    public var activeOrderedWidgets: [MenuBarWidgetKind] {
        guard showInlineStats, format != .iconOnly else { return [] }
        return orderedWidgets.filter { enabledWidgets.contains($0) }
    }

    public mutating func moveWidget(at index: Int, offset: Int) {
        let destination = index + offset
        guard orderedWidgets.indices.contains(index),
              orderedWidgets.indices.contains(destination),
              index != destination else { return }
        let item = orderedWidgets.remove(at: index)
        orderedWidgets.insert(item, at: destination)
    }

    public mutating func setEnabled(_ enabled: Bool, for widget: MenuBarWidgetKind) {
        if enabled {
            enabledWidgets.insert(widget)
            if !orderedWidgets.contains(widget) {
                orderedWidgets.append(widget)
            }
        } else {
            enabledWidgets.remove(widget)
        }
    }

    public func encodedString() -> String? {
        guard let data = try? JSONEncoder().encode(self) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func decoded(from string: String?) -> MenuBarConfiguration {
        guard let string,
              let data = string.data(using: .utf8) else {
            return .default
        }
        // Handle older persisted configs that predate `showInlineStats` / `showBatteryPercentage`.
        struct LegacyConfig: Decodable {
            let orderedWidgets: [MenuBarWidgetKind]
            let enabledWidgets: Set<MenuBarWidgetKind>
            let format: MenuBarDisplayFormat
            let showDecimals: Bool
            let showInlineStats: Bool?
            let showBatteryPercentage: Bool?
        }
        guard let decoded = try? JSONDecoder().decode(LegacyConfig.self, from: data) else {
            return .default
        }
        var widgets = decoded.orderedWidgets
        for kind in MenuBarWidgetKind.allCases where !widgets.contains(kind) {
            widgets.append(kind)
        }
        return MenuBarConfiguration(
            orderedWidgets: widgets,
            enabledWidgets: decoded.enabledWidgets,
            format: decoded.format,
            showDecimals: decoded.showDecimals,
            showInlineStats: decoded.showInlineStats ?? (decoded.format != .iconOnly),
            showBatteryPercentage: decoded.showBatteryPercentage ?? true
        )
    }
}
