import SwiftUI
import AppKit

/// Original ORBIT geometric orbital mark — single source of truth across sidebar,
/// onboarding, menu bar, and installer artwork.
struct OrbitMark: View {
    enum Style {
        case fullColor
        case monochrome
        case appBadge
    }

    var size: CGFloat = 29
    var style: Style = .fullColor

    var body: some View {
        let scale = size / 29.0
        ZStack {
            if style == .appBadge {
                RoundedRectangle(cornerRadius: 6.5 * scale, style: .continuous)
                    .fill(OrbitColors.brandNavy)
                    .frame(width: size, height: size)
                    .overlay {
                        RoundedRectangle(cornerRadius: 6.5 * scale, style: .continuous)
                            .stroke(Color.white.opacity(0.10), lineWidth: 1)
                    }
            }

            let innerScale = style == .appBadge ? scale * 0.78 : scale

            Circle()
                .stroke(style == .monochrome ? Color.primary : OrbitColors.brandTeal, lineWidth: max(1.4, 2.5 * innerScale))
                .frame(width: 11 * innerScale, height: 11 * innerScale)

            Ellipse()
                .stroke(style == .monochrome ? Color.primary : OrbitColors.brandBlue, lineWidth: max(1.2, 2.0 * innerScale))
                .frame(width: 26 * innerScale, height: 12 * innerScale)
                .rotationEffect(.degrees(-28))

            Circle()
                .fill(style == .monochrome ? Color.primary : OrbitColors.brandAmber)
                .frame(width: max(3.0, 5.0 * innerScale), height: max(3.0, 5.0 * innerScale))
                .offset(x: 9.5 * innerScale, y: -5.5 * innerScale)
        }
        .frame(width: size, height: size)
        .accessibilityLabel("Orbit logo")
    }
}

/// Renders a crisp monochrome template `NSImage` for the macOS menu bar,
/// matching the ORBIT orbital geometry in both light and dark menu bars.
enum OrbitMenuBarIcon {
    static let templateImage: NSImage = {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { rect in
            let center = NSPoint(x: rect.midX, y: rect.midY)
            NSColor.black.set()

            let core = NSBezierPath(ovalIn: NSRect(x: center.x - 2.6, y: center.y - 2.6, width: 5.2, height: 5.2))
            core.lineWidth = 1.4
            core.stroke()

            let orbit = NSBezierPath(ovalIn: NSRect(x: center.x - 7.4, y: center.y - 3.6, width: 14.8, height: 7.2))
            var transform = AffineTransform(translationByX: center.x, byY: center.y)
            transform.rotate(byDegrees: 28)
            transform.translate(x: -center.x, y: -center.y)
            orbit.transform(using: transform)
            orbit.lineWidth = 1.35
            orbit.stroke()

            let satellite = NSBezierPath(ovalIn: NSRect(x: center.x + 3.6, y: center.y + 1.4, width: 2.9, height: 2.9))
            satellite.fill()
            return true
        }
        image.isTemplate = true
        return image
    }()
}

/// Rounded icon container used across cards, settings rows, and empty states.
/// Sized on integer proportions with crisp `.medium` SF Symbol weight for optical balance.
struct OrbitIconBadge: View {
    @Environment(\.colorScheme) private var scheme
    let systemName: String
    let tint: Color
    var size: CGFloat = 28

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.25, style: .continuous)
                .fill(tint.opacity(scheme == .dark ? 0.16 : 0.11))
                .overlay {
                    RoundedRectangle(cornerRadius: size * 0.25, style: .continuous)
                        .stroke(tint.opacity(scheme == .dark ? 0.24 : 0.16), lineWidth: 0.75)
                }
            Image(systemName: systemName)
                .font(.system(size: round(size * 0.46), weight: .medium))
                .foregroundStyle(tint)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Fixed-width inline SF Symbol slot guaranteeing crisp vertical alignment across rows and lists.
struct OrbitRowIcon: View {
    let systemName: String
    var tint: Color = .secondary
    var pointSize: CGFloat = 13.5
    var weight: Font.Weight = .medium
    var slotWidth: CGFloat = OrbitTheme.Icon.inlineSlot

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: pointSize, weight: weight))
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(tint)
            .frame(width: slotWidth, height: pointSize + 4, alignment: .center)
            .accessibilityHidden(true)
    }
}
