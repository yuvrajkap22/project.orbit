import AppKit
import ApplicationServices
import CoreGraphics
import OrbitCore

/// Applies real window snapping and custom zone layouts via public Accessibility (`AXUIElement`) APIs.
/// Respects display visible frames, target window's screen, strict AX matching, and never targets ORBIT itself.
@MainActor
enum WindowManagementService {
    @discardableResult
    static func applySnap(
        _ action: WindowSnapAction,
        targetApp: NSRunningApplication?,
        gap: CGFloat
    ) -> WindowManagementOutcome {
        applyNormalizedRect(action.normalizedRect, label: action.rawValue, targetApp: targetApp, gap: gap)
    }

    @discardableResult
    static func applyZone(
        _ zone: LayoutZone,
        targetApp: NSRunningApplication?,
        gap: CGFloat
    ) -> WindowManagementOutcome {
        applyNormalizedRect(zone.normalizedRect, label: zone.name, targetApp: targetApp, gap: gap)
    }

    private static func applyNormalizedRect(
        _ normalizedRect: CGRect,
        label: String,
        targetApp: NSRunningApplication?,
        gap: CGFloat
    ) -> WindowManagementOutcome {
        guard AXIsProcessTrusted() else {
            return .requiresAccessibility
        }
        guard let resolvedApp = resolveTargetApp(targetApp) else {
            return .noTargetApp
        }
        guard let primaryHeight = NSScreen.screens.first?.frame.height else {
            return .noWindowsOnScreen
        }
        guard let axWindow = focusedOrMainAXWindow(for: resolvedApp.processIdentifier) else {
            return .noFocusedWindow
        }

        let screens = NSScreen.screens
        let screenFrames = screens.map(\.frame)
        let targetScreen: NSScreen? = {
            if let axFrame = readAXFrame(axWindow) {
                let appKitFrame = WindowSnapMath.axToAppKit(rect: axFrame, primaryScreenHeight: primaryHeight)
                if let idx = WindowSnapMath.bestScreenIndex(forAppKitRect: appKitFrame, screenFrames: screenFrames) {
                    return screens[idx]
                }
            }
            return NSScreen.main ?? screens.first
        }()
        guard let screen = targetScreen else {
            return .noWindowsOnScreen
        }

        let appKitTarget = WindowSnapMath.frame(normalizedTopLeft: normalizedRect, in: screen.visibleFrame, gap: gap)
        let axRect = WindowSnapMath.appKitToAX(rect: appKitTarget, primaryScreenHeight: primaryHeight)
        let applied = applyAXRect(axRect, to: axWindow)
        if applied {
            WindowSnapPreviewOverlay.shared.show(targetFrame: appKitTarget, label: label)
        }
        return applied ? .applied(count: 1) : .unmatchedWindows(skipped: 1)
    }

    /// Assigns on-screen windows belonging to the target window's display across the layout's zones.
    /// Never moves windows from other monitors and never falls back to an unmatched `axWindows.first`.
    @discardableResult
    static func applyLayout(
        _ layout: WindowLayoutPreset,
        targetApp: NSRunningApplication?,
        windows: [DiscoveredWindow],
        gap: CGFloat
    ) -> WindowManagementOutcome {
        guard AXIsProcessTrusted() else {
            return .requiresAccessibility
        }
        guard !layout.zones.isEmpty else {
            return .noWindowsOnScreen
        }
        guard let resolvedApp = resolveTargetApp(targetApp) else {
            return .noTargetApp
        }
        let screens = NSScreen.screens
        guard let primaryHeight = screens.first?.frame.height, !screens.isEmpty else {
            return .noWindowsOnScreen
        }
        let screenFrames = screens.map(\.frame)

        guard let targetAXWindow = focusedOrMainAXWindow(for: resolvedApp.processIdentifier),
              let targetAXFrame = readAXFrame(targetAXWindow) else {
            return .noFocusedWindow
        }
        let targetAppKitFrame = WindowSnapMath.axToAppKit(rect: targetAXFrame, primaryScreenHeight: primaryHeight)
        guard let targetScreenIndex = WindowSnapMath.bestScreenIndex(
            forAppKitRect: targetAppKitFrame,
            screenFrames: screenFrames
        ) else {
            return .noWindowsOnScreen
        }
        let screen = screens[targetScreenIndex]

        let descriptors = windows.map(\.descriptor)
        let onScreenIndices = WindowSnapMath.windowsOnScreen(
            descriptors: descriptors,
            targetScreenIndex: targetScreenIndex,
            screenFrames: screenFrames,
            primaryScreenHeight: primaryHeight,
            selfPID: getpid()
        )
        guard !onScreenIndices.isEmpty else {
            return .noWindowsOnScreen
        }

        let candidates = onScreenIndices.map { windows[$0] }
        var placed = 0
        var skipped = 0

        for (index, zone) in layout.zones.enumerated() {
            guard index < candidates.count else { break }
            let win = candidates[index].descriptor
            let appKitRect = WindowSnapMath.frame(for: zone, in: screen.visibleFrame, gap: gap)
            let axRect = WindowSnapMath.appKitToAX(rect: appKitRect, primaryScreenHeight: primaryHeight)

            let appElement = AXUIElementCreateApplication(win.pid)
            var windowsRef: CFTypeRef?
            guard AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsRef) == .success,
                  let axWindows = windowsRef as? [AXUIElement],
                  let axWin = matchAXWindow(for: win, in: axWindows) else {
                skipped += 1
                continue
            }

            if applyAXRect(axRect, to: axWin) {
                placed += 1
            } else {
                skipped += 1
            }
        }
        if placed == 0 && skipped > 0 {
            return .unmatchedWindows(skipped: skipped)
        }
        return .applied(count: placed)
    }

    private static func resolveTargetApp(_ preferred: NSRunningApplication?) -> NSRunningApplication? {
        let selfPID = getpid()
        if let front = NSWorkspace.shared.frontmostApplication,
           front.activationPolicy == .regular,
           !front.isTerminated,
           front.processIdentifier != selfPID {
            return front
        }
        if let preferred,
           preferred.activationPolicy == .regular,
           !preferred.isTerminated,
           preferred.processIdentifier != selfPID {
            return preferred
        }
        return nil
    }

    /// Reads the focused window first, falling back to `kAXMainWindowAttribute` only (never `kAXWindowsAttribute.first`).
    private static func focusedOrMainAXWindow(for pid: pid_t) -> AXUIElement? {
        let appElement = AXUIElementCreateApplication(pid)
        var focusedRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(appElement, kAXFocusedWindowAttribute as CFString, &focusedRef) == .success,
           let focused = focusedRef {
            return (focused as! AXUIElement)
        }
        var mainRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(appElement, kAXMainWindowAttribute as CFString, &mainRef) == .success,
           let main = mainRef {
            return (main as! AXUIElement)
        }
        return nil
    }

    private static func applyAXRect(_ axRect: CGRect, to axWindow: AXUIElement) -> Bool {
        var pos = axRect.origin
        var size = axRect.size
        guard let posVal = AXValueCreate(.cgPoint, &pos),
              let sizeVal = AXValueCreate(.cgSize, &size) else {
            return false
        }
        // Set size first, then position, then size again so constrained windows land cleanly inside bounds.
        let s1 = AXUIElementSetAttributeValue(axWindow, kAXSizeAttribute as CFString, sizeVal)
        let p1 = AXUIElementSetAttributeValue(axWindow, kAXPositionAttribute as CFString, posVal)
        _ = AXUIElementSetAttributeValue(axWindow, kAXSizeAttribute as CFString, sizeVal)
        return s1 == .success || p1 == .success
    }

    private static func matchAXWindow(for target: SwitchableWindowDescriptor, in axWindows: [AXUIElement]) -> AXUIElement? {
        let titles: [String?] = axWindows.map { candidate in
            var titleRef: CFTypeRef?
            guard AXUIElementCopyAttributeValue(candidate, kAXTitleAttribute as CFString, &titleRef) == .success else {
                return nil
            }
            return titleRef as? String
        }
        let bounds: [CGRect?] = axWindows.map { readAXFrame($0) }
        guard let idx = WindowSnapMath.matchWindowIndex(
            targetTitle: target.rawTitle,
            hasDistinctTitle: target.hasDistinctTitle,
            targetBounds: target.bounds,
            candidateTitles: titles,
            candidateBounds: bounds
        ) else {
            return nil
        }
        return axWindows[idx]
    }

    private static func readAXFrame(_ element: AXUIElement) -> CGRect? {
        var posRef: CFTypeRef?
        var sizeRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &posRef) == .success,
              AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &sizeRef) == .success,
              let posVal = posRef,
              let sizeVal = sizeRef else {
            return nil
        }
        var pt = CGPoint.zero
        var sz = CGSize.zero
        guard AXValueGetValue(posVal as! AXValue, .cgPoint, &pt),
              AXValueGetValue(sizeVal as! AXValue, .cgSize, &sz) else {
            return nil
        }
        return CGRect(origin: pt, size: sz)
    }
}
