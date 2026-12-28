import AppKit
import ApplicationServices
import CoreGraphics
import OrbitCore

/// Applies real window snapping and custom zone layouts via public Accessibility (`AXUIElement`) APIs.
/// Respects display visible frames, window minimum constraints, and never targets ORBIT itself.
@MainActor
enum WindowManagementService {
    @discardableResult
    static func applySnap(_ action: WindowSnapAction, gap: CGFloat) -> Bool {
        guard AXIsProcessTrusted(),
              let targetApp = frontmostNonOrbitApp(),
              let screen = screenFor(pid: targetApp.processIdentifier) ?? NSScreen.main ?? NSScreen.screens.first else {
            return false
        }
        let targetFrame = WindowSnapMath.frame(for: action, in: screen.visibleFrame, gap: gap)
        return setFocusedWindowFrame(targetFrame, for: targetApp.processIdentifier)
    }

    @discardableResult
    static func applyZone(_ zone: LayoutZone, gap: CGFloat) -> Bool {
        guard AXIsProcessTrusted(),
              let targetApp = frontmostNonOrbitApp(),
              let screen = screenFor(pid: targetApp.processIdentifier) ?? NSScreen.main ?? NSScreen.screens.first else {
            return false
        }
        let targetFrame = WindowSnapMath.frame(for: zone, in: screen.visibleFrame, gap: gap)
        return setFocusedWindowFrame(targetFrame, for: targetApp.processIdentifier)
    }

    /// Assigns visible windows (frontmost first) across the layout's zones.
    @discardableResult
    static func applyLayout(_ layout: WindowLayoutPreset, windows: [DiscoveredWindow], gap: CGFloat) -> Int {
        guard AXIsProcessTrusted(),
              !layout.zones.isEmpty,
              let screen = NSScreen.main ?? NSScreen.screens.first else {
            return 0
        }
        let primaryHeight = NSScreen.screens.first?.frame.height ?? screen.frame.height
        let candidates = windows.filter { $0.descriptor.isOnScreen && $0.descriptor.pid != getpid() }
        var placed = 0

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
                continue
            }

            if applyAXRect(axRect, to: axWin) {
                placed += 1
            }
        }
        return placed
    }

    private static func frontmostNonOrbitApp() -> NSRunningApplication? {
        let selfPID = getpid()
        if let front = NSWorkspace.shared.frontmostApplication,
           front.activationPolicy == .regular,
           front.processIdentifier != selfPID {
            return front
        }
        return NSWorkspace.shared.runningApplications.first {
            $0.activationPolicy == .regular && !$0.isTerminated && !$0.isHidden && $0.processIdentifier != selfPID
        }
    }

    private static func screenFor(pid: pid_t) -> NSScreen? {
        let appElement = AXUIElementCreateApplication(pid)
        var focusedRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, kAXFocusedWindowAttribute as CFString, &focusedRef) == .success,
              let focused = focusedRef else {
            return nil
        }
        let axWin = focused as! AXUIElement
        guard let axFrame = readAXFrame(axWin),
              let primaryHeight = NSScreen.screens.first?.frame.height else {
            return nil
        }
        let appKitMidY = primaryHeight - axFrame.midY
        let point = NSPoint(x: axFrame.midX, y: appKitMidY)
        return NSScreen.screens.first { NSMouseInRect(point, $0.frame, false) }
    }

    private static func setFocusedWindowFrame(_ appKitRect: CGRect, for pid: pid_t) -> Bool {
        guard let primaryHeight = NSScreen.screens.first?.frame.height else { return false }
        let axRect = WindowSnapMath.appKitToAX(rect: appKitRect, primaryScreenHeight: primaryHeight)

        let appElement = AXUIElementCreateApplication(pid)
        var windowRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(appElement, kAXFocusedWindowAttribute as CFString, &windowRef) != .success {
            var windowsRef: CFTypeRef?
            guard AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsRef) == .success,
                  let first = (windowsRef as? [AXUIElement])?.first else {
                return false
            }
            windowRef = first
        }
        guard let target = windowRef else { return false }
        return applyAXRect(axRect, to: target as! AXUIElement)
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
        if target.hasDistinctTitle {
            for candidate in axWindows {
                var titleRef: CFTypeRef?
                if AXUIElementCopyAttributeValue(candidate, kAXTitleAttribute as CFString, &titleRef) == .success,
                   (titleRef as? String) == target.rawTitle {
                    return candidate
                }
            }
        }
        var best: AXUIElement?
        var bestDist = CGFloat.greatestFiniteMagnitude
        for candidate in axWindows {
            if let rect = readAXFrame(candidate) {
                let d = abs(rect.origin.x - target.bounds.origin.x)
                    + abs(rect.origin.y - target.bounds.origin.y)
                    + abs(rect.width - target.bounds.width)
                    + abs(rect.height - target.bounds.height)
                if d < bestDist {
                    bestDist = d
                    best = candidate
                }
            }
        }
        return bestDist < 24 ? best : axWindows.first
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
