import SwiftUI
import Charts
import OrbitCore

struct NetworkView: View {
    @EnvironmentObject private var model: OrbitAppModel
    @Environment(\.colorScheme) private var scheme

    private var net: NetworkReading { model.snapshot.network }

    private var downPoints: [OrbitChartPoint] {
        let raw = Array(model.storedHistory.enumerated()).compactMap { idx, sample -> OrbitChartPoint? in
            guard let bps = sample.networkDownBps else { return nil }
            return OrbitChartPoint(id: idx, timestamp: sample.timestamp, value: bps, peak: sample.networkDownPeakBps)
        }
        return OrbitChartPoint.withGapSegments(raw)
    }

    private var upPoints: [OrbitChartPoint] {
        let raw = Array(model.storedHistory.enumerated()).compactMap { idx, sample -> OrbitChartPoint? in
            guard let bps = sample.networkUpBps else { return nil }
            return OrbitChartPoint(id: idx, timestamp: sample.timestamp, value: bps, peak: sample.networkUpPeakBps)
        }
        return OrbitChartPoint.withGapSegments(raw)
    }

    private var hasNetworkPeaks: Bool {
        downPoints.contains { ($0.peak ?? 0) > $0.value * 1.05 }
            || upPoints.contains { ($0.peak ?? 0) > $0.value * 1.05 }
    }

    var body: some View {
        let sessionPeakDown = max(
            net.downloadBytesPerSecond,
            model.storedHistory.compactMap { $0.networkDownPeakBps ?? $0.networkDownBps }.max() ?? 0
        )
        let sessionPeakUp = max(
            net.uploadBytesPerSecond,
            model.storedHistory.compactMap { $0.networkUpPeakBps ?? $0.networkUpBps }.max() ?? 0
        )

        return ScrollView {
            VStack(alignment: .leading, spacing: OrbitTheme.Spacing.comfortable) {
                OrbitPageHeader(
                    title: "Network",
                    subtitle: "\(net.primaryKind.rawValue) · \(net.primaryInterface ?? "No active interface") · local collection only"
                ) {
                    OrbitPill(
                        title: net.connectionState.rawValue,
                        tint: net.connectionState == .connected ? OrbitColors.accent(scheme) : OrbitColors.warning(scheme),
                        systemImage: net.connectionState == .connected ? "checkmark.circle.fill" : "wifi.slash"
                    )
                }

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 4), spacing: 12) {
                    MetricCard(
                        title: "Download",
                        value: net.isWarm ? OrbitFormat.byteRate(net.downloadBytesPerSecond) : "Sampling…",
                        detail: sessionPeakDown > 0 ? "\(model.selectedHistoryRange.displayName) peak \(OrbitFormat.compactRate(sessionPeakDown))/s" : "Current inbound rate",
                        icon: "arrow.down.circle.fill",
                        tint: OrbitColors.download(scheme),
                        progress: sessionPeakDown > 0 ? min(net.downloadBytesPerSecond / sessionPeakDown, 1) : 0
                    )
                    MetricCard(
                        title: "Upload",
                        value: net.isWarm ? OrbitFormat.byteRate(net.uploadBytesPerSecond) : "Sampling…",
                        detail: sessionPeakUp > 0 ? "\(model.selectedHistoryRange.displayName) peak \(OrbitFormat.compactRate(sessionPeakUp))/s" : "Current outbound rate",
                        icon: "arrow.up.circle.fill",
                        tint: OrbitColors.upload(scheme),
                        progress: sessionPeakUp > 0 ? min(net.uploadBytesPerSecond / sessionPeakUp, 1) : 0
                    )
                    MetricCard(
                        title: "Session Rx",
                        value: OrbitFormat.diskBytes(net.sessionDownloadedBytes),
                        detail: "Downloaded since launch",
                        icon: "tray.and.arrow.down.fill",
                        tint: OrbitColors.download(scheme),
                        progress: nil
                    )
                    MetricCard(
                        title: "Session Tx",
                        value: OrbitFormat.diskBytes(net.sessionUploadedBytes),
                        detail: "Uploaded since launch",
                        icon: "tray.and.arrow.up.fill",
                        tint: OrbitColors.upload(scheme),
                        progress: nil
                    )
                }

                // Dual-series throughput chart from SQLite history
                OrbitCard {
                    VStack(alignment: .leading, spacing: OrbitTheme.Spacing.standard) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Throughput history")
                                    .font(OrbitTypography.sectionTitle)
                                    .foregroundStyle(OrbitColors.primaryInk(scheme))
                                Text("Recorded alongside CPU and memory in local SQLite storage")
                                    .font(OrbitTypography.caption)
                                    .foregroundStyle(OrbitColors.secondaryInk(scheme))
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 4) {
                                HStack(spacing: 4) {
                                    ForEach(HistoryRange.allCases) { range in
                                        let supported = range.isSupported(by: model.historyRetention)
                                        let selected = model.selectedHistoryRange == range
                                        Button {
                                            guard supported else { return }
                                            model.selectedHistoryRange = range
                                            model.reloadStoredHistory()
                                        } label: {
                                            Text(range.displayName)
                                                .font(OrbitTypography.caption)
                                                .fontWeight(selected ? .semibold : .medium)
                                                .foregroundStyle(
                                                    !supported
                                                        ? OrbitColors.tertiaryInk(scheme)
                                                        : (selected ? OrbitColors.onInkPill(scheme) : OrbitColors.secondaryInk(scheme))
                                                )
                                                .padding(.horizontal, 10)
                                                .padding(.vertical, 5)
                                                .background(
                                                    selected && supported ? OrbitColors.inkPill(scheme) : .clear,
                                                    in: Capsule()
                                                )
                                        }
                                        .buttonStyle(.plain)
                                        .disabled(!supported)
                                        .help(supported ? "Show \(range.displayName) history" : "Requires \(range.displayName) retention in Settings → Monitoring")
                                    }
                                }
                                .padding(3)
                                .background(OrbitColors.subtleWell(scheme), in: Capsule())
                                .overlay {
                                    Capsule().strokeBorder(OrbitColors.hairline(scheme), lineWidth: 1)
                                }
                                if HistoryRange.allCases.contains(where: { !$0.isSupported(by: model.historyRetention) }) {
                                    Text("Ranges beyond \(model.historyRetention.rawValue) require longer retention in Settings → Monitoring.")
                                        .font(OrbitTypography.caption)
                                        .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                                }
                            }
                        }

                        if downPoints.count < 2 {
                            OrbitLoadingState(label: "Collecting baseline network throughput samples…")
                                .frame(height: 150, alignment: .center)
                                .frame(maxWidth: .infinity)
                        } else {
                            Chart {
                                ForEach(downPoints) { pt in
                                    let xDate = pt.timestamp ?? Date(timeIntervalSince1970: Double(pt.id))
                                    if let peak = pt.peak, peak > pt.value {
                                        AreaMark(
                                            x: .value("Time", xDate),
                                            yStart: .value("Down Avg", pt.value),
                                            yEnd: .value("Down Peak", peak),
                                            series: .value("Direction", "DownPeakBand-\(pt.segment)")
                                        )
                                        .interpolationMethod(.monotone)
                                        .foregroundStyle(OrbitColors.download(scheme).opacity(0.16))
                                        LineMark(
                                            x: .value("Time", xDate),
                                            y: .value("Down Peak", peak),
                                            series: .value("Direction", "DownloadPeak-\(pt.segment)")
                                        )
                                        .interpolationMethod(.monotone)
                                        .foregroundStyle(OrbitColors.download(scheme).opacity(0.65))
                                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                                    }
                                    AreaMark(
                                        x: .value("Time", xDate),
                                        y: .value("Rate", pt.value),
                                        series: .value("Direction", "DownloadArea-\(pt.segment)")
                                    )
                                    .interpolationMethod(.monotone)
                                    .foregroundStyle(OrbitColors.download(scheme).opacity(0.14))
                                    LineMark(
                                        x: .value("Time", xDate),
                                        y: .value("Rate", pt.value),
                                        series: .value("Direction", "Download-\(pt.segment)")
                                    )
                                    .interpolationMethod(.monotone)
                                    .foregroundStyle(OrbitColors.download(scheme))
                                    .lineStyle(StrokeStyle(lineWidth: 2))
                                }

                                ForEach(upPoints) { pt in
                                    let xDate = pt.timestamp ?? Date(timeIntervalSince1970: Double(pt.id))
                                    if let peak = pt.peak, peak > pt.value {
                                        LineMark(
                                            x: .value("Time", xDate),
                                            y: .value("Up Peak", peak),
                                            series: .value("Direction", "UploadPeak-\(pt.segment)")
                                        )
                                        .interpolationMethod(.monotone)
                                        .foregroundStyle(OrbitColors.upload(scheme).opacity(0.60))
                                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                                    }
                                    LineMark(
                                        x: .value("Time", xDate),
                                        y: .value("Rate", pt.value),
                                        series: .value("Direction", "Upload-\(pt.segment)")
                                    )
                                    .interpolationMethod(.monotone)
                                    .foregroundStyle(OrbitColors.upload(scheme))
                                    .lineStyle(StrokeStyle(lineWidth: 2))
                                }
                            }
                            .chartXAxis {
                                AxisMarks(values: .automatic(desiredCount: 4)) { val in
                                    AxisValueLabel {
                                        if let ts = val.as(Date.self) {
                                            if model.selectedHistoryRange == .sevenDays {
                                                Text(ts, format: .dateTime.month(.abbreviated).day())
                                                    .font(OrbitTypography.caption)
                                                    .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                                            } else {
                                                Text(ts, format: .dateTime.hour().minute())
                                                    .font(OrbitTypography.caption)
                                                    .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                                            }
                                        }
                                    }
                                }
                            }
                            .chartYAxis {
                                AxisMarks(position: .leading) { val in
                                    AxisGridLine(stroke: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                                        .foregroundStyle(OrbitColors.chartGrid(scheme))
                                    AxisValueLabel {
                                        if let bps = val.as(Double.self) {
                                            Text("\(OrbitFormat.compactRate(bps))/s")
                                                .font(OrbitTypography.caption)
                                                .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                                                .monospacedDigit()
                                        }
                                    }
                                }
                            }
                            .frame(height: 160)

                            HStack(spacing: 16) {
                                legendDot("Download", OrbitColors.download(scheme))
                                legendDot("Upload", OrbitColors.upload(scheme))
                                if hasNetworkPeaks {
                                    Text("Solid: avg · Dashed/shaded: peak")
                                        .font(OrbitTypography.caption)
                                        .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                                }
                                Spacer()
                            }
                        }
                    }
                }

                // Active & detected interfaces
                OrbitGroupedSection("Network Interfaces") {
                    if net.interfaces.isEmpty {
                        OrbitEmptyState(
                            symbol: "network.slash",
                            title: "No interfaces discovered yet",
                            message: "Network interfaces are sampled via public getifaddrs() on each tick."
                        )
                        .padding(16)
                    } else {
                        ForEach(Array(net.interfaces.prefix(12).enumerated()), id: \.element.id) { index, iface in
                            if index > 0 { OrbitRowDivider() }
                            HStack(spacing: 12) {
                                Circle()
                                    .fill(iface.isUp && iface.isRunning ? OrbitColors.accent(scheme) : OrbitColors.tertiaryInk(scheme))
                                    .frame(width: 7, height: 7)
                                VStack(alignment: .leading, spacing: 1) {
                                    HStack(spacing: 6) {
                                        Text(iface.name)
                                            .font(OrbitTypography.bodyMedium)
                                            .foregroundStyle(OrbitColors.primaryInk(scheme))
                                            .lineLimit(1)
                                        if iface.isPrimary {
                                            OrbitPill(title: "Primary", tint: OrbitColors.controlAccent)
                                        }
                                    }
                                    Text(iface.ipv4Address ?? iface.kind.rawValue)
                                        .font(OrbitTypography.caption)
                                        .foregroundStyle(OrbitColors.secondaryInk(scheme))
                                        .lineLimit(1)
                                        .monospacedDigit()
                                }
                                Spacer(minLength: 8)
                                Text("↓ \(OrbitFormat.compactRate(iface.downloadBytesPerSecond))/s")
                                    .font(OrbitTypography.monoValue)
                                    .foregroundStyle(OrbitColors.accent(scheme))
                                    .monospacedDigit()
                                    .frame(width: 82, alignment: .trailing)
                                Text("↑ \(OrbitFormat.compactRate(iface.uploadBytesPerSecond))/s")
                                    .font(OrbitTypography.monoValue)
                                    .foregroundStyle(OrbitColors.signal(scheme))
                                    .monospacedDigit()
                                    .frame(width: 82, alignment: .trailing)
                                Text("\(OrbitFormat.diskBytes(iface.totalReceivedBytes)) / \(OrbitFormat.diskBytes(iface.totalSentBytes))")
                                    .font(OrbitTypography.caption)
                                    .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                                    .monospacedDigit()
                                    .lineLimit(1)
                                    .frame(width: 132, alignment: .trailing)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                        }
                    }
                }
            }
            .padding(OrbitTheme.Spacing.page)
        }
    }

    private func legendDot(_ title: String, _ color: Color) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(title).font(OrbitTypography.caption).foregroundStyle(OrbitColors.secondaryInk(scheme))
        }
    }
}
