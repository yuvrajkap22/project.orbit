import SwiftUI
import Charts
import OrbitCore

/// Dual-theme live area/line sparkline powered by Swift Charts.
struct OrbitTrendChart: View {
    @Environment(\.colorScheme) private var scheme
    let title: String
    let seriesLabel: String
    let values: [(index: Int, value: Double)]
    let tint: Color
    var latestLabel: String? = nil
    var height: CGFloat = 112

    var body: some View {
        VStack(alignment: .leading, spacing: OrbitTheme.Spacing.compact) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(OrbitTypography.cardTitle)
                    .foregroundStyle(OrbitColors.primaryInk(scheme))
                Spacer()
            if let latestLabel {
                Text(latestLabel)
                    .font(OrbitTypography.monoValue)
                    .foregroundStyle(tint)
                    .monospacedDigit()
                    .frame(minWidth: 52, alignment: .trailing)
            }
            }

            if values.count < 2 {
                OrbitLoadingState(label: "Collecting baseline samples for \(seriesLabel.lowercased())…")
                    .frame(height: height, alignment: .center)
                    .frame(maxWidth: .infinity)
            } else {
                Chart(values, id: \.index) { point in
                    AreaMark(
                        x: .value("Sample", point.index),
                        y: .value(seriesLabel, point.value * 100)
                    )
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(
                        LinearGradient(
                            colors: [tint.opacity(scheme == .dark ? 0.30 : 0.22), tint.opacity(0.01)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )

                    LineMark(
                        x: .value("Sample", point.index),
                        y: .value(seriesLabel, point.value * 100)
                    )
                    .interpolationMethod(.catmullRom)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    .foregroundStyle(tint)
                }
                .chartYScale(domain: 0...100)
                .chartXAxis(.hidden)
                .chartYAxis {
                    AxisMarks(position: .leading, values: [0, 50, 100]) { value in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.75, dash: [3, 3]))
                            .foregroundStyle(OrbitColors.chartGrid(scheme))
                        AxisValueLabel {
                            if let pct = value.as(Int.self) {
                                Text("\(pct)%")
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                            }
                        }
                    }
                }
                .frame(height: height)
                .accessibilityLabel("\(title) chart")
                .accessibilityValue(latestLabel ?? OrbitFormat.percent(values.last?.value ?? 0))
            }
        }
    }
}

/// Precision circular utilization ring gauge adapting cleanly to Light and Dark appearances.
/// Updates immediately on each live poll tick (no redundant poll-bounce animation).
struct OrbitRingGauge: View {
    @Environment(\.colorScheme) private var scheme
    let value: Double
    let tint: Color
    var size: CGFloat = 58
    var lineWidth: CGFloat = 6.5

    private var clamped: Double {
        min(max(value.isFinite ? value : 0, 0), 1)
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(tint.opacity(scheme == .dark ? 0.16 : 0.13), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.02, clamped))
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct OrbitBarSegment: Identifiable {
    let id: String
    let label: String
    let value: Double
    let displayValue: String
    let color: Color
}

/// Stacked horizontal composition bar (e.g., Active / Wired / Compressed / Free memory).
struct OrbitSegmentedBar: View {
    @Environment(\.colorScheme) private var scheme
    let segments: [OrbitBarSegment]
    let total: Double
    var barHeight: CGFloat = 10

    var body: some View {
        VStack(alignment: .leading, spacing: OrbitTheme.Spacing.compact) {
            GeometryReader { proxy in
                let safeTotal = max(total, 1)
                HStack(spacing: 2) {
                    ForEach(segments) { segment in
                        let fraction = min(max(segment.value / safeTotal, 0), 1)
                        let width = proxy.size.width * fraction
                        if width > 1 {
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(segment.color)
                                .frame(width: width)
                        }
                    }
                }
                .clipShape(Capsule())
                .background(OrbitColors.subtleWell(scheme), in: Capsule())
            }
            .frame(height: barHeight)

            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 120), alignment: .leading)],
                alignment: .leading,
                spacing: 6
            ) {
                ForEach(segments) { segment in
                    HStack(spacing: OrbitTheme.Icon.labelGap) {
                        Circle()
                            .fill(segment.color)
                            .frame(width: 6.5, height: 6.5)
                        Text(segment.label)
                            .font(OrbitTypography.caption)
                            .foregroundStyle(OrbitColors.secondaryInk(scheme))
                            .lineLimit(1)
                        Text(segment.displayValue)
                            .font(OrbitTypography.captionMedium)
                            .foregroundStyle(OrbitColors.primaryInk(scheme))
                            .monospacedDigit()
                            .lineLimit(1)
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Sleek horizontal metric breakdown bar with monospaced numeric readout.
struct OrbitMetricBar: View {
    @Environment(\.colorScheme) private var scheme
    let label: String
    let value: Double
    let tint: Color

    private var clamped: Double {
        min(max(value.isFinite ? value : 0, 0), 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(label)
                    .font(OrbitTypography.subheadline)
                    .foregroundStyle(OrbitColors.secondaryInk(scheme))
                Spacer()
                Text(OrbitFormat.percent(clamped))
                    .font(OrbitTypography.monoValue)
                    .foregroundStyle(OrbitColors.primaryInk(scheme))
                    .monospacedDigit()
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(tint.opacity(scheme == .dark ? 0.16 : 0.12))
                    Capsule()
                        .fill(tint)
                        .frame(width: max(clamped > 0 ? 5 : 0, proxy.size.width * clamped))
                }
            }
            .frame(height: 5)
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(OrbitFormat.percent(clamped))
    }
}
