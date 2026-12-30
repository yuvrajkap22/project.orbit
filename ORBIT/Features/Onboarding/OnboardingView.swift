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
    @AppStorage(OrbitPreferenceKey.featureNetworkEnabled) private var featureNetworkEnabled = true
    @AppStorage(OrbitPreferenceKey.featureBatteryEnabled) private var featureBatteryEnabled = true
    @AppStorage(OrbitPreferenceKey.featureStorageEnabled) private var featureStorageEnabled = true

    @State private var page = 0
    @State private var movingForward = true
    @State private var orbitalRotation: Double = 0
    @State private var pulseActive = false
    @State private var menuBarPreviewStage = 2
    @State private var snapStep = 0
    @State private var switcherIndex = 1
    @State private var waveTick: Double = 0
    let onFinish: () -> Void

    private let totalPages = 9
    private let slideCurve = Animation.timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.24)

    var body: some View {
        ZStack {
            // Flat Orbit Bento solid surface (no glassmorphism/blur)
            OrbitColors.cardSurface(scheme)

            // Signature ORBIT ambient orbital rings (subtle, unmistakably ORBIT — never generic grey)
            OrbitAmbientBackdrop(rotation: orbitalRotation, page: page)
                .allowsHitTesting(false)

            VStack(spacing: 0) {
                // Distinct top bar: ORBIT eyebrow pill left, crisp close button right
                HStack(spacing: 10) {
                    OrbitMark(size: 22, style: .fullColor)
                    Text("Orbit")
                        .font(OrbitTypography.body.weight(.bold))
                        .tracking(0.8)
                        .foregroundStyle(.primary)
                    Text("·")
                        .foregroundStyle(.tertiary)
                    Text(slideCategory)
                        .font(OrbitTypography.caption.weight(.medium))
                        .foregroundStyle(OrbitColors.controlAccent)
                    Spacer()
                    Button(action: onFinish) {
                        Image(systemName: "xmark")
                            .font(.system(size: OrbitIconScale.small, weight: .bold))
                            .foregroundStyle(OrbitColors.secondaryInk(scheme))
                            .frame(width: 32, height: 32)
                            .background(OrbitColors.subtleWell(scheme), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close onboarding and open Orbit")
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
                    case 4: clipboardSlide
                    case 5: switcherSlide
                    case 6: windowManagerSlide
                    case 7: permissionsSlide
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
                            .font(.system(size: OrbitIconScale.regular, weight: .semibold))
                            .foregroundStyle(page > 0 ? OrbitColors.primaryInk(scheme) : OrbitColors.secondaryInk(scheme).opacity(0.45))
                            .frame(width: 32, height: 32)
                            .background(OrbitColors.subtleWell(scheme), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(page == 0)
                    .accessibilityLabel("Previous step")

                    Spacer()

                    HStack(spacing: 8) {
                        ForEach(0..<totalPages, id: \.self) { index in
                            Button {
                                goTo(index)
                            } label: {
                                Capsule()
                                    .fill(index == page ? OrbitColors.primaryIndigo(scheme) : OrbitColors.surfaceMuted(scheme))
                                    .frame(width: index == page ? 24 : 8, height: 8)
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
                                    .font(.system(size: OrbitIconScale.small, weight: .bold))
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
        .frame(width: 780, height: 500)
        .clipShape(RoundedRectangle(cornerRadius: OrbitTheme.Radius.window, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: OrbitTheme.Radius.window, style: .continuous)
                .strokeBorder(OrbitColors.hairline(scheme), lineWidth: 1)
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
            withAnimation(slideCurve) {
                orbitalRotation = 18
                pulseActive = true
                waveTick = 1
            }
        }
        .task(id: reduceMotion) {
            guard !reduceMotion else { return }
            // Lightweight showcase loop active ONLY while Onboarding is visible.
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(1250))
                guard !Task.isCancelled else { break }
                withAnimation(OrbitMotion.resolve(systemReduceMotion: reduceMotion, kind: .transition)) {
                    switcherIndex = (switcherIndex + 1) % 3
                    snapStep = (snapStep + 1) % 4
                    waveTick = waveTick > 0.5 ? 0.0 : 1.0
                }
            }
        }
    }

    private var slideCategory: String {
        switch page {
        case 0: "Welcome"
        case 1: "Live Telemetry"
        case 2: "Menu Bar"
        case 3: "Optional Modules"
        case 4: "Clipboard History"
        case 5: "⌥ Tab"
        case 6: "Window Management"
        case 7: "Optional Permissions"
        default: "Ready"
        }
    }

    private var slideTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .asymmetric(
            insertion: .opacity.combined(with: .offset(y: 8)),
            removal: .opacity.combined(with: .offset(y: -8))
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
            }

            VStack(spacing: 8) {
                Text("Meet Orbit \(model.hostInfo.appVersion)")
                    .font(OrbitTypography.display)
                    .foregroundStyle(.primary)
                Text("One calm, native command center for your Apple Silicon Mac.")
                    .font(OrbitTypography.section)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 440)
            }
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
                    .font(OrbitTypography.display)
                Text("Per-core CPU, memory pressure, live swap, Metal GPU stats, and local SQLite history — zero fabricated numbers.")
                    .font(OrbitTypography.section)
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
                    .font(OrbitTypography.display)
                Text("Choose chip icons with live numbers, or keep everything tucked neatly behind the orbital icon.")
                    .font(OrbitTypography.section)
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
            .animation(OrbitMotion.resolve(systemReduceMotion: reduceMotion, kind: .transition), value: model.menuBarConfig)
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
                .font(OrbitTypography.caption.weight(active ? .semibold : .medium))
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
        VStack(spacing: 22) {
            VStack(spacing: 6) {
                Text("Choose your modules.")
                    .font(OrbitTypography.display)
                Text("Keep only what you use. Features turned off here stay hidden in the sidebar.")
                    .font(OrbitTypography.section)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 470)
            }

            HStack(alignment: .top, spacing: 14) {
                optionalModuleCard(
                    symbol: "wifi",
                    title: "Network",
                    detail: "Live ↓/↑ speeds & interfaces",
                    tint: OrbitColors.signal(scheme),
                    isOn: $featureNetworkEnabled
                )
                optionalModuleCard(
                    symbol: "battery.100percent.bolt",
                    title: "Battery & Power",
                    detail: "Health, energy & Keep Awake",
                    tint: OrbitColors.accent(scheme),
                    isOn: $featureBatteryEnabled
                )
                optionalModuleCard(
                    symbol: "internaldrive.fill",
                    title: "Disk Analyzer",
                    detail: "Safe scan & Trash cleanup",
                    tint: OrbitColors.warning(scheme),
                    isOn: $featureStorageEnabled
                )
            }
            .frame(height: 158)
        }
    }

    private var clipboardSlide: some View {
        let enabled = !model.clipboard.config.isPaused
        return HStack(spacing: 34) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Private clipboard\nhistory.")
                    .font(OrbitTypography.display)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Search copied text, links, and images stored strictly on this Mac. Password managers are skipped automatically.")
                    .font(OrbitTypography.body)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Toggle(
                    "Enable Clipboard History",
                    isOn: Binding(
                        get: { !model.clipboard.config.isPaused },
                        set: { model.clipboard.setPaused(!$0) }
                    )
                )
                .toggleStyle(.switch)
                .tint(OrbitColors.primaryIndigo(scheme))
                .font(OrbitTypography.body.weight(.semibold))
                .padding(.top, 4)
            }
            .frame(maxWidth: 270, alignment: .leading)

            VStack(spacing: 8) {
                ForEach(0..<3, id: \.self) { idx in
                    HStack(spacing: 10) {
                        Image(systemName: idx == 0 ? "link" : (idx == 1 ? "doc.text" : "photo"))
                            .font(.system(size: OrbitIconScale.regular, weight: .semibold))
                            .foregroundStyle(enabled ? OrbitColors.primaryIndigo(scheme) : .secondary)
                            .frame(width: 28, height: 28)
                            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        VStack(alignment: .leading, spacing: 3) {
                            RoundedRectangle(cornerRadius: 3)
                                .fill(Color.primary.opacity(idx == 0 && enabled ? 0.35 : 0.16))
                                .frame(width: idx == 1 ? 110 : 140, height: 7)
                            RoundedRectangle(cornerRadius: 3)
                                .fill(Color.primary.opacity(0.10))
                                .frame(width: 82, height: 5)
                        }
                        Spacer()
                    }
                    .padding(10)
                    .background(
                        (idx == (switcherIndex % 3) && enabled)
                            ? OrbitColors.primaryIndigo(scheme).opacity(0.12)
                            : Color.primary.opacity(0.045),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(
                                (idx == (switcherIndex % 3) && enabled) ? OrbitColors.primaryIndigo(scheme).opacity(0.45) : Color.primary.opacity(0.08),
                                lineWidth: 1
                            )
                    }
                }
            }
            .frame(width: 248)
            .opacity(enabled ? 1.0 : 0.5)
        }
    }

    private var switcherSlide: some View {
        HStack(spacing: 34) {
            VStack(alignment: .leading, spacing: 12) {
                OrbitKeycap(label: "⌥ ⇥")
                Text("Instant ⌥ Tab\nswitching.")
                    .font(OrbitTypography.display)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Hold ⌥ Tab to cycle apps or individual windows with live previews or crisp icons. Release to switch immediately.")
                    .font(OrbitTypography.body)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: 260, alignment: .leading)

            AnimatedSwitcherMockup(activeIndex: switcherIndex, tint: OrbitColors.primaryIndigo(scheme))
                .frame(width: 268, height: 170)
        }
    }

    private var windowManagerSlide: some View {
        HStack(spacing: 34) {
            AnimatedWindowSnapMockup(step: snapStep, tint: OrbitColors.accent(scheme))
                .frame(width: 270, height: 175)

            VStack(alignment: .leading, spacing: 12) {
                OrbitKeycap(label: "⌃ ⌥ →")
                Text("Clean window\nsnapping.")
                    .font(OrbitTypography.display)
                Text("Snap windows into halves, thirds, quarters, or custom layouts right from Settings → ⌥ Tab.")
                    .font(OrbitTypography.body)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: 250, alignment: .leading)
        }
    }

    private var permissionsSlide: some View {
        VStack(spacing: 18) {
            Image(systemName: "hand.raised.shield.fill")
                .font(.system(size: OrbitIconScale.hero))
                .foregroundStyle(OrbitColors.accent(scheme))

            VStack(spacing: 6) {
                Text("Optional permissions.")
                    .font(OrbitTypography.display)
                Text("Skip these anytime — CPU, RAM, GPU, network, battery, and storage all work with zero permissions.")
                    .font(OrbitTypography.section)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 470)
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
                    .font(.system(size: OrbitIconScale.hero))
                    .foregroundStyle(OrbitColors.accent(scheme))
            }

            Text("You're in orbit.")
                .font(OrbitTypography.display)
            Text("Everything is ready locally on your Mac.\nReplay this guide anytime from Settings → General.")
                .font(OrbitTypography.section)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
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
            .font(OrbitTypography.caption.weight(.medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color.primary.opacity(scheme == .dark ? 0.08 : 0.05), in: Capsule())
    }

    private func chipStat(_ symbol: String, _ value: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: symbol).font(.system(size: OrbitIconScale.regular, weight: .medium))
            Text(value).font(OrbitTypography.body.weight(.medium).monospacedDigit())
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
                    Image(systemName: symbol).font(.system(size: OrbitIconScale.large, weight: .medium))
                    Text(label).font(OrbitTypography.caption.weight(.bold)).foregroundStyle(.secondary)
                }
            }
            .frame(width: 78, height: 78)
            Text(valueText)
                .font(OrbitTypography.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(.secondary)
        }
    }

    private func spotlightTile(symbol: String, title: String, detail: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: OrbitIconScale.hero))
                .foregroundStyle(tint)
            Text(title)
                .font(OrbitTypography.body.weight(.semibold))
                .foregroundStyle(.primary)
            Text(detail)
                .font(OrbitTypography.caption)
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

    private func optionalModuleCard(symbol: String, title: String, detail: String, tint: Color, isOn: Binding<Bool>) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: symbol)
                    .font(.system(size: OrbitIconScale.large, weight: .semibold))
                    .foregroundStyle(isOn.wrappedValue ? tint : .secondary)
                    .frame(width: 34, height: 34)
                    .background((isOn.wrappedValue ? tint : Color.primary).opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                Spacer()
                Toggle(title, isOn: isOn)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .tint(OrbitColors.primaryIndigo(scheme))
            }
            Spacer(minLength: 0)
            Text(title)
                .font(OrbitTypography.body.weight(.semibold))
                .foregroundStyle(.primary)
            Text(detail)
                .font(OrbitTypography.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.primary.opacity(scheme == .dark ? 0.07 : 0.045), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(isOn.wrappedValue ? tint.opacity(0.45) : Color.primary.opacity(scheme == .dark ? 0.12 : 0.08), lineWidth: 1)
        }
    }

    private func permissionBadge(title: String, granted: Bool, settingsURL: String) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: granted ? "checkmark.circle.fill" : "clock")
                    .foregroundStyle(granted ? OrbitColors.accent(scheme) : .secondary)
                Text(title).font(OrbitTypography.body.weight(.semibold))
            }
            if granted {
                Text("Granted")
                    .font(OrbitTypography.caption.weight(.semibold))
                    .foregroundStyle(OrbitColors.onLimeInk)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 3.5)
                    .background(OrbitColors.lime(scheme), in: Capsule())
            } else {
                Button("Open Settings") {
                    if let url = URL(string: settingsURL) {
                        NSWorkspace.shared.open(url)
                    }
                }
                .buttonStyle(.plain)
                .font(OrbitTypography.caption.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(OrbitColors.primaryIndigo(scheme), in: Capsule())
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 16)
        .background(Color.primary.opacity(scheme == .dark ? 0.07 : 0.045), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.primary.opacity(scheme == .dark ? 0.12 : 0.08), lineWidth: 1)
        }
    }
}

private struct OrbitAmbientBackdrop: View {
    @Environment(\.colorScheme) private var scheme
    let rotation: Double
    let page: Int

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Ellipse()
                    .stroke(OrbitColors.periwinkle(scheme).opacity(scheme == .dark ? 0.18 : 0.28), lineWidth: 1)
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
    let step: Int
    let tint: Color

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height
            let pad: CGFloat = 8
            let frame: (x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat) = switch step % 4 {
            case 0: (pad, pad, (w - pad * 3) / 2, h - pad * 2)                       // Left half
            case 1: (w / 2 + pad / 2, pad, (w - pad * 3) / 2, h - pad * 2)           // Right half
            case 2: (w / 2 + pad / 2, pad, (w - pad * 3) / 2, (h - pad * 3) / 2)     // Top-right quarter
            default: (pad, pad, w - pad * 2, h - pad * 2)                            // Full
            }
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
                            .stroke(tint.opacity(0.65), lineWidth: 1.4)
                    }
                    .frame(width: frame.w, height: frame.h)
                    .offset(x: frame.x, y: frame.y)
            }
        }
    }
}

private struct AnimatedSwitcherMockup: View {
    let activeIndex: Int
    let tint: Color

    private let symbols = ["safari", "terminal.fill", "folder.fill"]

    var body: some View {
        HStack(spacing: 12) {
            ForEach(0..<3, id: \.self) { idx in
                let active = (idx == activeIndex % 3)
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(active ? tint.opacity(0.22) : Color.primary.opacity(0.06))
                    .overlay {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(active ? tint.opacity(0.85) : Color.primary.opacity(0.14), lineWidth: active ? 1.8 : 1)
                    }
                    .overlay {
                        Image(systemName: symbols[idx])
                            .font(.system(size: OrbitIconScale.hero, weight: .medium))
                            .foregroundStyle(active ? tint : .secondary)
                    }
                    .frame(width: 68, height: 68)
                    .scaleEffect(active ? 1.12 : 0.94)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 26)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

private struct OnboardingCTAStyle: ButtonStyle {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let prominent: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(OrbitTypography.body.weight(.semibold))
            .foregroundStyle(prominent ? Color.white : OrbitColors.primaryInk(scheme))
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
            .background(
                prominent ? OrbitColors.primaryIndigo(scheme) : OrbitColors.subtleWell(scheme),
                in: Capsule()
            )
            .overlay {
                if !prominent {
                    Capsule().strokeBorder(OrbitColors.hairline(scheme), lineWidth: 1)
                }
            }
            .opacity(configuration.isPressed ? 0.86 : 1)
            .animation(OrbitMotion.resolve(systemReduceMotion: reduceMotion, kind: .quick), value: configuration.isPressed)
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
