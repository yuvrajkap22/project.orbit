import SwiftUI
import OrbitCore

struct BatteryView: View {
    @EnvironmentObject private var model: OrbitAppModel
    @ObservedObject private var keepAwake: KeepAwakeController
    @Environment(\.colorScheme) private var scheme
    @State private var preventDisplaySleep = true

    init(keepAwake: KeepAwakeController) {
        self.keepAwake = keepAwake
    }

    private var battery: BatteryReading { model.snapshot.battery }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: OrbitTheme.Spacing.comfortable) {
                HStack(alignment: .center) {
                    OrbitSectionHeader(
                        title: "Battery & Power",
                        detail: battery.hasInternalBattery
                            ? "Live IOKit power source and AppleSmartBattery readings."
                            : "Desktop Mac detected — powered directly via AC."
                    )
                    Spacer()
                    if battery.isLowPowerModeEnabled {
                        OrbitPill(title: "Low Power Mode", tint: OrbitColors.warning(scheme), systemImage: "bolt.slash")
                    } else {
                        OrbitPill(title: battery.powerSource.rawValue, tint: OrbitColors.accent(scheme))
                    }
                }

                if battery.hasInternalBattery {
                    // Key telemetry KPI strip: Health, Temperature, Battery Power, System Load
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: 4), spacing: 14) {
                        MetricCard(
                            title: "Health",
                            value: battery.healthPercent.map { String(format: "%.1f%%", $0) } ?? (battery.maxCapacityPercent.map { "\($0)%" } ?? "—"),
                            detail: capacitySummary,
                            icon: "heart.text.square.fill",
                            tint: healthTint,
                            progress: (battery.healthPercent ?? Double(battery.maxCapacityPercent ?? 0)) / 100.0
                        )
                        MetricCard(
                            title: "Battery temp",
                            value: OrbitFormat.temperature(battery.temperatureCelsius),
                            detail: "Gas gauge sensor",
                            icon: "thermometer.medium",
                            tint: tempTint(battery.temperatureCelsius),
                            progress: min(max((battery.temperatureCelsius ?? 0) / 55.0, 0), 1)
                        )
                        MetricCard(
                            title: "Battery power",
                            value: OrbitFormat.watts(battery.batteryWatts, signed: true),
                            detail: batteryPowerDetail,
                            icon: "bolt.batteryblock.fill",
                            tint: OrbitColors.signal(scheme),
                            progress: min(abs(battery.batteryWatts ?? 0) / 70.0, 1)
                        )
                        MetricCard(
                            title: "System load",
                            value: OrbitFormat.watts(battery.systemLoadWatts ?? battery.systemPowerInWatts),
                            detail: adapterDetail,
                            icon: "powerplug.fill",
                            tint: OrbitColors.warning(scheme),
                            progress: min((battery.systemLoadWatts ?? battery.systemPowerInWatts ?? 0) / 70.0, 1)
                        )
                    }

                    HStack(alignment: .top, spacing: 14) {
                        OrbitCard {
                            HStack(spacing: 20) {
                                ZStack {
                                    OrbitRingGauge(
                                        value: battery.chargeFraction ?? 0,
                                        tint: batteryTint,
                                        size: 86,
                                        lineWidth: 8
                                    )
                                    Text(battery.chargeFraction.map { OrbitFormat.percent($0) } ?? "—")
                                        .font(OrbitTypography.metricMedium)
                                        .foregroundStyle(OrbitColors.primaryInk(scheme))
                                        .monospacedDigit()
                                }
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(battery.chargingState.rawValue)
                                        .font(OrbitTypography.sectionTitle)
                                        .foregroundStyle(OrbitColors.primaryInk(scheme))
                                    Text("Power source: \(battery.powerSource.rawValue)")
                                        .font(OrbitTypography.subheadline)
                                        .foregroundStyle(OrbitColors.secondaryInk(scheme))
                                    if let minutes = battery.timeRemainingMinutes {
                                        Text("\(battery.chargingState == .charging ? "Time to full" : "Estimated remaining"): \(OrbitFormat.minutesDuration(minutes))")
                                            .font(OrbitTypography.caption)
                                            .foregroundStyle(OrbitColors.accent(scheme))
                                            .monospacedDigit()
                                    }
                                    if let powerIn = battery.systemPowerInWatts {
                                        Text("Adapter input: \(OrbitFormat.watts(powerIn))")
                                            .font(OrbitTypography.caption)
                                            .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                                            .monospacedDigit()
                                    }
                                }
                                Spacer()
                            }
                        }

                        OrbitGroupedSection("Battery Diagnostics") {
                            diagnosticRow("Cycle count", battery.cycleCount.map { count in
                                if let design = battery.designCycleCount {
                                    "\(count) / \(design)"
                                } else {
                                    "\(count)"
                                }
                            } ?? "Unavailable")
                            OrbitRowDivider()
                            diagnosticRow("Full charge capacity", battery.effectiveMaxCapacityMah.map { "\($0) mAh" } ?? "Unavailable")
                            OrbitRowDivider()
                            diagnosticRow("Design capacity", battery.designCapacityMah.map { "\($0) mAh" } ?? "Unavailable")
                            OrbitRowDivider()
                            diagnosticRow("Condition", battery.condition ?? "Not reported by macOS")
                            OrbitRowDivider()
                            diagnosticRow("Voltage", battery.voltageMillivolts.map { String(format: "%.2f V", Double($0) / 1000.0) } ?? "Unavailable")
                            OrbitRowDivider()
                            diagnosticRow("Current", battery.amperageMilliamps.map { "\($0) mA" } ?? "Unavailable")
                        }
                    }
                } else {
                    OrbitEmptyState(
                        symbol: "powerplug.fill",
                        title: "No internal battery",
                        message: "This Mac runs on external AC power. Battery health, charge %, and cycle counts do not apply, while Keep Awake works normally below."
                    )
                }

                // Keep Awake (IOPMAssertion)
                OrbitGroupedSection("Keep Awake") {
                    OrbitSettingsRow(
                        title: "Prevent sleep",
                        subtitle: "Uses macOS IOPMAssertion and releases automatically when ORBIT quits or the timer ends.",
                        symbol: "moon.zzz",
                        symbolTint: OrbitColors.controlAccent
                    ) {
                        if keepAwake.activeDuration != .off {
                            let label = keepAwake.activeDuration == .indefinite
                                ? "Active"
                                : OrbitFormat.countdown(keepAwake.remainingSeconds)
                            OrbitPill(title: label, tint: OrbitColors.warning(scheme), systemImage: "bolt.fill")
                                .monospacedDigit()
                        }
                        Picker(
                            "Sleep prevention duration",
                            selection: Binding(
                                get: { keepAwake.activeDuration },
                                set: { keepAwake.setDuration($0, preventDisplaySleep: preventDisplaySleep) }
                            )
                        ) {
                            ForEach(KeepAwakeDuration.allCases) { duration in
                                Text(duration.rawValue).tag(duration)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .frame(width: 124)
                    }

                    OrbitRowDivider()

                    OrbitSettingsRow(title: "Also prevent display from sleeping") {
                        Toggle("Also prevent display from sleeping", isOn: $preventDisplaySleep)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .onChange(of: preventDisplaySleep) { _, newValue in
                                if keepAwake.activeDuration != .off {
                                    keepAwake.setDuration(keepAwake.activeDuration, preventDisplaySleep: newValue)
                                }
                            }
                    }
                }

                // Activity Monitor-style Energy Impact (from rusage_info_v4 CPU + wakeups + disk I/O)
                OrbitGroupedSection("Top Energy Impact") {
                    let topEnergy = Array(model.processes.sorted { $0.energyImpact > $1.energyImpact }.prefix(8))
                    if topEnergy.isEmpty {
                        Text("Sampling live energy impact deltas…")
                            .font(OrbitTypography.caption)
                            .foregroundStyle(OrbitColors.secondaryInk(scheme))
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                    } else {
                        HStack {
                            Text("PROCESS").frame(maxWidth: .infinity, alignment: .leading)
                            Text("IDLE WKUPS/S").frame(width: 96, alignment: .trailing)
                            Text("CPU").frame(width: 68, alignment: .trailing)
                            Text("ENERGY").frame(width: 72, alignment: .trailing)
                        }
                        .font(OrbitTypography.eyebrow)
                        .tracking(0.8)
                        .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                        .padding(.horizontal, 16)
                        .padding(.top, 10)
                        .padding(.bottom, 6)

                        ForEach(Array(topEnergy.enumerated()), id: \.element.id) { index, proc in
                            if index > 0 { OrbitRowDivider() }
                            HStack {
                                HStack(spacing: 8) {
                                    if let icon = ProcessActionService.icon(for: proc.id) {
                                        Image(nsImage: icon).resizable().scaledToFit().frame(width: 16, height: 16)
                                    } else {
                                        Image(systemName: "gearshape.2")
                                            .font(.system(size: 11))
                                            .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                                            .frame(width: 16, height: 16)
                                    }
                                    Text(proc.name)
                                        .font(OrbitTypography.subheadline.weight(.medium))
                                        .foregroundStyle(OrbitColors.primaryInk(scheme))
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)

                                Text(String(format: "%.1f", proc.idleWakeupsPerSecond))
                                    .font(OrbitTypography.monoValue)
                                    .foregroundStyle(OrbitColors.secondaryInk(scheme))
                                    .monospacedDigit()
                                    .frame(width: 96, alignment: .trailing)

                                Text(String(format: "%.1f%%", proc.cpuPercent))
                                    .font(OrbitTypography.monoValue)
                                    .foregroundStyle(OrbitColors.secondaryInk(scheme))
                                    .monospacedDigit()
                                    .frame(width: 68, alignment: .trailing)

                                Text(String(format: "%.1f", proc.energyImpact))
                                    .font(OrbitTypography.monoValue.weight(.semibold))
                                    .foregroundStyle(proc.energyImpact >= 25 ? OrbitColors.warning(scheme) : OrbitColors.primaryInk(scheme))
                                    .monospacedDigit()
                                    .frame(width: 72, alignment: .trailing)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                        }
                    }
                }
            }
            .padding(OrbitTheme.Spacing.page)
        }
        .onAppear {
            model.warmProcessesForPopover()
        }
    }

    private var batteryTint: Color {
        guard let frac = battery.chargeFraction else { return OrbitColors.accent(scheme) }
        if battery.chargingState == .charging { return OrbitColors.accent(scheme) }
        if frac <= 0.15 { return OrbitColors.danger(scheme) }
        if frac <= 0.30 { return OrbitColors.warning(scheme) }
        return OrbitColors.accent(scheme)
    }

    private var healthTint: Color {
        guard let h = battery.healthPercent else { return OrbitColors.accent(scheme) }
        if h >= 85 { return OrbitColors.accent(scheme) }
        if h >= 75 { return OrbitColors.warning(scheme) }
        return OrbitColors.danger(scheme)
    }

    private func tempTint(_ c: Double?) -> Color {
        guard let c else { return OrbitColors.secondaryInk(scheme) }
        if c >= 40 { return OrbitColors.danger(scheme) }
        if c >= 34 { return OrbitColors.warning(scheme) }
        return OrbitColors.accent(scheme)
    }

    private var capacitySummary: String {
        if let max = battery.effectiveMaxCapacityMah, let design = battery.designCapacityMah {
            return "\(max) / \(design) mAh"
        }
        return "Max vs design capacity"
    }

    private var batteryPowerDetail: String {
        guard let w = battery.batteryWatts else { return "Live charge/discharge rate" }
        if w > 0.05 { return "Charging battery now" }
        if w < -0.05 { return "Discharging battery now" }
        return "On hold (bypassed on AC)"
    }

    private var adapterDetail: String {
        if let watts = battery.adapterWatts {
            return "\(watts) W \(battery.adapterDescription ?? "adapter")"
        }
        return battery.powerSource == .battery ? "Running on battery" : "Live Mac draw"
    }

    private func diagnosticRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(OrbitTypography.subheadline)
                .foregroundStyle(OrbitColors.secondaryInk(scheme))
            Spacer()
            Text(value)
                .font(OrbitTypography.monoValue)
                .foregroundStyle(OrbitColors.primaryInk(scheme))
                .monospacedDigit()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
    }
}
