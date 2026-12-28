import SwiftUI
import OrbitCore

struct SystemMonitorView: View {
    @EnvironmentObject private var model: OrbitAppModel
    @Environment(\.colorScheme) private var scheme

    private var memory: MemoryReading { model.snapshot.memory }
    private var cpu: CPUReading { model.snapshot.cpu }
    private var gpu: GPUReading { model.snapshot.gpu }
    private var isWarm: Bool { model.snapshot.isWarm }

    private var memorySegments: [OrbitBarSegment] {
        [
            OrbitBarSegment(
                id: "app",
                label: "App",
                value: Double(memory.appMemoryBytes),
                displayValue: OrbitFormat.memoryBytes(memory.appMemoryBytes),
                color: OrbitColors.signal(scheme)
            ),
            OrbitBarSegment(
                id: "wired",
                label: "Wired",
                value: Double(memory.wiredBytes),
                displayValue: OrbitFormat.memoryBytes(memory.wiredBytes),
                color: OrbitColors.memoryWired(scheme)
            ),
            OrbitBarSegment(
                id: "compressed",
                label: "Compressed",
                value: Double(memory.compressedBytes),
                displayValue: OrbitFormat.memoryBytes(memory.compressedBytes),
                color: OrbitColors.memoryCompressed(scheme)
            ),
            OrbitBarSegment(
                id: "cached",
                label: "Cached",
                value: Double(memory.cachedFilesBytes),
                displayValue: OrbitFormat.memoryBytes(memory.cachedFilesBytes),
                color: OrbitColors.accent(scheme).opacity(0.55)
            ),
            OrbitBarSegment(
                id: "free",
                label: "Free",
                value: Double(memory.availableBytes),
                displayValue: OrbitFormat.memoryBytes(memory.availableBytes),
                color: OrbitColors.memoryFree(scheme)
            )
        ]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: OrbitTheme.Spacing.comfortable) {
                HStack(alignment: .center) {
                    OrbitSectionHeader(
                        title: "System Monitor",
                        detail: "\(model.hostInfo.chipName) · \(model.hostInfo.topologySummary) · one shared local sample"
                    )
                    Spacer()
                    Button { model.refresh(forceProcessScan: true) } label: {
                        Label("Refresh", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(OrbitSecondaryButtonStyle())
                }

                // Top KPIs
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                    MetricCard(
                        title: "CPU",
                        value: isWarm ? OrbitFormat.percent(cpu.total) : "Sampling…",
                        detail: isWarm
                            ? "User \(OrbitFormat.percent(cpu.user)) · Sys \(OrbitFormat.percent(cpu.system))\(model.snapshot.thermals.cpuTemperatureCelsius.map { " · \(OrbitFormat.temperature($0))" } ?? "")"
                            : "Computing initial delta",
                        icon: "cpu",
                        tint: OrbitColors.accent(scheme),
                        progress: isWarm ? cpu.total : 0,
                        showRing: true
                    )
                    MetricCard(
                        title: "Memory",
                        value: OrbitFormat.percent(memory.utilization),
                        detail: "\(OrbitFormat.memoryBytes(memory.usedBytes)) of \(OrbitFormat.memoryBytes(memory.physicalBytes)) · \(memory.pressure.rawValue)",
                        icon: "memorychip",
                        tint: OrbitColors.signal(scheme),
                        progress: memory.utilization,
                        showRing: true
                    )
                    MetricCard(
                        title: "GPU",
                        value: gpu.utilization.map { OrbitFormat.percent($0) } ?? "Unavailable",
                        detail: "\(gpu.name ?? "Not exposed by public APIs")\(model.snapshot.thermals.gpuTemperatureCelsius.map { " · \(OrbitFormat.temperature($0))" } ?? "")",
                        icon: "cube.transparent",
                        tint: OrbitColors.warning(scheme),
                        progress: gpu.utilization ?? 0,
                        showRing: gpu.utilization != nil
                    )
                }

                // Apple Silicon thermal sensors (optional read-only IOHID sensors)
                OrbitGroupedSection("Thermals") {
                    HStack(spacing: 0) {
                        thermalCell("CPU Die", value: model.snapshot.thermals.cpuTemperatureCelsius, symbol: "cpu")
                        Rectangle().fill(OrbitColors.hairline(scheme)).frame(width: 1, height: 36)
                        thermalCell("GPU / Secondary Die", value: model.snapshot.thermals.gpuTemperatureCelsius, symbol: "cube.transparent")
                        Rectangle().fill(OrbitColors.hairline(scheme)).frame(width: 1, height: 36)
                        thermalCell("Battery", value: model.snapshot.thermals.batteryTemperatureCelsius, symbol: "battery.75percent")
                        Rectangle().fill(OrbitColors.hairline(scheme)).frame(width: 1, height: 36)
                        thermalCell("Storage (NAND)", value: model.snapshot.thermals.nandTemperatureCelsius, symbol: "internaldrive")
                    }
                    .padding(.vertical, 12)
                    OrbitRowDivider()
                    Text("Read from Apple Silicon IOHID temperature sensors (mean of PMU tdie / PMU2 tdie / gas gauge / NAND sensors). Sensor mapping varies by chip family and degrades cleanly to Unavailable if restricted.")
                        .font(OrbitTypography.caption)
                        .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                }

                // Per-core CPU grid
                OrbitCard {
                    VStack(alignment: .leading, spacing: OrbitTheme.Spacing.standard) {
                        HStack {
                            Label("Per-core utilization", systemImage: "cpu.fill")
                                .font(OrbitTypography.cardTitle)
                                .foregroundStyle(OrbitColors.primaryInk(scheme))
                            Spacer()
                            OrbitPill(title: model.hostInfo.topologySummary, tint: OrbitColors.accent(scheme))
                        }

                        if model.snapshot.perCoreCPU.isEmpty {
                            OrbitLoadingState(label: "Waiting for second Mach processor tick snapshot…")
                        } else {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 112), spacing: 10)], spacing: 10) {
                                ForEach(model.snapshot.perCoreCPU) { core in
                                    VStack(alignment: .leading, spacing: 6) {
                                        HStack {
                                            Text("Core \(core.id)")
                                                .font(OrbitTypography.captionMedium)
                                                .foregroundStyle(OrbitColors.secondaryInk(scheme))
                                            Spacer()
                                            Text(OrbitFormat.percent(core.reading.total))
                                                .font(OrbitTypography.monoValue)
                                                .foregroundStyle(OrbitColors.primaryInk(scheme))
                                                .monospacedDigit()
                                        }
                                        GeometryReader { proxy in
                                            ZStack(alignment: .leading) {
                                                Capsule().fill(OrbitColors.accent(scheme).opacity(0.14))
                                                Capsule()
                                                    .fill(OrbitColors.accent(scheme))
                                                    .frame(width: max(core.reading.total > 0 ? 4 : 0, proxy.size.width * core.reading.total))
                                            }
                                        }
                                        .frame(height: 6)
                                    }
                                    .padding(10)
                                    .background(OrbitColors.subtleWell(scheme), in: RoundedRectangle(cornerRadius: OrbitTheme.Radius.small, style: .continuous))
                                    .accessibilityElement(children: .combine)
                                    .accessibilityLabel("Core \(core.id)")
                                    .accessibilityValue(OrbitFormat.percent(core.reading.total))
                                }
                            }
                            Text("Individual core indices are reported directly from Mach host_processor_info without assuming P/E index ordering.")
                                .font(OrbitTypography.caption)
                                .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                        }
                    }
                }

                // Memory composition & pressure
                OrbitCard {
                    VStack(alignment: .leading, spacing: OrbitTheme.Spacing.standard) {
                        HStack {
                            Label("Memory composition & pressure", systemImage: "rectangle.3.group.fill")
                                .font(OrbitTypography.cardTitle)
                                .foregroundStyle(OrbitColors.primaryInk(scheme))
                            Spacer()
                            OrbitPill(title: "Pressure: \(memory.pressure.rawValue)", tint: pressureTint(memory.pressure))
                        }
                        OrbitSegmentedBar(
                            segments: memorySegments,
                            total: Double(max(memory.physicalBytes, 1)),
                            barHeight: 12
                        )
                        Text(memory.pressure.explanation)
                            .font(OrbitTypography.caption)
                            .foregroundStyle(OrbitColors.secondaryInk(scheme))
                    }
                }

                // Processor, VM/Swap & GPU detail cards
                HStack(alignment: .top, spacing: 14) {
                    OrbitCard {
                        VStack(alignment: .leading, spacing: 11) {
                            Label("VM & swap summary", systemImage: "memorychip.fill")
                                .font(OrbitTypography.cardTitle)
                                .foregroundStyle(OrbitColors.primaryInk(scheme))
                            MemoryRow("Physical", OrbitFormat.memoryBytes(memory.physicalBytes))
                            MemoryRow("Memory used (Activity Monitor)", OrbitFormat.memoryBytes(memory.usedBytes), emphasis: true)
                            MemoryRow("App memory", OrbitFormat.memoryBytes(memory.appMemoryBytes))
                            MemoryRow("Wired memory", OrbitFormat.memoryBytes(memory.wiredBytes))
                            MemoryRow("Compressed", OrbitFormat.memoryBytes(memory.compressedBytes))
                            MemoryRow("Cached files (reclaimable)", OrbitFormat.memoryBytes(memory.cachedFilesBytes))
                            MemoryRow("Purgeable", OrbitFormat.memoryBytes(memory.purgeableBytes))
                            MemoryRow("Swap used", OrbitFormat.memoryBytes(memory.swapUsedBytes))
                            Divider().overlay(OrbitColors.hairline(scheme))
                            MemoryRow("Unused free", OrbitFormat.memoryBytes(memory.availableBytes), emphasis: true)
                        }
                    }

                    VStack(spacing: 14) {
                        OrbitCard {
                            VStack(alignment: .leading, spacing: OrbitTheme.Spacing.standard) {
                                Label("Processor breakdown", systemImage: "waveform.path.ecg")
                                    .font(OrbitTypography.cardTitle)
                                    .foregroundStyle(OrbitColors.primaryInk(scheme))
                                OrbitMetricBar(label: "User", value: isWarm ? cpu.user : 0, tint: OrbitColors.accent(scheme))
                                OrbitMetricBar(label: "System", value: isWarm ? cpu.system : 0, tint: OrbitColors.signal(scheme))
                                OrbitMetricBar(label: "Idle", value: isWarm ? cpu.idle : 0, tint: OrbitColors.tertiaryInk(scheme))
                            }
                        }

                        OrbitCard {
                            VStack(alignment: .leading, spacing: 10) {
                                Label("GPU details (Metal / IOKit)", systemImage: "cube.transparent")
                                    .font(OrbitTypography.cardTitle)
                                    .foregroundStyle(OrbitColors.primaryInk(scheme))
                                if gpu.isAvailable {
                                    MemoryRow("Device", gpu.name ?? "Apple Silicon GPU")
                                    if let util = gpu.utilization { MemoryRow("Device utilization", OrbitFormat.percent(util)) }
                                    if let rend = gpu.rendererUtilization { MemoryRow("Renderer utilization", OrbitFormat.percent(rend)) }
                                    if let tile = gpu.tilerUtilization { MemoryRow("Tiler utilization", OrbitFormat.percent(tile)) }
                                    if let inUse = gpu.inUseSystemMemoryBytes { MemoryRow("In-use system memory", OrbitFormat.memoryBytes(inUse)) }
                                    if let recMax = gpu.recommendedMaxWorkingSetBytes { MemoryRow("Recommended max working set", OrbitFormat.memoryBytes(recMax)) }
                                } else {
                                    Text("GPU telemetry is unavailable from public APIs on this configuration. Orbit never fabricates GPU readings or substitutes CPU values.")
                                        .font(OrbitTypography.caption)
                                        .foregroundStyle(OrbitColors.secondaryInk(scheme))
                                }
                            }
                        }
                    }
                }

                // Process monitor
                ProcessMonitorSection()
            }
            .padding(OrbitTheme.Spacing.page)
        }
        .alert(
            "Action unavailable",
            isPresented: Binding(get: { model.lastError != nil }, set: { if !$0 { model.lastError = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.lastError ?? "")
        }
    }

    private func thermalCell(_ label: String, value: Double?, symbol: String) -> some View {
        let tint: Color = {
            guard let value else { return OrbitColors.tertiaryInk(scheme) }
            if value >= 80 { return OrbitColors.danger(scheme) }
            if value >= 62 { return OrbitColors.warning(scheme) }
            return OrbitColors.accent(scheme)
        }()
        return VStack(spacing: 4) {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(OrbitColors.secondaryInk(scheme))
                Text(label)
                    .font(OrbitTypography.caption)
                    .foregroundStyle(OrbitColors.secondaryInk(scheme))
                    .lineLimit(1)
            }
            Text(OrbitFormat.temperature(value))
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(value == nil ? OrbitColors.tertiaryInk(scheme) : tint)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity)
    }

    private func pressureTint(_ level: MemoryPressureLevel) -> Color {
        switch level {
        case .normal: OrbitColors.accent(scheme)
        case .warning: OrbitColors.warning(scheme)
        case .critical: OrbitColors.danger(scheme)
        case .unknown: OrbitColors.secondaryInk(scheme)
        }
    }
}

private struct MemoryRow: View {
    @Environment(\.colorScheme) private var scheme
    let label: String
    let value: String
    var emphasis = false

    init(_ label: String, _ value: String, emphasis: Bool = false) {
        self.label = label
        self.value = value
        self.emphasis = emphasis
    }

    var body: some View {
        HStack {
            Text(label)
                .foregroundStyle(emphasis ? OrbitColors.primaryInk(scheme) : OrbitColors.secondaryInk(scheme))
            Spacer()
            Text(value)
                .fontWeight(emphasis ? .semibold : .regular)
                .foregroundStyle(OrbitColors.primaryInk(scheme))
                .monospacedDigit()
        }
        .font(OrbitTypography.subheadline)
    }
}
