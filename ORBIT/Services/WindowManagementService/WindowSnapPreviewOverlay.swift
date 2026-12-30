import AppKit
import SwiftUI
import OrbitCore

/// Lightweight, click-through translucent snap preview overlay styled in `Orbit Bento`.
/// Gives immediate visual feedback whenever a global hotkey or popover action snaps a window.
@MainActor
final class WindowSnapPreviewOverlay {
    static let shared = WindowSnapPreviewOverlay()

    private var window: NSWindow?
    private var dismissWorkItem: DispatchWorkItem?
    private var generation = 0

    private init() {}

    func show(targetFrame appKitFrame: CGRect, label: String? = nil) {
        let speedScale = OrbitAnimationSpeed.from(
            storedValue: UserDefaults.standard.string(forKey: OrbitPreferenceKey.animationSpeed)
        ).durationScale
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            || OrbitMotionPreference.from(
                storedValue: UserDefaults.standard.string(forKey: OrbitPreferenceKey.motionPreference)
            ) == .reduced
            || speedScale == 0

        guard speedScale > 0 else { return }

        generation &+= 1
        let activeGen = generation
        dismissWorkItem?.cancel()

        let panel = ensureWindow()
        let isDark = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let scheme: ColorScheme = isDark ? .dark : .light
        panel.contentView = NSHostingView(
            rootView: SnapPreviewContentView(label: label, scheme: scheme)
        )

        let startFrame = reduceMotion
            ? appKitFrame
            : appKitFrame.insetBy(dx: 16, dy: 16)

        panel.setFrame(startFrame, display: true)
        panel.alphaValue = 0
        panel.orderFrontRegardless()

        let enterDuration = reduceMotion ? 0.10 : max(0.12, 0.19 * speedScale)
        let holdDuration = reduceMotion ? 0.14 : max(0.12, 0.18 * speedScale)
        let exitDuration = reduceMotion ? 0.14 : max(0.14, 0.22 * speedScale)

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = enterDuration
            ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1, 0.36, 1)
            panel.animator().alphaValue = 1
            if !reduceMotion {
                panel.animator().setFrame(appKitFrame, display: true)
            }
        }

        let work = DispatchWorkItem { [weak self, weak panel] in
            guard let self, let panel, self.generation == activeGen else { return }
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = exitDuration
                ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1, 0.36, 1)
                panel.animator().alphaValue = 0
            }, completionHandler: { [weak self, weak panel] in
                Task { @MainActor in
                    guard let self, let panel, self.generation == activeGen else { return }
                    panel.orderOut(nil)
                }
            })
        }
        dismissWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + enterDuration + holdDuration, execute: work)
    }

    private func ensureWindow() -> NSWindow {
        if let existing = window {
            return existing
        }
        let w = NSWindow(
            contentRect: .zero,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        w.isOpaque = false
        w.backgroundColor = .clear
        w.hasShadow = false
        w.ignoresMouseEvents = true
        w.level = .floating
        w.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle, .fullScreenAuxiliary]
        w.isReleasedWhenClosed = false
        window = w
        return w
    }
}

private struct SnapPreviewContentView: View {
    let label: String?
    let scheme: ColorScheme

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(OrbitColors.primaryIndigo(scheme).opacity(scheme == .dark ? 0.16 : 0.10))
                .overlay {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(OrbitColors.primaryIndigo(scheme).opacity(0.68), lineWidth: 2)
                }

            if let label, !label.isEmpty {
                Text(label)
                    .font(OrbitTypography.body.weight(.semibold))
                    .foregroundStyle(OrbitColors.primaryInk(scheme))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(OrbitColors.cardSurface(scheme).opacity(0.94), in: Capsule())
                    .overlay {
                        Capsule().strokeBorder(OrbitColors.primaryIndigo(scheme).opacity(0.45), lineWidth: 1)
                    }
            }
        }
        .padding(1)
    }
}
