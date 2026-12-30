import SwiftUI
import Charts
import OrbitCore

/// Shared chart point carrying real timestamp, segment ID (breaks lines across gaps),
/// average value, and optional bucket/rollup peak.
struct OrbitChartPoint: Identifiable {
    let id: Int
    let timestamp: Date?
    let segment: Int
    let value: Double
    let peak: Double?

    init(id: Int, timestamp: Date? = nil, segment: Int = 0, value: Double, peak: Double? = nil) {
        self.id = id
        self.timestamp = timestamp
        self.segment = segment
        self.value = value
        self.peak = peak
    }

    /// Assigns monotonically increasing `segment` IDs whenever consecutive timestamps are separated
    /// by more than `gapThreshold`, so Swift Charts leaves honest visual gaps across sleep/quit periods.
    static func withGapSegments(_ rawPoints: [OrbitChartPoint], gapThresholdSeconds: TimeInterval? = nil) -> [OrbitChartPoint] {
        guard rawPoints.count >= 2 else { return rawPoints }
        let timed = rawPoints.compactMap(\.timestamp)
        guard timed.count >= 2 else { return rawPoints }

        let threshold: TimeInterval = {
            if let gapThresholdSeconds { return gapThresholdSeconds }
            var deltas: [TimeInterval] = []
            deltas.reserveCapacity(timed.count - 1)
            for i in 1..<timed.count {
                let d = timed[i].timeIntervalSince(timed[i - 1])
                if d > 0 { deltas.append(d) }
            }
            guard !deltas.isEmpty else { return 120 }
            let sorted = deltas.sorted()
            let median = sorted[sorted.count / 2]
            return max(15, median * 3.0)
        }()

        var segment = 0
        var prevTS: Date?
        return rawPoints.map { pt in
            if let ts = pt.timestamp, let prev = prevTS, ts.timeIntervalSince(prev) > threshold {
                segment += 1
            }
            if let ts = pt.timestamp { prevTS = ts }
            return OrbitChartPoint(id: pt.id, timestamp: pt.timestamp, segment: segment, value: pt.value, peak: pt.peak)
        }
    }
}

/// Dual-theme live area/line sparkline powered by Swift Charts.
/// Plots by real timestamp when available, splits segments across gaps, uses `.monotone`
/// interpolation (zero overshoot), and renders peak bands/dashed lines whenever peak > avg.
struct OrbitTrendChart: View {
    @Environment(\.colorScheme) private var scheme
    let title: String
    let seriesLabel: String
    let points: [OrbitChartPoint]
    let tint: Color
    var latestLabel: String? = nil
    var height: CGFloat = 112

    init(
        title: String,
        seriesLabel: String,
        values: [(index: Int, value: Double)],
        tint: Color,
        latestLabel: String? = nil,
        height: CGFloat = 112
    ) {
        self.title = title
        self.seriesLabel = seriesLabel
        self.points = values.map { OrbitChartPoint(id: $0.index, value: $0.value) }
        self.tint = tint
        self.latestLabel = latestLabel
        self.height = height
    }

    init(
        title: String,
        seriesLabel: String,
        points: [OrbitChartPoint],
        tint: Color,
        latestLabel: String? = nil,
        height: CGFloat = 112
    ) {
        self.title = title
        self.seriesLabel = seriesLabel
        self.points = OrbitChartPoint.withGapSegments(points)
        self.tint = tint
        self.latestLabel = latestLabel
        self.height = height
    }

    private var hasPeakBand: Bool {
        points.contains { ($0.peak ?? 0) > $0.value + 0.005 }
    }

    private var usesDates: Bool {
        points.compactMap(\.timestamp).count == points.count && points.count >= 2
    }

    var body: some View {
        VStack(alignment: .leading, spacing: OrbitTheme.Spacing.compact) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(OrbitTypography.cardTitle)
                    .foregroundStyle(OrbitColors.primaryInk(scheme))
                if hasPeakBand {
                    Text("Solid: avg · Shaded: peak")
                        .font(OrbitTypography.caption)
                        .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                }
                Spacer()
                if let latestLabel {
                    Text(latestLabel)
                        .font(OrbitTypography.mono)
                        .foregroundStyle(tint)
                        .monospacedDigit()
                        .frame(minWidth: 52, alignment: .trailing)
                }
            }

            if points.count < 2 {
                OrbitLoadingState(label: "Collecting baseline samples for \(seriesLabel.lowercased())…")
                    .frame(height: height, alignment: .center)
                    .frame(maxWidth: .infinity)
            } else {
                Chart(points) { point in
                    let xDate = point.timestamp ?? Date(timeIntervalSince1970: Double(point.id))
                    if let peak = point.peak, peak > point.value {
                        AreaMark(
                            x: .value("Time", xDate),
                            yStart: .value("Avg", point.value * 100),
                            yEnd: .value("Peak", peak * 100),
                            series: .value("Series", "PeakBand-\(point.segment)")
                        )
                        .interpolationMethod(.monotone)
                        .foregroundStyle(tint.opacity(scheme == .dark ? 0.22 : 0.16))

                        LineMark(
                            x: .value("Time", xDate),
                            y: .value("Peak", peak * 100),
                            series: .value("Series", "Peak-\(point.segment)")
                        )
                        .interpolationMethod(.monotone)
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                        .foregroundStyle(tint.opacity(0.65))
                    }

                    AreaMark(
                        x: .value("Time", xDate),
                        y: .value(seriesLabel, point.value * 100),
                        series: .value("Series", "Area-\(point.segment)")
                    )
                    .interpolationMethod(.monotone)
                    .foregroundStyle(
                        LinearGradient(
                            colors: [tint.opacity(scheme == .dark ? 0.28 : 0.20), tint.opacity(0.01)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )

                    LineMark(
                        x: .value("Time", xDate),
                        y: .value(seriesLabel, point.value * 100),
                        series: .value("Series", "Average-\(point.segment)")
                    )
                    .interpolationMethod(.monotone)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    .foregroundStyle(tint)
                }
                .chartYScale(domain: 0...100)
                .chartXAxis {
                    if usesDates {
                        AxisMarks(values: .automatic(desiredCount: 4)) { value in
                            AxisValueLabel {
                                if let ts = value.as(Date.self) {
                                    Text(ts, format: .dateTime.hour().minute())
                                        .font(OrbitTypography.caption)
                                        .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                                        .monospacedDigit()
                                }
                            }
                        }
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading, values: [0, 50, 100]) { value in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                            .foregroundStyle(OrbitColors.chartGrid(scheme))
                        AxisValueLabel {
                            if let pct = value.as(Int.self) {
                                Text("\(pct)%")
                                    .font(OrbitTypography.caption)
                                    .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                                    .monospacedDigit()
                            }
                        }
                    }
                }
                .frame(height: height)
                .accessibilityLabel("\(title) chart")
                .accessibilityValue(latestLabel ?? OrbitFormat.percent(points.last?.value ?? 0))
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
