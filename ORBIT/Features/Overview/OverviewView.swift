import SwiftUI
import Charts
import OrbitCore

struct OverviewView: View {
    @EnvironmentObject private var model: OrbitAppModel
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(OrbitPreferenceKey.monitoringInterval) private var monitoringInterval = 2.0

    private var snapshot: SystemSnapshot { model.snapshot }

    private var cpuSeries: [OrbitChartPoint] {
        let raw: [OrbitChartPoint]
        if model.storedHistory.count >= 2 {
            raw = Array(model.storedHistory.suffix(24).enumerated()).map {
                OrbitChartPoint(id: $0.offset, timestamp: $0.element.timestamp, value: $0.element.cpuTotal * 100, peak: $0.element.cpuTotalPeak.map { $0 * 100 })
            }
        } else {
            raw = Array(model.history.points.suffix(24).enumerated()).map {
                OrbitChartPoint(id: $0.offset, timestamp: $0.element.timestamp, value: $0.element.cpuTotal * 100)
            }
        }
        return OrbitChartPoint.withGapSegments(raw)
    }

    private var ramSeries: [OrbitChartPoint] {
        let raw: [OrbitChartPoint]
        if model.storedHistory.count >= 2 {
            raw = Array(model.storedHistory.suffix(24).enumerated()).map {
                let phys = Double(max($0.element.memoryPhysicalBytes, 1))
                return OrbitChartPoint(id: $0.offset, timestamp: $0.element.timestamp, value: $0.element.memoryUtilization * 100, peak: $0.element.memoryUsedPeakBytes.map { min(Double($0) / phys, 1) * 100 })
            }
        } else {
            raw = Array(model.history.points.suffix(24).enumerated()).map {
                OrbitChartPoint(id: $0.offset, timestamp: $0.element.timestamp, value: $0.element.memoryUtilization * 100)
            }
        }
        return OrbitChartPoint.withGapSegments(raw)
    }

    private var peakCPU: Int {
        Int((cpuSeries.map(\.value).max() ?? (snapshot.isWarm ? snapshot.cpu.total * 100 : 0)).rounded())
    }

    private var networkBuckets: [(id: Int, down: Double, up: Double)] {
        let valid = model.storedHistory.compactMap { sample -> (Double, Double)? in
            guard let d = sample.networkDownBps, let u = sample.networkUpBps else { return nil }
            return (d, u)
        }
        guard valid.count >= 2 else { return [] }
        let bucketCount = 7
        let chunkSize = max(1, Int(ceil(Double(valid.count) / Double(bucketCount))))
        var buckets: [(Int, Double, Double)] = []
        var idx = 0
        var bIndex = 0
        while idx < valid.count && bIndex < bucketCount {
            let slice = valid[idx..<min(idx + chunkSize, valid.count)]
            let avgDown = slice.reduce(0.0) { $0 + $1.0 } / Double(slice.count)
            let avgUp = slice.reduce(0.0) { $0 + $1.1 } / Double(slice.count)
            buckets.append((bIndex, avgDown, avgUp))
            idx += chunkSize
            bIndex += 1
        }
        return buckets
    }

    private var pressureBadge: (title: String, bg: Color, fg: Color) {
        switch snapshot.memory.pressure {
        case .normal: ("Optimal", OrbitColors.lime(scheme), OrbitColors.onLimeInk)
        case .warning: ("Elevated", OrbitColors.warning(scheme), OrbitColors.onLimeInk)
        case .critical: ("Critical", OrbitColors.danger(scheme), .white)
        case .unknown: ("Sampling", OrbitColors.surfaceMuted(scheme), OrbitColors.secondaryInk(scheme))
        }
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                OrbitPageHeader(
                    title: "Device performance",
                    subtitle: "\(model.hostInfo.chipName) · live local telemetry"
                ) {
                    HStack(spacing: 8) {
                        Button {
                            model.refresh(forceProcessScan: true)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: OrbitIconScale.regular, weight: .medium))
                                    .foregroundStyle(OrbitColors.secondaryInk(scheme))
                                Text("Refresh")
                                    .font(OrbitTypography.subheadline)
                                    .fontWeight(.medium)
                                    .foregroundStyle(OrbitColors.primaryInk(scheme))
                            }
                            .padding(.horizontal, 13)
                            .padding(.vertical, 8)
                            .background(OrbitColors.cardSurface(scheme), in: Capsule())
                            .overlay { Capsule().stroke(OrbitColors.hairline(scheme), lineWidth: 1) }
                        }
                        .buttonStyle(BentoPressStyle(reduceMotion: reduceMotion))
                        .accessibilityLabel("Refresh metrics")

                        Menu {
                            Button("Live · 1s") {
                                monitoringInterval = 1.0
                                model.updateSamplingInterval(1.0)
                            }
                            Button("Live · 2s") {
                                monitoringInterval = 2.0
                                model.updateSamplingInterval(2.0)
                            }
                            Button("Live · 5s") {
                                monitoringInterval = 5.0
                                model.updateSamplingInterval(5.0)
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "clock")
                                    .font(.system(size: OrbitIconScale.regular, weight: .medium))
                                    .foregroundStyle(OrbitColors.secondaryInk(scheme))
                                Text("Live · \(Int(monitoringInterval))s")
                                    .font(OrbitTypography.subheadline)
                                    .fontWeight(.medium)
                                    .monospacedDigit()
                                    .foregroundStyle(OrbitColors.primaryInk(scheme))
                            }
                            .padding(.horizontal, 13)
                            .padding(.vertical, 8)
                            .background(OrbitColors.cardSurface(scheme), in: Capsule())
                            .overlay { Capsule().stroke(OrbitColors.hairline(scheme), lineWidth: 1) }
                        }
                        .menuStyle(.borderlessButton)
                        .menuIndicator(.hidden)
                        .fixedSize()
                        .accessibilityLabel("Sampling interval, currently \(Int(monitoringInterval)) seconds")
                    }
                }

                // 3-Column Bento Grid
                HStack(alignment: .top, spacing: 16) {
                    // Column 1: Tall Device Hero Card
                    deviceHeroCard
                        .frame(maxWidth: .infinity)

                    // Column 2: System Indicators Card
                    systemIndicatorsCard
                        .frame(maxWidth: .infinity)

                    // Column 3: Storage + CPU/RAM Wave Chart + Network I/O Stacked Bars
                    VStack(spacing: 16) {
                        storageBentoCard
                        cpuRamWaveCard
                        networkBarsCard
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.bottom, 12)
        .onAppear {
            model.refreshWindows()
        }
        }
    }

    // MARK: - Column 1: Tall Device Hero Card

    private var deviceHeroCard: some View {
        stitchCard(padding: 24) {
            VStack(alignment: .leading, spacing: 18) {
                // Header
                HStack {
                    HStack(spacing: 8) {
                        Image(systemName: "laptopcomputer")
                            .font(.system(size: OrbitIconScale.medium, weight: .medium))
                            .foregroundStyle(OrbitColors.secondaryInk(scheme))
                        Text(model.hostInfo.chipName)
                            .font(OrbitTypography.section)
                            .foregroundStyle(OrbitColors.primaryInk(scheme))
                            .lineLimit(1)
                    }
                    Spacer()
                    Button {
                        model.selectedSection = .settings
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: OrbitIconScale.regular, weight: .medium))
                            .foregroundStyle(OrbitColors.primaryIndigo(scheme))
                            .frame(width: 34, height: 34)
                            .background(OrbitColors.primaryTint(scheme), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help("Open Settings")
                    .accessibilityLabel("Open Settings")
                }

                // Dual Hero Metric Pills (Battery + CPU)
                HStack(spacing: 12) {
                    HStack(spacing: 10) {
                        Image(systemName: snapshot.battery.hasInternalBattery
                              ? (snapshot.battery.chargingState == .charging ? "battery.100percent.bolt" : "battery.75percent")
                              : "powerplug.fill")
                            .font(OrbitTypography.section)
                            .foregroundStyle(OrbitColors.onLimeInk)
                            .frame(width: 40, height: 40)
                            .background(OrbitColors.warning(scheme), in: Circle())

                        VStack(alignment: .leading, spacing: 1) {
                            Text(snapshot.battery.chargeFraction.map { OrbitFormat.percent($0) } ?? "AC")
                                .font(OrbitTypography.display.weight(.semibold))
                                .foregroundStyle(OrbitColors.primaryInk(scheme))
                                .monospacedDigit()
                                .lineLimit(1)
                            Text("Battery")
                                .font(OrbitTypography.caption)
                                .foregroundStyle(OrbitColors.secondaryInk(scheme))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    HStack(spacing: 10) {
                        Image(systemName: "cpu")
                            .font(.system(size: OrbitIconScale.medium, weight: .medium))
                            .foregroundStyle(OrbitColors.secondaryInk(scheme))
                            .frame(width: 40, height: 40)
                            .background(OrbitColors.subtleWell(scheme), in: Circle())
                            .overlay { Circle().stroke(OrbitColors.hairline(scheme), lineWidth: 1) }

                        VStack(alignment: .leading, spacing: 1) {
                            Text(snapshot.isWarm ? OrbitFormat.percent(snapshot.cpu.total) : "…")
                                .font(OrbitTypography.display.weight(.semibold))
                                .foregroundStyle(OrbitColors.primaryInk(scheme))
                                .monospacedDigit()
                                .lineLimit(1)
                            Text("CPU load")
                                .font(OrbitTypography.caption)
                                .foregroundStyle(OrbitColors.secondaryInk(scheme))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                // Orbital Center Showcase
                VStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .fill(OrbitColors.subtleWell(scheme))
                            .frame(width: 164, height: 164)
                            .overlay { Circle().stroke(OrbitColors.hairline(scheme), lineWidth: 1) }

                        Circle()
                            .stroke(OrbitColors.periwinkle(scheme).opacity(0.55), lineWidth: 1.2)
                            .frame(width: 120, height: 120)

                        OrbitMark(size: 64, style: .appBadge)

                        Circle()
                            .fill(OrbitColors.lime(scheme))
                            .frame(width: 11, height: 11)
                            .overlay { Circle().stroke(OrbitColors.onLimeInk.opacity(0.65), lineWidth: 1) }
                            .offset(x: 48, y: -56)

                        Circle()
                            .fill(OrbitColors.primaryIndigo(scheme))
                            .frame(width: 9, height: 9)
                            .offset(x: -54, y: 42)
                    }

                    Text("\(model.hostInfo.physicalCoreCount)-core · \(OrbitFormat.memoryBytes(snapshot.memory.physicalBytes)) Unified · \(OrbitFormat.diskBytes(snapshot.diskVolume.totalBytes))")
                        .font(OrbitTypography.mono)
                        .foregroundStyle(OrbitColors.secondaryInk(scheme))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)

                Spacer(minLength: 8)

                // Bottom Status Sheet
                VStack(spacing: 12) {
                    HStack(spacing: 10) {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: OrbitIconScale.regular, weight: .semibold))
                            .foregroundStyle(OrbitColors.primaryInk(scheme))
                            .frame(width: 34, height: 34)
                            .background(OrbitColors.cardSurface(scheme), in: Circle())
                            .overlay { Circle().stroke(OrbitColors.hairline(scheme), lineWidth: 1) }

                        VStack(alignment: .leading, spacing: 1) {
                            Text(snapshot.memory.pressure == .normal ? "Nominal" : "\(snapshot.memory.pressure.rawValue) pressure")
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .font(OrbitTypography.body.weight(.semibold))
                                .foregroundStyle(OrbitColors.primaryInk(scheme))
                                .lineLimit(1)
                            Text("\(OrbitFormat.count(model.applications.count, singular: "app")) · \(OrbitFormat.count(model.discoveredWindows.count, singular: "window")) indexed")
                                .font(OrbitTypography.caption)
                                .foregroundStyle(OrbitColors.secondaryInk(scheme))
                                .monospacedDigit()
                        }

                        Spacer()

                        Text(pressureBadge.title)
                            .font(OrbitTypography.caption.weight(.semibold))
                            .foregroundStyle(pressureBadge.fg)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(pressureBadge.bg, in: Capsule())
                    }

                    // Live CPU Pulse Waveform
                    LivePulseWaveform(values: cpuSeries.map { $0.value / 100.0 }, stroke: OrbitColors.secondaryInk(scheme))
                        .frame(height: 30)

                    // Action row: Keep Awake toggle (⌥ Tab lives in its own sidebar section)
                    HStack(spacing: 8) {
                        Button {
                            let next: KeepAwakeDuration = model.keepAwake.activeDuration == .off ? .hour1 : .off
                            model.keepAwake.setDuration(next, preventDisplaySleep: true)
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: model.keepAwake.activeDuration == .off ? "cup.and.saucer" : "bolt.fill")
                                    .font(.system(size: OrbitIconScale.regular, weight: .semibold))
                                Text(model.keepAwake.activeDuration == .off ? "Keep Awake (1h)" : "Awake · \(OrbitFormat.countdown(model.keepAwake.remainingSeconds))")
                                    .font(OrbitTypography.body.weight(.semibold))
                                    .monospacedDigit()
                            }
                            .foregroundStyle(model.keepAwake.activeDuration == .off ? OrbitColors.primaryInk(scheme) : .white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(
                                model.keepAwake.activeDuration == .off ? OrbitColors.cardSurface(scheme) : OrbitColors.warning(scheme),
                                in: Capsule()
                            )
                            .overlay {
                                if model.keepAwake.activeDuration == .off {
                                    Capsule().stroke(OrbitColors.hairline(scheme), lineWidth: 1)
                                }
                            }
                        }
                        .buttonStyle(BentoPressStyle(reduceMotion: reduceMotion))
                        .help(model.keepAwake.activeDuration == .off ? "Keep Awake for 1 hour" : "Disable Keep Awake")
                        .accessibilityLabel(model.keepAwake.activeDuration == .off ? "Enable Keep Awake" : "Disable Keep Awake")
                    }
                }
                .padding(16)
                .background(OrbitColors.subtleWell(scheme), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(OrbitColors.hairline(scheme), lineWidth: 1)
                }
            }
        }
        .frame(minHeight: 548)
    }

    // MARK: - Column 2: System Indicators Card

    private var systemIndicatorsCard: some View {
        stitchCard(padding: 24) {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    HStack(spacing: 8) {
                        Image(systemName: "chart.bar.xaxis")
                            .font(.system(size: OrbitIconScale.medium, weight: .medium))
                            .foregroundStyle(OrbitColors.secondaryInk(scheme))
                        Text("System indicators")
                            .font(OrbitTypography.section)
                            .foregroundStyle(OrbitColors.primaryInk(scheme))
                    }
                    Spacer()
                    Button {
                        model.refresh(forceProcessScan: true)
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: OrbitIconScale.regular, weight: .semibold))
                            .foregroundStyle(OrbitColors.primaryIndigo(scheme))
                            .frame(width: 34, height: 34)
                            .background(OrbitColors.primaryTint(scheme), in: Circle())
                    }
                    .buttonStyle(BentoPressStyle(reduceMotion: reduceMotion))
                    .help("Refresh metrics")
                    .accessibilityLabel("Refresh telemetry")
                }

                // 2x2 Real Metric Tiles
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    indicatorTile(value: OrbitFormat.memoryBytes(snapshot.memory.usedBytes), label: "RAM used", icon: "memorychip")
                    indicatorTile(value: OrbitFormat.memoryBytes(snapshot.memory.cachedFilesBytes), label: "Cached files", icon: "archivebox")
                    indicatorTile(value: "\(model.processes.count)", label: "Processes", icon: "list.bullet.rectangle")
                    indicatorTile(value: OrbitFormat.memoryBytes(snapshot.memory.swapUsedBytes), label: "Swap used", icon: "arrow.left.arrow.right")
                }

                // Segmented Memory Pressure Bar
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Memory pressure")
                            .font(OrbitTypography.caption.weight(.semibold))
                            .foregroundStyle(OrbitColors.primaryInk(scheme))
                        Spacer()
                        Text("\(OrbitFormat.percent(snapshot.memory.utilization)) used")
                            .font(OrbitTypography.mono)
                            .foregroundStyle(OrbitColors.secondaryInk(scheme))
                            .monospacedDigit()
                    }
                    memorySegmentedPillBar
                }

                Divider().overlay(OrbitColors.hairline(scheme))

                // Real Top Processes Compact List
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Top processes")
                            .font(OrbitTypography.caption.weight(.semibold))
                            .foregroundStyle(OrbitColors.primaryInk(scheme))
                        Spacer()
                        Button("View all") {
                            model.selectedSection = .systemMonitor
                        }
                        .buttonStyle(.plain)
                        .font(OrbitTypography.caption.weight(.medium))
                        .foregroundStyle(OrbitColors.primaryIndigo(scheme))
                    }

                    if model.processes.isEmpty {
                        Text("Sampling accessible processes…")
                            .font(OrbitTypography.caption)
                            .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                            .padding(.vertical, 6)
                    } else {
                        ForEach(model.processes.prefix(4)) { proc in
                            Button {
                                model.selectedSection = .systemMonitor
                            } label: {
                                HStack(spacing: 8) {
                                    Text(proc.name)
                                        .font(OrbitTypography.caption.weight(.medium))
                                        .foregroundStyle(OrbitColors.primaryInk(scheme))
                                        .lineLimit(1)
                                    Spacer(minLength: 6)
                                    Text(OrbitFormat.memoryBytes(proc.memoryBytes))
                                        .font(OrbitTypography.mono)
                                        .foregroundStyle(OrbitColors.secondaryInk(scheme))
                                        .monospacedDigit()
                                    Text(String(format: "%.1f%%", proc.cpuPercent))
                                        .font(OrbitTypography.mono.weight(.semibold))
                                        .foregroundStyle(OrbitColors.primaryIndigo(scheme))
                                        .monospacedDigit()
                                        .frame(width: 48, alignment: .trailing)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(OrbitColors.subtleWell(scheme), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Spacer(minLength: 0)
            }
        }
        .frame(minHeight: 548)
    }

    private func indicatorTile(value: String, label: String, icon: String) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(value)
                    .font(OrbitTypography.section)
                    .foregroundStyle(OrbitColors.primaryInk(scheme))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(label)
                    .font(OrbitTypography.caption)
                    .foregroundStyle(OrbitColors.secondaryInk(scheme))
                    .lineLimit(1)
            }
            Spacer(minLength: 2)
            Image(systemName: icon)
                .font(.system(size: OrbitIconScale.regular))
                .foregroundStyle(OrbitColors.secondaryInk(scheme))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 12)
        .background(OrbitColors.subtleWell(scheme), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var memorySegmentedPillBar: some View {
        let total = Double(max(snapshot.memory.physicalBytes, 1))
        let appFrac = min(max(Double(snapshot.memory.appMemoryBytes) / total, 0.04), 1.0)
        let otherFrac = min(max(Double(snapshot.memory.wiredBytes &+ snapshot.memory.compressedBytes) / total, 0.04), max(0.04, 1.0 - appFrac))
        let freeFrac = max(0.04, 1.0 - appFrac - otherFrac)
        return GeometryReader { proxy in
            let w = max(1, proxy.size.width - 8)
            HStack(spacing: 4) {
                Capsule().fill(OrbitColors.ram(scheme)).frame(width: w * appFrac)
                Capsule().fill(OrbitColors.cpu(scheme)).frame(width: w * otherFrac)
                Capsule().fill(OrbitColors.surfaceMuted(scheme)).frame(width: w * freeFrac)
            }
        }
        .frame(height: 11)
    }

    // MARK: - Column 3: Storage + CPU & RAM Wave Chart + Network I/O

    private var storageBentoCard: some View {
        stitchCard(padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    HStack(spacing: 8) {
                        Image(systemName: "internaldrive")
                            .font(.system(size: OrbitIconScale.regular, weight: .medium))
                            .foregroundStyle(OrbitColors.secondaryInk(scheme))
                        Text("Storage")
                            .font(OrbitTypography.section)
                            .foregroundStyle(OrbitColors.primaryInk(scheme))
                    }
                    Spacer()
                    Button {
                        model.selectedSection = .storage
                    } label: {
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: OrbitIconScale.regular, weight: .semibold))
                            .foregroundStyle(OrbitColors.primaryIndigo(scheme))
                            .frame(width: 32, height: 32)
                            .background(OrbitColors.primaryTint(scheme), in: Circle())
                    }
                    .buttonStyle(BentoPressStyle(reduceMotion: reduceMotion))
                    .help("Open Disk Analyzer")
                    .accessibilityLabel("Open Disk Analyzer")
                }

                HStack(alignment: .firstTextBaseline) {
                    Text(snapshot.diskVolume.totalBytes > 0 ? OrbitFormat.diskBytes(snapshot.diskVolume.availableBytes) : "—")
                        .font(OrbitTypography.display.weight(.semibold))
                        .foregroundStyle(OrbitColors.primaryInk(scheme))
                        .monospacedDigit()
                    Text("free")
                        .font(OrbitTypography.body)
                        .foregroundStyle(OrbitColors.secondaryInk(scheme))
                    Spacer()
                    Text(snapshot.diskVolume.totalBytes > 0 ? "\(OrbitFormat.percent(snapshot.diskVolume.utilization)) used" : "")
                        .font(OrbitTypography.caption)
                        .foregroundStyle(OrbitColors.secondaryInk(scheme))
                        .monospacedDigit()
                }

                // Single proportional storage capacity bar (equal height, zero clipping)
                GeometryReader { proxy in
                    let util = min(max(snapshot.diskVolume.utilization, 0), 1)
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(OrbitColors.surfaceMuted(scheme))
                        Capsule()
                            .fill(util >= 0.90 ? OrbitColors.danger(scheme) : OrbitColors.cpu(scheme))
                            .frame(width: max(util > 0 ? 10 : 0, proxy.size.width * util))
                    }
                }
                .frame(height: 12)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Storage used")
                .accessibilityValue(snapshot.diskVolume.totalBytes > 0 ? OrbitFormat.percent(snapshot.diskVolume.utilization) : "Unavailable")
            }
        }
    }

    private var cpuRamWaveCard: some View {
        stitchCard(padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    HStack(spacing: 8) {
                        Image(systemName: "waveform.path.ecg")
                            .font(.system(size: OrbitIconScale.regular, weight: .medium))
                            .foregroundStyle(OrbitColors.secondaryInk(scheme))
                        Text("CPU & RAM")
                            .font(OrbitTypography.section)
                            .foregroundStyle(OrbitColors.primaryInk(scheme))
                    }
                    Spacer()
                    HStack(spacing: 10) {
                        legendItem("CPU %", color: OrbitColors.cpu(scheme))
                        legendItem("RAM %", color: OrbitColors.ram(scheme))
                    }
                }

                if cpuSeries.count >= 2 {
                    Text("\(peakCPU)% peak")
                        .font(OrbitTypography.mono)
                        .foregroundStyle(OrbitColors.onInkPill(scheme))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(OrbitColors.inkPill(scheme), in: Capsule())
                        .monospacedDigit()

                    Chart {
                        ForEach(cpuSeries) { pt in
                            let xDate = pt.timestamp ?? Date(timeIntervalSince1970: Double(pt.id))
                            LineMark(
                                x: .value("Time", xDate),
                                y: .value("Percent", pt.value),
                                series: .value("Metric", "CPU-\(pt.segment)")
                            )
                            .interpolationMethod(.monotone)
                            .foregroundStyle(OrbitColors.cpu(scheme))
                            .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                        }
                        ForEach(ramSeries) { pt in
                            let xDate = pt.timestamp ?? Date(timeIntervalSince1970: Double(pt.id))
                            LineMark(
                                x: .value("Time", xDate),
                                y: .value("Percent", pt.value),
                                series: .value("Metric", "RAM-\(pt.segment)")
                            )
                            .interpolationMethod(.monotone)
                            .foregroundStyle(OrbitColors.ram(scheme))
                            .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, dash: [5, 4]))
                        }
                    }
                    .chartYScale(domain: 0...100)
                    .chartXAxis {
                        AxisMarks(values: .automatic(desiredCount: 3)) { value in
                            AxisValueLabel(collisionResolution: .greedy) {
                                if let ts = value.as(Date.self) {
                                    Text(ts, format: .dateTime.hour().minute())
                                        .font(OrbitTypography.caption)
                                        .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                                        .monospacedDigit()
                                        .fixedSize()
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
                    .padding(.trailing, 18)
                    .frame(height: 80)
                } else {
                    Text("Collecting live CPU & RAM samples…")
                        .font(OrbitTypography.caption)
                        .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                        .frame(height: 92, alignment: .center)
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private var networkBarsCard: some View {
        Button {
            model.selectedSection = .network
        } label: {
            stitchCard(padding: 16) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        HStack(spacing: 8) {
                            Image(systemName: "arrow.up.arrow.down")
                                .font(.system(size: OrbitIconScale.regular, weight: .medium))
                                .foregroundStyle(OrbitColors.secondaryInk(scheme))
                            Text("Network I/O")
                                .font(OrbitTypography.section)
                                .foregroundStyle(OrbitColors.primaryInk(scheme))
                        }
                        Spacer()
                        HStack(spacing: 10) {
                            legendItem("Down", color: OrbitColors.download(scheme))
                            legendItem("Up", color: OrbitColors.upload(scheme))
                        }
                    }

                    HStack(spacing: 12) {
                        Text(snapshot.network.isWarm ? "↓ \(OrbitFormat.compactRate(snapshot.network.downloadBytesPerSecond))/s" : "↓ —")
                            .font(OrbitTypography.mono)
                            .monospacedDigit()
                            .foregroundStyle(OrbitColors.download(scheme))
                        Text(snapshot.network.isWarm ? "↑ \(OrbitFormat.compactRate(snapshot.network.uploadBytesPerSecond))/s" : "↑ —")
                            .font(OrbitTypography.mono)
                            .monospacedDigit()
                            .foregroundStyle(OrbitColors.upload(scheme))
                        Spacer()
                    }

                    if !networkBuckets.isEmpty {
                        let maxVal = max(1.0, networkBuckets.map { max($0.down, $0.up) }.max() ?? 1.0)
                        let peakDown = max(
                            snapshot.network.isWarm ? snapshot.network.downloadBytesPerSecond : 0,
                            model.storedHistory.compactMap { $0.networkDownPeakBps ?? $0.networkDownBps }.max() ?? 0
                        )
                        let peakUp = max(
                            snapshot.network.isWarm ? snapshot.network.uploadBytesPerSecond : 0,
                            model.storedHistory.compactMap { $0.networkUpPeakBps ?? $0.networkUpBps }.max() ?? 0
                        )
                        VStack(alignment: .trailing, spacing: 4) {
                            HStack(spacing: 6) {
                                Text("\(model.selectedHistoryRange.displayName) peak")
                                    .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                                Text("↓ \(OrbitFormat.compactRate(peakDown))/s")
                                    .foregroundStyle(OrbitColors.download(scheme))
                                Text("↑ \(OrbitFormat.compactRate(peakUp))/s")
                                    .foregroundStyle(OrbitColors.upload(scheme))
                            }
                            .font(OrbitTypography.caption)
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                            HStack(alignment: .bottom, spacing: 10) {
                                ForEach(networkBuckets, id: \.id) { bucket in
                                    let downH = max(6, (bucket.down / maxVal) * 40)
                                    let upH = max(4, (bucket.up / maxVal) * 24)
                                    VStack(spacing: 3) {
                                        Capsule()
                                            .fill(OrbitColors.download(scheme))
                                            .frame(width: 18, height: downH)
                                        Capsule()
                                            .fill(OrbitColors.upload(scheme))
                                            .frame(width: 18, height: upH)
                                    }
                                    .frame(maxWidth: .infinity)
                                }
                            }
                            .frame(height: 68, alignment: .bottom)
                        }
                    } else {
                        Text("Collecting live network throughput…")
                            .font(OrbitTypography.caption)
                            .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                            .frame(height: 80, alignment: .center)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .buttonStyle(BentoPressStyle(reduceMotion: reduceMotion))
    }

    // MARK: - Helpers

    private func stitchCard<Content: View>(padding: CGFloat = 16, @ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(OrbitColors.cardSurface(scheme), in: RoundedRectangle(cornerRadius: OrbitTheme.Radius.large, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: OrbitTheme.Radius.large, style: .continuous)
                    .strokeBorder(OrbitColors.hairline(scheme), lineWidth: 1)
            }
    }

    private func legendItem(_ title: String, color: Color) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                .fill(color)
                .frame(width: 8, height: 8)
            Text(title)
                .font(OrbitTypography.caption.weight(.medium))
                .foregroundStyle(OrbitColors.secondaryInk(scheme))
        }
    }
}

private struct LivePulseWaveform: View {
    let values: [Double]
    let stroke: Color

    var body: some View {
        GeometryReader { proxy in
            Path { path in
                let w = proxy.size.width
                let h = proxy.size.height
                let mid = h * 0.52
                if values.count >= 4 {
                    let step = w / CGFloat(values.count - 1)
                    path.move(to: CGPoint(x: 0, y: mid))
                    for (i, v) in values.enumerated() {
                        let clamped = min(max(v, 0), 1)
                        let y = h - 4 - clamped * (h - 8)
                        path.addLine(to: CGPoint(x: CGFloat(i) * step, y: y))
                    }
                } else {
                    path.move(to: CGPoint(x: 0, y: mid))
                    path.addLine(to: CGPoint(x: w * 0.22, y: mid))
                    path.addLine(to: CGPoint(x: w * 0.26, y: h * 0.22))
                    path.addLine(to: CGPoint(x: w * 0.30, y: h * 0.80))
                    path.addLine(to: CGPoint(x: w * 0.34, y: mid))
                    path.addLine(to: CGPoint(x: w * 0.62, y: mid))
                    path.addLine(to: CGPoint(x: w * 0.66, y: h * 0.28))
                    path.addLine(to: CGPoint(x: w * 0.70, y: h * 0.76))
                    path.addLine(to: CGPoint(x: w * 0.74, y: mid))
                    path.addLine(to: CGPoint(x: w, y: mid))
                }
            }
            .stroke(stroke.opacity(0.65), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
        }
    }
}
