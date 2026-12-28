import SwiftUI
import Charts
import OrbitCore

struct NetworkView: View {
    @EnvironmentObject private var model: OrbitAppModel
    @Environment(\.colorScheme) private var scheme

    private var net: NetworkReading { model.snapshot.network }

    private var downPoints: [(index: Int, value: Double)] {
        Array(model.storedHistory.enumerated()).compactMap { idx, sample in
            guard let bps = sample.networkDownBps else { return nil }
            return (idx, bps)
        }
    }

    private var upPoints: [(index: Int, value: Double)] {
        Array(model.storedHistory.enumerated()).compactMap { idx, sample in
            guard let bps = sample.networkUpBps else { return nil }
            return (idx, bps)
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: OrbitTheme.Spacing.comfortable) {
                HStack(alignment: .center) {
                    OrbitSectionHeader(
                        title: "Network",
                        detail: "\(net.primaryKind.rawValue) · \(net.primaryInterface ?? "No active interface") · local collection only"
                    )
                    Spacer()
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
                        detail: "Current inbound rate",
                        icon: "arrow.down.circle.fill",
                        tint: OrbitColors.accent(scheme),
                        progress: min(net.downloadBytesPerSecond / 10_000_000.0, 1)
                    )
                    MetricCard(
                        title: "Upload",
                        value: net.isWarm ? OrbitFormat.byteRate(net.uploadBytesPerSecond) : "Sampling…",
                        detail: "Current outbound rate",
                        icon: "arrow.up.circle.fill",
                        tint: OrbitColors.signal(scheme),
                        progress: min(net.uploadBytesPerSecond / 5_000_000.0, 1)
                    )
                    MetricCard(
                        title: "Session Rx",
                        value: OrbitFormat.diskBytes(net.sessionDownloadedBytes),
                        detail: "Downloaded since launch",
                        icon: "tray.and.arrow.down.fill",
                        tint: OrbitColors.accent(scheme),
                        progress: min(Double(net.sessionDownloadedBytes) / 1_000_000_000.0, 1)
                    )
                    MetricCard(
                        title: "Session Tx",
                        value: OrbitFormat.diskBytes(net.sessionUploadedBytes),
                        detail: "Uploaded since launch",
                        icon: "tray.and.arrow.up.fill",
                        tint: OrbitColors.signal(scheme),
                        progress: min(Double(net.sessionUploadedBytes) / 500_000_000.0, 1)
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
                            Picker("Range", selection: $model.selectedHistoryRange) {
                                ForEach(HistoryRange.allCases) { range in
                                    Text(range.displayName).tag(range)
                                }
                            }
                            .pickerStyle(.segmented)
                            .frame(width: 210)
                            .onChange(of: model.selectedHistoryRange) { _, _ in
                                model.reloadStoredHistory()
                            }
                        }

                        if downPoints.count < 2 {
                            OrbitLoadingState(label: "Collecting baseline network throughput samples…")
                                .frame(height: 150, alignment: .center)
                                .frame(maxWidth: .infinity)
                        } else {
                            Chart {
                                ForEach(downPoints, id: \.index) { pt in
                                    AreaMark(
                                        x: .value("Sample", pt.index),
                                        y: .value("Rate", pt.value)
                                    )
                                    .interpolationMethod(.catmullRom)
                                    .foregroundStyle(OrbitColors.accent(scheme).opacity(0.18))
                                    LineMark(
                                        x: .value("Sample", pt.index),
                                        y: .value("Rate", pt.value),
                                        series: .value("Direction", "Download")
                                    )
                                    .interpolationMethod(.catmullRom)
                                    .foregroundStyle(OrbitColors.accent(scheme))
                                    .lineStyle(StrokeStyle(lineWidth: 2))
                                }

                                ForEach(upPoints, id: \.index) { pt in
                                    LineMark(
                                        x: .value("Sample", pt.index),
                                        y: .value("Rate", pt.value),
                                        series: .value("Direction", "Upload")
                                    )
                                    .interpolationMethod(.catmullRom)
                                    .foregroundStyle(OrbitColors.signal(scheme))
                                    .lineStyle(StrokeStyle(lineWidth: 1.75))
                                }
                            }
                            .chartXAxis(.hidden)
                            .chartYAxis {
                                AxisMarks(position: .leading) { val in
                                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.75, dash: [3, 3]))
                                        .foregroundStyle(OrbitColors.chartGrid(scheme))
                                    AxisValueLabel {
                                        if let bps = val.as(Double.self) {
                                            Text(OrbitFormat.compactRate(bps))
                                                .font(.system(size: 10, design: .monospaced))
                                                .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                                        }
                                    }
                                }
                            }
                            .frame(height: 160)

                            HStack(spacing: 16) {
                                legendDot("Download", OrbitColors.accent(scheme))
                                legendDot("Upload", OrbitColors.signal(scheme))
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
