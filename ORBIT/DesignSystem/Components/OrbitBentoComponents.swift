import SwiftUI

/// Obsidian bento card container with ultra-crisp hairline stroke and subtle hover elevation.
struct BentoCard<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    var padding: CGFloat = 18
    var cornerRadius: CGFloat = OrbitTheme.Radius.medium
    var isInteractive: Bool = false
    var isHovered: Bool = false
    var borderTint: Color? = nil
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(padding)
            .background(
                (isInteractive && isHovered) ? OrbitColors.elevatedCardSurface(scheme) : OrbitColors.cardSurface(scheme),
                in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(
                        borderTint ?? ((isInteractive && isHovered) ? OrbitColors.strongHairline(scheme) : OrbitColors.hairline(scheme)),
                        lineWidth: isHovered ? 1.0 : 0.75
                    )
            }
            .shadow(
                color: OrbitTheme.Shadow.cardColor(scheme, reducedTransparency: reduceTransparency),
                radius: OrbitTheme.Shadow.cardRadius(scheme),
                y: OrbitTheme.Shadow.cardYOffset(scheme)
            )
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

/// Crisp status dot + label matching the reference's `● Optimal` / `● Connected` indicator pattern.
struct BentoStatusDot: View {
    let label: String
    let color: Color
    var subtitle: String? = nil

    var body: some View {
        HStack(alignment: subtitle == nil ? .center : .top, spacing: 7) {
            Circle()
                .fill(color)
                .frame(width: 6.5, height: 6.5)
                .padding(.top, subtitle == nil ? 0 : 4)
            VStack(alignment: .leading, spacing: 1.5) {
                Text(label)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.primary.opacity(0.92))
                    .lineLimit(1)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
    }
}

/// Luminous circular utilization gauge with centered tabular readout (real percentage or `N/A`).
struct BentoRingGauge: View {
    @Environment(\.colorScheme) private var scheme
    let value: Double
    let valueText: String
    let caption: String
    let tint: Color
    var size: CGFloat = 72
    var lineWidth: CGFloat = 5.5
    var isMuted: Bool = false

    private var clamped: Double {
        min(max(value.isFinite ? value : 0, 0), 1)
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(
                    isMuted ? OrbitColors.hairline(scheme) : Color.primary.opacity(scheme == .dark ? 0.11 : 0.09),
                    lineWidth: lineWidth
                )
            if !isMuted && clamped > 0 {
                Circle()
                    .trim(from: 0, to: max(0.03, clamped))
                    .stroke(
                        AngularGradient(
                            colors: [tint.opacity(0.65), tint],
                            center: .center,
                            startAngle: .degrees(-90),
                            endAngle: .degrees(-90 + 360 * clamped)
                        ),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
            }
            VStack(spacing: 1) {
                Text(valueText)
                    .font(.system(size: size >= 70 ? 15 : 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(isMuted ? .tertiary : .primary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(caption)
                    .font(.system(size: 8.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(lineWidth + 4)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Clean bottom utilization bar matching the reference (`Utilization` left, `87%` right, razor track).
struct BentoUtilizationBar: View {
    @Environment(\.colorScheme) private var scheme
    let label: String
    let valueText: String
    let progress: Double
    var tint: Color? = nil

    private var clamped: Double {
        min(max(progress.isFinite ? progress : 0, 0), 1)
    }

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Text(label)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(valueText)
                    .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.primary.opacity(0.92))
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.primary.opacity(scheme == .dark ? 0.10 : 0.08))
                    Capsule()
                        .fill(tint ?? OrbitColors.primaryInk(scheme).opacity(scheme == .dark ? 0.90 : 0.80))
                        .frame(width: max(clamped > 0 ? 4 : 0, proxy.size.width * clamped))
                }
            }
            .frame(height: 3.5)
        }
    }
}

/// Compact pill button with trailing chevron (`System Monitor ›`, `Open Switcher ›`).
struct BentoActionButton: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let title: String
    var fullWidth: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if fullWidth { Spacer(minLength: 0) }
                Text(title)
                    .font(.system(size: 11.5, weight: .medium))
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .bold))
                if fullWidth { Spacer(minLength: 0) }
            }
            .foregroundStyle(OrbitColors.primaryInk(scheme))
            .padding(.horizontal, 12)
            .padding(.vertical, 6.5)
            .background(
                scheme == .dark ? Color.white.opacity(0.065) : Color.black.opacity(0.045),
                in: RoundedRectangle(cornerRadius: OrbitTheme.Radius.button, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: OrbitTheme.Radius.button, style: .continuous)
                    .stroke(OrbitColors.hairline(scheme), lineWidth: 0.75)
            }
            .contentShape(RoundedRectangle(cornerRadius: OrbitTheme.Radius.button, style: .continuous))
        }
        .buttonStyle(BentoPressStyle(reduceMotion: reduceMotion))
    }
}

struct BentoPressStyle: ButtonStyle {
    let reduceMotion: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect((configuration.isPressed && !reduceMotion) ? 0.98 : 1.0)
            .opacity(configuration.isPressed ? 0.88 : 1.0)
            .animation(reduceMotion ? nil : OrbitTheme.Motion.quick, value: configuration.isPressed)
    }
}

/// Subtle geometric wireframe backdrop inspired by the reference's twisted-mesh textures,
/// rendered in ORBIT's own orbital aesthetic via lightweight SwiftUI `Canvas`.
struct OrbitWireframeBackdrop: View {
    enum Pattern {
        case spiral
        case waveDots
        case orbitalArcs
    }

    @Environment(\.colorScheme) private var scheme
    let pattern: Pattern
    var tint: Color? = nil

    var body: some View {
        let baseTint = tint ?? OrbitColors.violet(scheme)
        let baseAlpha = scheme == .dark ? 0.14 : 0.08
        Canvas { context, size in
            switch pattern {
            case .spiral:
                let center = CGPoint(x: size.width * 0.68, y: size.height * 0.44)
                let baseSize = min(size.width, size.height) * 0.56
                for i in 0..<18 {
                    let t = Double(i) / 18.0
                    let side = baseSize * (0.42 + t * 0.72)
                    let angle = Angle.degrees(t * 58.0 - 14.0)
                    var path = Path()
                    let rect = CGRect(x: -side / 2, y: -side / 2, width: side, height: side)
                    path.addRoundedRect(in: rect, cornerSize: CGSize(width: 6, height: 6))
                    var transform = CGAffineTransform(translationX: center.x, y: center.y)
                    transform = transform.rotated(by: CGFloat(angle.radians))
                    context.stroke(
                        path.applying(transform),
                        with: .color(baseTint.opacity(baseAlpha * (1.0 - t * 0.55))),
                        lineWidth: 0.7
                    )
                }

            case .waveDots:
                let cols = 28
                let rows = 14
                let stepX = size.width / CGFloat(cols)
                let stepY = size.height / CGFloat(rows)
                for c in 0...cols {
                    for r in 0...rows {
                        let nx = Double(c) / Double(cols)
                        let ny = Double(r) / Double(rows)
                        let wave = sin(nx * .pi * 2.4 + ny * 1.4) * 9.0
                        let px = CGFloat(c) * stepX + size.width * 0.18
                        let py = CGFloat(r) * stepY + CGFloat(wave) + size.height * 0.18
                        let dist = abs(ny - (0.55 + sin(nx * 3.0) * 0.18))
                        if dist < 0.36 {
                            let alpha = baseAlpha * 1.35 * (1.0 - dist / 0.36) * nx
                            let dot = CGRect(x: px - 1, y: py - 1, width: 2, height: 2)
                            context.fill(Path(ellipseIn: dot), with: .color(baseTint.opacity(max(0, alpha))))
                        }
                    }
                }

            case .orbitalArcs:
                let center = CGPoint(x: size.width * 0.80, y: size.height * 0.36)
                for i in 0..<10 {
                    let t = Double(i) / 10.0
                    let rx = size.width * (0.28 + t * 0.38)
                    let ry = size.height * (0.24 + t * 0.42)
                    let rect = CGRect(x: -rx, y: -ry, width: rx * 2, height: ry * 2)
                    var transform = CGAffineTransform(translationX: center.x, y: center.y)
                    transform = transform.rotated(by: CGFloat(-0.42 + t * 0.18))
                    context.stroke(
                        Path(ellipseIn: rect).applying(transform),
                        with: .color(baseTint.opacity(baseAlpha * (1.0 - t * 0.65))),
                        lineWidth: 0.75
                    )
                }
            }
        }
        .allowsHitTesting(false)
    }
}
