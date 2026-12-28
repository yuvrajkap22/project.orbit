import SwiftUI
import AppKit
import OrbitCore

/// Original, distinctly ORBIT-branded translucent onboarding experience.
/// Features purposeful spring & orbital motion (all gracefully softened under Reduce Motion),
/// opens strictly alone on first launch, and launches the main app only on "Let's Go".
struct OnboardingView: View {
    @EnvironmentObject private var model: OrbitAppModel
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @AppStorage(OrbitPreferenceKey.appearance) private var appearance = OrbitAppearanceMode.system.rawValue

    @State private var page = 0
    @State private var movingForward = true
    @State private var orbitalRotation: Double = 0
    @State private var pulseActive = false
    @State private var menuBarPreviewStage = 2
    @State private var snapToggle = false
    @State private var waveTick: Double = 0
    let onFinish: () -> Void

    private let totalPages = 8
    private let slideCurve = Animation.timingCurve(0.23, 1.0, 0.32, 1.0, duration: 0.30)

    var body: some View {
        ZStack {
            // Native frosted glass window base
            if reduceTransparency {
                OrbitColors.windowCanvas(scheme)
            } else {
                VisualEffectBackground(material: .hudWindow, blendingMode: .behindWindow, state: .active)
            }

            // Signature ORBIT ambient orbital rings (subtle, unmistakably ORBIT — never generic grey)
            OrbitAmbientBackdrop(rotation: orbitalRotation, page: page)
                .allowsHitTesting(false)

            VStack(spacing: 0) {
                // Distinct top bar: ORBIT eyebrow pill left, crisp close button right
                HStack(spacing: 10) {
                    OrbitMark(size: 22, style: .fullColor)
                    Text("Orbit")
                        .font(.system(size: 12.5, weight: .bold, design: .rounded))
                        .tracking(0.8)
                        .foregroundStyle(.primary)
                    Text("·")
                        .foregroundStyle(.tertiary)
                    Text(slideCategory)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(OrbitColors.controlAccent)
                    Spacer()
                    Button(action: onFinish) {
                        Image(systemName: "xmark")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.secondary)
                            .frame(width: 24, height: 24)
                            .background(Color.primary.opacity(scheme == .dark ? 0.12 : 0.08), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close onboarding and open ORBIT")
                }
                .padding(.horizontal, 24)
                .padding(.top, 20)
                .padding(.bottom, 8)

                // Animated content stage
                ZStack {
                    switch page {
                    case 0: welcomeSlide
                    case 1: monitoringSlide
                    case 2: menuBarSlide
                    case 3: networkBatteryDiskSlide
                    case 4: switcherSlide
                    case 5: windowManagerSlide
                    case 6: permissionsSlide
                    default: readySlide
                    }
                }
                .id(page)
                .transition(slideTransition)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 44)
                .padding(.vertical, 10)

                // Clean bottom bar with capsule progress track + Back / Next / Let's Go
                HStack(spacing: 14) {
                    Button {
                        goTo(page - 1)
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(page > 0 ? .primary : .quaternary)
                            .frame(width: 32, height: 32)
                            .background(Color.primary.opacity(page > 0 ? 0.08 : 0.03), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(page == 0)
                    .accessibilityLabel("Previous step")

                    Spacer()

                    HStack(spacing: 6) {
                        ForEach(0..<totalPages, id: \.self) { index in
                            Button {
                                goTo(index)
                            } label: {
                                Capsule()
                                    .fill(index == page ? OrbitColors.controlAccent : Color.primary.opacity(0.18))
                                    .frame(width: index == page ? 22 : 6, height: 6)
                                    .animation(reduceMotion ? nil : slideCurve, value: page)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Step \(index + 1) of \(totalPages)")
                        }
                    }

                    Spacer()

                    if page < totalPages - 1 {
                        Button {
                            goTo(page + 1)
                        } label: {
                            HStack(spacing: 5) {
                                Text("Next")
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 11, weight: .bold))
                            }
                        }
                        .buttonStyle(OnboardingCTAStyle(prominent: false))
                    } else {
                        Button("Let's Go", action: onFinish)
                            .buttonStyle(OnboardingCTAStyle(prominent: true))
                            .keyboardShortcut(.defaultAction)
                    }
                }
                .padding(.horizontal, 26)
                .padding(.bottom, 20)
            }
        }
        .frame(width: 720, height: 486)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Color.primary.opacity(scheme == .dark ? 0.16 : 0.12), lineWidth: 1)
        }
        .preferredColorScheme(OrbitAppearanceMode.from(storedValue: appearance).preferredColorScheme)
        .focusable()
        .onKeyPress(.rightArrow) { goTo(page + 1); return .handled }
        .onKeyPress(.leftArrow) { goTo(page - 1); return .handled }
        .onKeyPress(.escape) { onFinish(); return .handled }
        .onKeyPress(.return) {
            if page == totalPages - 1 { onFinish() } else { goTo(page + 1) }
            return .handled
        }
        .onAppear {
            model.refreshPermissions()
            guard !reduceMotion else { return }
            // One-shot crisp entrance animation — rests at 0% GPU/CPU when idle over frosted glass.
            withAnimation(slideCurve) {
                orbitalRotation = 18
                pulseActive = true
                snapToggle = true
                waveTick = 1
            }
        }
    }

    private var slideCategory: String {
        switch page {
        case 0: "Welcome"
        case 1: "Live Telemetry"
        case 2: "Menu Bar"
        case 3: "Network, Power & Storage"
        case 4: "Window Switcher"
        case 5: "Window Management"
        case 6: "Privacy & Permissions"
        default: "Ready"
        }
    }

    private var slideTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        let offset: CGFloat = movingForward ? 28 : -28
        return .asymmetric(
            insertion: .opacity.combined(with: .offset(x: offset)).combined(with: .scale(scale: 0.98)),
            removal: .opacity.combined(with: .offset(x: -offset * 0.6))
        )
    }

    // MARK: - Slides

    private var welcomeSlide: some View {
        VStack(spacing: 20) {
            ZStack {
                Circle()
                    .stroke(OrbitColors.brandTeal.opacity(pulseActive ? 0.30 : 0.12), lineWidth: 1.5)
                    .frame(width: 146, height: 146)
                    .scaleEffect(pulseActive ? 1.07 : 0.95)

                Circle()
                    .stroke(OrbitColors.brandBlue.opacity(0.24), lineWidth: 1.2)
                    .frame(width: 118, height: 118)

                OrbitMark(size: 86, style: .appBadge)
                    .shadow(color: OrbitColors.brandTeal.opacity(0.28), radius: 22, y: 10)
            }

            VStack(spacing: 8) {
                Text("Meet Orbit \(model.hostInfo.appVersion)")
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)
                Text("One calm, native command center for your Apple Silicon Mac.")
                    .font(.system(size: 16))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 440)
            }

            HStack(spacing: 10) {
                featureChip("Local-first", symbol: "lock.shield")
                featureChip("No account", symbol: "person.slash")
                featureChip(model.hostInfo.chipName, symbol: "cpu")
            }
            .padding(.top, 4)
        }
    }

    private var monitoringSlide: some View {
        VStack(spacing: 22) {
            HStack(spacing: 22) {
                liveRing(
                    symbol: "cpu",
                    label: "CPU",
                    value: model.snapshot.isWarm ? model.snapshot.cpu.total : 0,
                    valueText: model.snapshot.isWarm ? OrbitFormat.percent(model.snapshot.cpu.total) : "…",
                    tint: OrbitColors.accent(scheme)
                )
                liveRing(
                    symbol: "memorychip",
                    label: "MEM",
                    value: model.snapshot.memory.utilization,
                    valueText: model.snapshot.memory.physicalBytes > 0 ? OrbitFormat.percent(model.snapshot.memory.utilization) : "…",
                    tint: OrbitColors.signal(scheme)
                )
                liveRing(
                    symbol: "cube.transparent",
                    label: "GPU",
                    value: model.snapshot.gpu.utilization ?? 0,
                    valueText: model.snapshot.gpu.utilization.map { OrbitFormat.percent($0) } ?? "N/A",
                    tint: OrbitColors.warning(scheme)
                )
            }

            VStack(spacing: 6) {
                Text("Every core, honestly measured.")
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                Text("Per-core CPU, memory pressure, live swap, Metal GPU stats, and local SQLite history — zero fabricated numbers.")
                    .font(.system(size: 14.5))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 470)
            }

            AnimatedWaveformBar(phase: waveTick, tint: OrbitColors.accent(scheme))
                .frame(height: 44)
                .padding(.horizontal, 12)
        }
    }

    private var menuBarSlide: some View {
        VStack(spacing: 22) {
            VStack(spacing: 6) {
                Text("Your menu bar, your rules.")
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                Text("Choose chip icons with live numbers, or keep everything tucked neatly behind the orbital icon.")
                    .font(.system(size: 14.5))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 460)
            }

            HStack(spacing: 14) {
                if !model.menuBarConfig.showInlineStats || model.menuBarConfig.enabledWidgets.isEmpty {
                    Image(nsImage: OrbitMenuBarIcon.templateImage)
                        .scaleEffect(1.3)
                } else {
                    if model.menuBarConfig.enabledWidgets.contains(.cpu) {
                        chipStat("cpu", model.snapshot.isWarm ? OrbitFormat.percent(model.snapshot.cpu.total) : "…")
                    }
                    if model.menuBarConfig.enabledWidgets.contains(.memory) {
                        chipStat("memorychip", model.snapshot.memory.physicalBytes > 0 ? OrbitFormat.percent(model.snapshot.memory.utilization) : "…")
                    }
                    if model.menuBarConfig.enabledWidgets.contains(.gpu) {
                        chipStat("cube.transparent", model.snapshot.gpu.utilization.map { OrbitFormat.percent($0) } ?? "N/A")
                    }
                    if model.menuBarConfig.enabledWidgets.contains(.battery) {
                        let batSymbol = model.snapshot.battery.chargingState == .charging ? "battery.100percent.bolt" : "battery.100percent"
                        chipStat(batSymbol, model.snapshot.battery.chargeFraction.map { OrbitFormat.percent($0) } ?? "AC")
                    }
                }
            }
            .frame(height: 40)
            .padding(.horizontal, 22)
            .background(Color.primary.opacity(scheme == .dark ? 0.09 : 0.06), in: Capsule())
            .animation(reduceMotion ? nil : slideCurve, value: model.menuBarConfig)

            // Sleek Orbit Bento toggle pills replacing default macOS segmented control
            HStack(spacing: 8) {
                onboardingMenuBarPill("Icon only", active: !model.menuBarConfig.showInlineStats) {
                    var cfg = model.menuBarConfig
                    cfg.showInlineStats = false
                    menuBarPreviewStage = 0
                    model.updateMenuBarConfig(cfg)
                }
                onboardingMenuBarPill("CPU", active: model.menuBarConfig.showInlineStats && model.menuBarConfig.enabledWidgets.contains(.cpu)) {
                    toggleOnboardingWidget(.cpu)
                }
                onboardingMenuBarPill("RAM", active: model.menuBarConfig.showInlineStats && model.menuBarConfig.enabledWidgets.contains(.memory)) {
                    toggleOnboardingWidget(.memory)
                }
                onboardingMenuBarPill("GPU", active: model.menuBarConfig.showInlineStats && model.menuBarConfig.enabledWidgets.contains(.gpu)) {
                    toggleOnboardingWidget(.gpu)
                }
                onboardingMenuBarPill("Battery", active: model.menuBarConfig.showInlineStats && model.menuBarConfig.enabledWidgets.contains(.battery)) {
                    toggleOnboardingWidget(.battery)
                }
            }
            .animation(reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.85), value: model.menuBarConfig)
        }
    }

    private func toggleOnboardingWidget(_ widget: MenuBarWidgetKind) {
        var cfg = model.menuBarConfig
        cfg.showInlineStats = true
        cfg.format = .compact
        let currentlyOn = cfg.enabledWidgets.contains(widget)
        cfg.setEnabled(!currentlyOn, for: widget)
        if cfg.enabledWidgets.isEmpty { cfg.showInlineStats = false }
        menuBarPreviewStage = cfg.showInlineStats ? min(3, cfg.enabledWidgets.count) : 0
        model.updateMenuBarConfig(cfg)
    }

    private func onboardingMenuBarPill(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: active ? .semibold : .medium))
                .foregroundStyle(active ? .white : OrbitColors.primaryInk(scheme))
                .padding(.horizontal, 13)
                .padding(.vertical, 7)
                .background(
                    active ? OrbitColors.primaryIndigo(scheme) : Color.primary.opacity(scheme == .dark ? 0.10 : 0.06),
                    in: Capsule()
                )
        }
        .buttonStyle(.plain)
    }

    private var networkBatteryDiskSlide: some View {
        VStack(spacing: 20) {
            VStack(spacing: 6) {
                Text("Network, power & storage.")
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                Text("Built-in local insights — no cloud accounts, no Full Disk Access demanded upfront.")
                    .font(.system(size: 14.5))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 460)
            }

            HStack(spacing: 14) {
                spotlightTile(
                    symbol: "arrow.down.arrow.up.circle.fill",
                    title: "Network",
                    detail: "Live ↓/↑ speeds, interfaces & session totals",
                    tint: OrbitColors.signal(scheme)
                )
                spotlightTile(
                    symbol: "battery.100percent.bolt",
                    title: "Battery & Power",
                    detail: "Cycle count, state & Keep-Awake timer",
                    tint: OrbitColors.accent(scheme)
                )
                spotlightTile(
                    symbol: "internaldrive.fill",
                    title: "Disk Analyzer",
                    detail: "Symlink-safe scan & recoverable Trash cleanup",
                    tint: OrbitColors.warning(scheme)
                )
            }
        }
    }

    private var switcherSlide: some View {
        HStack(spacing: 34) {
            VStack(alignment: .leading, spacing: 12) {
                OrbitKeycap(label: "⌘ ⇥")
                Text("Unified switcher,\nyour shortcut.")
                    .font(.system(size: 29, weight: .bold, design: .rounded))
                    .fixedSize(horizontal: false, vertical: true)
                Text("Switch by running app today. Milestone 5 adds individual window thumbnails, MRU ordering, and optional ⌘+Tab replacement.")
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: 260, alignment: .leading)

            AnimatedSwitcherMockup(shifted: snapToggle, tint: OrbitColors.signal(scheme))
                .frame(width: 260, height: 170)
        }
    }

    private var windowManagerSlide: some View {
        HStack(spacing: 34) {
            AnimatedWindowSnapMockup(isRight: snapToggle, tint: OrbitColors.accent(scheme))
                .frame(width: 270, height: 175)

            VStack(alignment: .leading, spacing: 12) {
                OrbitKeycap(label: "⌃ ⌥ →")
                Text("Intentional\nwindow snapping.")
                    .font(.system(size: 29, weight: .bold, design: .rounded))
                Text("Milestone 6 delivers snapping, custom layouts, and dead-zone hysteresis so tiny accidental drags never trigger full-screen.")
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: 250, alignment: .leading)
        }
    }

    private var permissionsSlide: some View {
        VStack(spacing: 18) {
            Image(systemName: "hand.raised.shield.fill")
                .font(.system(size: 46))
                .foregroundStyle(OrbitColors.accent(scheme))

            VStack(spacing: 6) {
                Text("Privacy stays on your Mac.")
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                Text("CPU, RAM, GPU, network, battery, and storage work right now with zero permissions.")
                    .font(.system(size: 14.5))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 460)
            }

            HStack(spacing: 12) {
                permissionBadge(
                    title: "Accessibility",
                    granted: model.permissions.accessibility.isGranted,
                    settingsURL: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
                )
                permissionBadge(
                    title: "Screen Recording",
                    granted: model.permissions.screenRecording.isGranted,
                    settingsURL: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"
                )
            }
            .padding(.top, 4)
        }
    }

    private var readySlide: some View {
        VStack(spacing: 18) {
            ZStack {
                Circle()
                    .fill(OrbitColors.accent(scheme).opacity(pulseActive ? 0.22 : 0.10))
                    .frame(width: 118, height: 118)
                    .scaleEffect(pulseActive ? 1.12 : 0.96)
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 56))
                    .foregroundStyle(OrbitColors.accent(scheme))
            }

            Text("You're in orbit.")
                .font(.system(size: 36, weight: .bold, design: .rounded))
            Text("Everything is ready locally on your Mac.\nReplay this guide anytime from Settings → General.")
                .font(.system(size: 15))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button("Let's Go", action: onFinish)
                .buttonStyle(OnboardingCTAStyle(prominent: true))
                .padding(.top, 6)
        }
    }

    // MARK: - Helpers

    private func goTo(_ index: Int) {
        let clamped = min(max(index, 0), totalPages - 1)
        guard clamped != page else { return }
        movingForward = clamped > page
        if reduceMotion {
            page = clamped
        } else {
            withAnimation(slideCurve) {
                page = clamped
            }
        }
    }

    private func featureChip(_ title: String, symbol: String) -> some View {
        Label(title, systemImage: symbol)
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color.primary.opacity(scheme == .dark ? 0.08 : 0.05), in: Capsule())
    }

    private func chipStat(_ symbol: String, _ value: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: symbol).font(.system(size: 13.5, weight: .medium))
            Text(value).font(.system(size: 13.5, weight: .medium).monospacedDigit())
        }
        .foregroundStyle(.primary)
    }

    private func liveRing(symbol: String, label: String, value: Double, valueText: String, tint: Color) -> some View {
        let clamped = min(max(value, 0), 1)
        return VStack(spacing: 6) {
            ZStack {
                Circle().stroke(tint.opacity(0.18), lineWidth: 6)
                if clamped > 0 {
                    Circle()
                        .trim(from: 0, to: max(0.03, clamped))
                        .stroke(tint, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                VStack(spacing: 2) {
                    Image(systemName: symbol).font(.system(size: 17, weight: .medium))
                    Text(label).font(.system(size: 9, weight: .bold)).foregroundStyle(.secondary)
                }
            }
            .frame(width: 78, height: 78)
            Text(valueText)
                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                .foregroundStyle(.secondary)
        }
    }

    private func spotlightTile(symbol: String, title: String, detail: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 26))
                .foregroundStyle(tint)
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.primary)
            Text(detail)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(scheme == .dark ? 0.07 : 0.045), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.primary.opacity(scheme == .dark ? 0.12 : 0.08), lineWidth: 0.75)
        }
    }

    private func permissionBadge(title: String, granted: Bool, settingsURL: String) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: granted ? "checkmark.circle.fill" : "clock")
                    .foregroundStyle(granted ? OrbitColors.accent(scheme) : .secondary)
                Text(title).font(.system(size: 13, weight: .semibold))
            }
            if granted {
                Text("Granted").font(.system(size: 11.5)).foregroundStyle(OrbitColors.accent(scheme))
            } else {
                Button("Open Settings") {
                    if let url = URL(string: settingsURL) {
                        NSWorkspace.shared.open(url)
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .background(Color.primary.opacity(scheme == .dark ? 0.07 : 0.045), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

private struct OrbitAmbientBackdrop: View {
    @Environment(\.colorScheme) private var scheme
    let rotation: Double
    let page: Int

    var body: some View {
        GeometryReader { proxy in
            let accent = page % 2 == 0 ? OrbitColors.brandTeal : OrbitColors.brandBlue
            ZStack {
                RadialGradient(
                    colors: [accent.opacity(scheme == .dark ? 0.18 : 0.11), .clear],
                    center: .topTrailing,
                    startRadius: 20,
                    endRadius: 380
                )
                .offset(x: 90, y: -70)

                Ellipse()
                    .stroke(OrbitColors.brandTeal.opacity(scheme == .dark ? 0.14 : 0.10), lineWidth: 1.2)
                    .frame(width: proxy.size.width * 0.92, height: proxy.size.height * 0.44)
                    .rotationEffect(.degrees(-18 + rotation * 0.04))
                    .offset(y: proxy.size.height * 0.36)
            }
        }
    }
}

private struct AnimatedWaveformBar: View {
    let phase: Double
    let tint: Color

    var body: some View {
        HStack(alignment: .bottom, spacing: 4) {
            ForEach(0..<36, id: \.self) { index in
                let base = abs(sin(Double(index) * 0.42))
                let height = 10 + (phase > 0.5 ? (1.0 - base * 0.5) : base) * 32
                Capsule()
                    .fill(tint.opacity(0.28 + base * 0.42))
                    .frame(maxWidth: .infinity)
                    .frame(height: height)
            }
        }
    }
}

private struct AnimatedWindowSnapMockup: View {
    let isRight: Bool
    let tint: Color

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.primary.opacity(0.05))
                    .overlay {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(Color.primary.opacity(0.18), lineWidth: 1)
                    }

                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(tint.opacity(0.24))
                    .overlay {
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .stroke(tint.opacity(0.55), lineWidth: 1.2)
                    }
                    .frame(width: w * 0.46, height: h - 14)
                    .offset(x: isRight ? w * 0.54 - 7 : 7, y: 7)
            }
        }
    }
}

private struct AnimatedSwitcherMockup: View {
    let shifted: Bool
    let tint: Color

    var body: some View {
        HStack(spacing: 12) {
            ForEach(0..<3, id: \.self) { idx in
                let active = (idx == (shifted ? 2 : 1))
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(active ? tint.opacity(0.24) : Color.primary.opacity(0.06))
                    .overlay {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(active ? tint.opacity(0.75) : Color.primary.opacity(0.14), lineWidth: active ? 1.5 : 1)
                    }
                    .frame(width: 66, height: 66)
                    .scaleEffect(active ? 1.12 : 0.96)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 26)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

private struct OnboardingCTAStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let prominent: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(prominent ? Color.white : Color.primary)
            .padding(.horizontal, prominent ? 20 : 15)
            .padding(.vertical, 6.5)
            .background(
                prominent ? OrbitColors.controlAccent : Color.primary.opacity(0.09),
                in: RoundedRectangle(cornerRadius: OrbitTheme.Radius.button, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: OrbitTheme.Radius.button, style: .continuous)
                    .stroke(prominent ? Color.white.opacity(0.16) : Color.primary.opacity(0.12), lineWidth: 0.75)
            }
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.975 : 1)
            .opacity(configuration.isPressed ? 0.88 : 1)
            .animation(reduceMotion ? nil : OrbitTheme.Motion.quick, value: configuration.isPressed)
    }
}

func featureDisplayName(_ feature: OrbitFeature) -> String {
    switch feature {
    case .basicMonitoring: "Basic CPU & RAM monitoring"
    case .advancedMonitoring: "Advanced monitoring & per-core views"
    case .menuBarWidgets: "Menu-bar indicators & popover"
    case .historicalAnalytics: "Historical analytics & trends"
    case .advancedProcessInsights: "Detailed process insights"
    case .applicationSwitching: "Application switching"
    case .windowSwitching: "Individual window switching"
    case .basicSnapping: "Basic window snapping"
    case .customLayouts: "Custom visual window layouts"
    case .clipboardHistory: "Basic local clipboard history"
    case .advancedClipboard: "Extended clipboard management"
    case .networkMonitoring: "Live network monitoring"
    case .networkHistory: "Network traffic history"
    case .batteryAnalytics: "Battery & power analytics"
    case .basicStorage: "Basic storage overview"
    case .advancedStorage: "Advanced disk analysis & cleanup"
    case .extendedCustomization: "Extended customization options"
    }
}
