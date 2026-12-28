import Foundation
import CoreGraphics

public enum WindowSnapAction: String, CaseIterable, Codable, Identifiable, Sendable {
    case leftHalf = "Left Half"
    case rightHalf = "Right Half"
    case topHalf = "Top Half"
    case bottomHalf = "Bottom Half"
    case topLeft = "Top Left"
    case topRight = "Top Right"
    case bottomLeft = "Bottom Left"
    case bottomRight = "Bottom Right"
    case leftThird = "Left Third"
    case centerThird = "Center Third"
    case rightThird = "Right Third"
    case center = "Center"
    case maximize = "Maximize"

    public var id: String { rawValue }

    public var symbol: String {
        switch self {
        case .leftHalf: "rectangle.lefthalf.filled"
        case .rightHalf: "rectangle.righthalf.filled"
        case .topHalf: "rectangle.tophalf.filled"
        case .bottomHalf: "rectangle.bottomhalf.filled"
        case .topLeft: "rectangle.inset.topleft.filled"
        case .topRight: "rectangle.inset.topright.filled"
        case .bottomLeft: "rectangle.inset.bottomleft.filled"
        case .bottomRight: "rectangle.inset.bottomright.filled"
        case .leftThird: "rectangle.split.3x1"
        case .centerThird: "rectangle.center.inset.filled"
        case .rightThird: "rectangle.split.3x1"
        case .center: "rectangle.inset.filled"
        case .maximize: "arrow.up.left.and.arrow.down.right"
        }
    }

    /// Normalized rect `(x, y, width, height)` in `0...1` inside a display's `visibleFrame`,
    /// using top-left logical coordinates (`y = 0` is the top edge below the menu bar).
    public var normalizedRect: CGRect {
        switch self {
        case .leftHalf: CGRect(x: 0, y: 0, width: 0.5, height: 1)
        case .rightHalf: CGRect(x: 0.5, y: 0, width: 0.5, height: 1)
        case .topHalf: CGRect(x: 0, y: 0, width: 1, height: 0.5)
        case .bottomHalf: CGRect(x: 0, y: 0.5, width: 1, height: 0.5)
        case .topLeft: CGRect(x: 0, y: 0, width: 0.5, height: 0.5)
        case .topRight: CGRect(x: 0.5, y: 0, width: 0.5, height: 0.5)
        case .bottomLeft: CGRect(x: 0, y: 0.5, width: 0.5, height: 0.5)
        case .bottomRight: CGRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5)
        case .leftThird: CGRect(x: 0, y: 0, width: 1.0 / 3.0, height: 1)
        case .centerThird: CGRect(x: 1.0 / 3.0, y: 0, width: 1.0 / 3.0, height: 1)
        case .rightThird: CGRect(x: 2.0 / 3.0, y: 0, width: 1.0 / 3.0, height: 1)
        case .center: CGRect(x: 0.125, y: 0.1, width: 0.75, height: 0.8)
        case .maximize: CGRect(x: 0, y: 0, width: 1, height: 1)
        }
    }
}

public struct LayoutZone: Identifiable, Equatable, Codable, Sendable {
    public var id: UUID
    public var name: String
    /// Normalized coordinates (`0...1`) inside the screen's visible frame (top-left origin).
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(id: UUID = UUID(), name: String, x: Double, y: Double, width: Double, height: Double) {
        self.id = id
        self.name = name
        self.x = min(max(x, 0), 0.95)
        self.y = min(max(y, 0), 0.95)
        self.width = min(max(width, 0.05), 1.0 - self.x)
        self.height = min(max(height, 0.05), 1.0 - self.y)
    }

    public var normalizedRect: CGRect {
        CGRect(x: x, y: y, width: width, height: height)
    }
}

public struct WindowLayoutPreset: Identifiable, Equatable, Codable, Sendable {
    public var id: UUID
    public var name: String
    public var zones: [LayoutZone]
    public var isBuiltIn: Bool

    public init(id: UUID = UUID(), name: String, zones: [LayoutZone], isBuiltIn: Bool = false) {
        self.id = id
        self.name = name
        self.zones = zones
        self.isBuiltIn = isBuiltIn
    }

    public static let builtInPresets: [WindowLayoutPreset] = [
        WindowLayoutPreset(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
            name: "Two-Column",
            zones: [
                LayoutZone(name: "Left", x: 0, y: 0, width: 0.5, height: 1),
                LayoutZone(name: "Right", x: 0.5, y: 0, width: 0.5, height: 1)
            ],
            isBuiltIn: true
        ),
        WindowLayoutPreset(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!,
            name: "Three-Column",
            zones: [
                LayoutZone(name: "Left", x: 0, y: 0, width: 1.0 / 3.0, height: 1),
                LayoutZone(name: "Center", x: 1.0 / 3.0, y: 0, width: 1.0 / 3.0, height: 1),
                LayoutZone(name: "Right", x: 2.0 / 3.0, y: 0, width: 1.0 / 3.0, height: 1)
            ],
            isBuiltIn: true
        ),
        WindowLayoutPreset(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000003")!,
            name: "Four-Quadrant",
            zones: [
                LayoutZone(name: "Top Left", x: 0, y: 0, width: 0.5, height: 0.5),
                LayoutZone(name: "Top Right", x: 0.5, y: 0, width: 0.5, height: 0.5),
                LayoutZone(name: "Bottom Left", x: 0, y: 0.5, width: 0.5, height: 0.5),
                LayoutZone(name: "Bottom Right", x: 0.5, y: 0.5, width: 0.5, height: 0.5)
            ],
            isBuiltIn: true
        ),
        WindowLayoutPreset(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000004")!,
            name: "Main + Sidebar",
            zones: [
                LayoutZone(name: "Main", x: 0, y: 0, width: 0.68, height: 1),
                LayoutZone(name: "Sidebar", x: 0.68, y: 0, width: 0.32, height: 1)
            ],
            isBuiltIn: true
        )
    ]
}

public struct WindowManagementConfiguration: Equatable, Codable, Sendable {
    public var enabled: Bool
    public var windowGapPoints: Double
    public var customLayouts: [WindowLayoutPreset]

    public static let `default` = WindowManagementConfiguration(
        enabled: true,
        windowGapPoints: 8,
        customLayouts: []
    )

    public init(enabled: Bool = true, windowGapPoints: Double = 8, customLayouts: [WindowLayoutPreset] = []) {
        self.enabled = enabled
        self.windowGapPoints = min(max(windowGapPoints, 0), 24)
        self.customLayouts = customLayouts
    }

    public var allLayouts: [WindowLayoutPreset] {
        WindowLayoutPreset.builtInPresets + customLayouts
    }

    public mutating func addCustomLayout(name: String, zones: [LayoutZone]) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !zones.isEmpty else { return }
        customLayouts.append(WindowLayoutPreset(name: trimmed, zones: zones, isBuiltIn: false))
    }

    public mutating func renameCustomLayout(id: UUID, newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let idx = customLayouts.firstIndex(where: { $0.id == id }) else { return }
        customLayouts[idx].name = trimmed
    }

    public mutating func deleteCustomLayout(id: UUID) {
        customLayouts.removeAll { $0.id == id }
    }

    public func encodedString() -> String? {
        guard let data = try? JSONEncoder().encode(self) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func decoded(from string: String?) -> WindowManagementConfiguration {
        guard let string,
              let data = string.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(WindowManagementConfiguration.self, from: data) else {
            return .default
        }
        return decoded
    }
}

public enum WindowSnapMath {
    /// Computes an AppKit-coordinate (`visibleFrame`, bottom-left origin) target frame for a normalized top-left rect,
    /// applying an inner/outer gap while staying strictly inside `visibleFrame`.
    public static func frame(
        normalizedTopLeft rect: CGRect,
        in visibleFrame: CGRect,
        gap: CGFloat
    ) -> CGRect {
        let clampedGap = max(0, min(gap, 32))
        let rx = max(0, min(rect.origin.x, 1))
        let ry = max(0, min(rect.origin.y, 1))
        let rw = max(0.05, min(rect.size.width, 1 - rx))
        let rh = max(0.05, min(rect.size.height, 1 - ry))

        let rawX = visibleFrame.origin.x + visibleFrame.width * rx
        let rawTopY = visibleFrame.origin.y + visibleFrame.height * (1 - ry)
        let rawW = visibleFrame.width * rw
        let rawH = visibleFrame.height * rh

        let halfGap = clampedGap / 2.0
        let leftPad = rx <= 0.001 ? clampedGap : halfGap
        let rightPad = (rx + rw) >= 0.999 ? clampedGap : halfGap
        let topPad = ry <= 0.001 ? clampedGap : halfGap
        let bottomPad = (ry + rh) >= 0.999 ? clampedGap : halfGap

        let finalX = rawX + leftPad
        let finalW = max(80, rawW - leftPad - rightPad)
        let finalH = max(60, rawH - topPad - bottomPad)
        let finalY = (rawTopY - topPad) - finalH

        return CGRect(x: finalX.rounded(), y: finalY.rounded(), width: finalW.rounded(), height: finalH.rounded())
    }

    public static func frame(for action: WindowSnapAction, in visibleFrame: CGRect, gap: CGFloat) -> CGRect {
        frame(normalizedTopLeft: action.normalizedRect, in: visibleFrame, gap: gap)
    }

    public static func frame(for zone: LayoutZone, in visibleFrame: CGRect, gap: CGFloat) -> CGRect {
        frame(normalizedTopLeft: zone.normalizedRect, in: visibleFrame, gap: gap)
    }

    /// Converts an AppKit bottom-left screen rect into macOS Accessibility (`AXUIElement`) top-left coordinates.
    public static func appKitToAX(rect: CGRect, primaryScreenHeight: CGFloat) -> CGRect {
        let axY = primaryScreenHeight - (rect.origin.y + rect.size.height)
        return CGRect(x: rect.origin.x.rounded(), y: axY.rounded(), width: rect.size.width.rounded(), height: rect.size.height.rounded())
    }
}
