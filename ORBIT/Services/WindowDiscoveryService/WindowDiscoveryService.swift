import AppKit
import ApplicationServices
import CoreGraphics
import ScreenCaptureKit
import OrbitCore

struct DiscoveredWindow: Identifiable {
    let descriptor: SwitchableWindowDescriptor
    let appIcon: NSImage?
    var id: UInt32 { descriptor.id }
}

/// Discovers individual application windows via public `CGWindowListCopyWindowInfo`,
/// enriches titles and raises/closes windows via Accessibility (`AXUIElement`) when permitted,
/// and captures optional thumbnails via `ScreenCaptureKit` ONLY when Screen Recording is already granted.
@MainActor
enum WindowDiscoveryService {
    static func discoverWindows(
        mruRankProvider: (pid_t) -> Int,
        config: WindowSwitcherConfiguration,
        query: String = ""
    ) -> [DiscoveredWindow] {
        let options: CGWindowListOption = config.includeOffScreenWindows
            ? [.optionAll, .excludeDesktopElements]
            : [.optionOnScreenOnly, .excludeDesktopElements]
        guard let rawList = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return []
        }

        let excluded = Set(config.excludedBundleIdentifiers)
        let axTrusted = AXIsProcessTrusted()

        var appByPID: [pid_t: NSRunningApplication] = [:]
        for app in NSWorkspace.shared.runningApplications where !app.isTerminated {
            appByPID[app.processIdentifier] = app
        }

        var descriptors: [SwitchableWindowDescriptor] = []
        for (zIndex, entry) in rawList.enumerated() {
            guard let windowNumber = (entry[kCGWindowNumber as String] as? NSNumber)?.uint32Value,
                  let ownerPID = (entry[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value,
                  let layer = (entry[kCGWindowLayer as String] as? NSNumber)?.intValue else {
                continue
            }
            let alpha = (entry[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 1.0
            let isOnScreen = (entry[kCGWindowIsOnscreen as String] as? NSNumber)?.boolValue ?? false
            var bounds = CGRect.zero
            if let boundsDict = entry[kCGWindowBounds as String] as? [String: Any] {
                bounds = CGRect(dictionaryRepresentation: boundsDict as CFDictionary) ?? .zero
            }

            let app = appByPID[ownerPID]
            let isRegular = app?.activationPolicy == .regular
            let bundleID = app?.bundleIdentifier

            let appName = app?.localizedName
                ?? (entry[kCGWindowOwnerName as String] as? String)
                ?? "Application"
            let rawTitle = (entry[kCGWindowName as String] as? String) ?? ""

            guard SwitcherLogic.isCandidateWindow(
                layer: layer,
                alpha: alpha,
                bounds: bounds,
                ownerPID: ownerPID,
                selfPID: -1,
                isRegularApp: isRegular,
                bundleIdentifier: bundleID,
                excludedBundleIDs: excluded,
                isOnScreen: isOnScreen,
                includeOffScreen: config.includeOffScreenWindows,
                rawTitle: rawTitle
            ) else {
                continue
            }

            descriptors.append(
                SwitchableWindowDescriptor(
                    id: windowNumber,
                    pid: ownerPID,
                    appName: appName,
                    bundleIdentifier: bundleID,
                    rawTitle: rawTitle,
                    bounds: bounds,
                    isOnScreen: isOnScreen,
                    zOrderIndex: zIndex,
                    appLastActiveRank: mruRankProvider(ownerPID)
                )
            )
        }

        // Enrich missing titles via Accessibility when granted (never prompts!).
        if axTrusted {
            let titlesByPID = fetchAXTitles(pids: Set(descriptors.filter { !$0.hasDistinctTitle }.map(\.pid)))
            descriptors = descriptors.map { win in
                guard !win.hasDistinctTitle,
                      let candidates = titlesByPID[win.pid],
                      let matched = matchTitle(for: win, in: candidates) else {
                    return win
                }
                return SwitchableWindowDescriptor(
                    id: win.id,
                    pid: win.pid,
                    appName: win.appName,
                    bundleIdentifier: win.bundleIdentifier,
                    rawTitle: matched,
                    bounds: win.bounds,
                    isOnScreen: win.isOnScreen,
                    zOrderIndex: win.zOrderIndex,
                    appLastActiveRank: win.appLastActiveRank
                )
            }
        }

        let sorted = SwitcherLogic.filterAndSortWindows(
            descriptors,
            query: query,
            sortOrder: config.sortOrder,
            excludedBundleIDs: excluded
        )

        return sorted.map { win in
            DiscoveredWindow(descriptor: win, appIcon: appByPID[win.pid]?.icon)
        }
    }

    static func activate(window: SwitchableWindowDescriptor) -> Bool {
        guard let app = NSRunningApplication(processIdentifier: window.pid), !app.isTerminated else {
            return false
        }
        if app.isHidden {
            app.unhide()
        }

        NSApp.yieldActivation(to: app)
        if AXIsProcessTrusted() {
            let appElement = AXUIElementCreateApplication(window.pid)
            if let axWindow = findAXWindow(for: window, in: appElement) {
                var minimizedRef: CFTypeRef?
                if AXUIElementCopyAttributeValue(axWindow, kAXMinimizedAttribute as CFString, &minimizedRef) == .success,
                   (minimizedRef as? Bool) == true {
                    AXUIElementSetAttributeValue(axWindow, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
                }
                AXUIElementSetAttributeValue(appElement, kAXMainWindowAttribute as CFString, axWindow)
                AXUIElementPerformAction(axWindow, kAXRaiseAction as CFString)
            }
        }
        let ok = app.activate(options: [.activateAllWindows])
        if !ok, let url = app.bundleURL {
            let openConfig = NSWorkspace.OpenConfiguration()
            openConfig.activates = true
            openConfig.addsToRecentItems = false
            NSWorkspace.shared.openApplication(at: url, configuration: openConfig) { _, error in
                if let error {
                    OrbitLogger.switcher.warning("Window fallback activation failed: \(error.localizedDescription, privacy: .public)")
                }
            }
            return true
        }
        return ok
    }

    static func close(window: SwitchableWindowDescriptor) -> Bool {
        guard AXIsProcessTrusted() else { return false }
        let appElement = AXUIElementCreateApplication(window.pid)
        guard let axWindow = findAXWindow(for: window, in: appElement) else { return false }
        var closeButtonRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(axWindow, kAXCloseButtonAttribute as CFString, &closeButtonRef) == .success,
              let closeButton = closeButtonRef else {
            return false
        }
        // swiftlint:disable:next force_cast
        return AXUIElementPerformAction(closeButton as! AXUIElement, kAXPressAction as CFString) == .success
    }

    /// Captures live window thumbnails off the main actor via `ScreenCaptureKit` strictly when Screen Recording
    /// permission is already granted (`CGPreflightScreenCaptureAccess()`). Never triggers a prompt.
    static func captureThumbnails(
        windowIDs: [UInt32],
        maxWidth: Int = 520,
        maxHeight: Int = 325
    ) async -> [UInt32: NSImage] {
        guard !windowIDs.isEmpty, CGPreflightScreenCaptureAccess() else {
            return [:]
        }
        let targetSet = Set(windowIDs.prefix(20))
        let cgPairs = await captureCGImages(targetIDs: targetSet, maxWidth: maxWidth, maxHeight: maxHeight)
        var result: [UInt32: NSImage] = [:]
        result.reserveCapacity(cgPairs.count)
        for (id, cgImage) in cgPairs {
            result[id] = NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
        }
        return result
    }

    private nonisolated static func captureCGImages(
        targetIDs: Set<UInt32>,
        maxWidth: Int,
        maxHeight: Int
    ) async -> [(UInt32, CGImage)] {
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: false)
            let eligible = content.windows.filter { scWindow in
                guard targetIDs.contains(scWindow.windowID) else { return false }
                return !SwitcherLogic.isPhantomBackingWindow(
                    isOnScreen: scWindow.isOnScreen,
                    bounds: scWindow.frame,
                    rawTitle: scWindow.title ?? ""
                )
            }
            var pairs: [(UInt32, CGImage)] = []
            pairs.reserveCapacity(eligible.count)
            // Capture off-main into Sendable CGImages before wrapping as NSImage on @MainActor.
            for scWindow in eligible {
                if Task.isCancelled { break }
                let filter = SCContentFilter(desktopIndependentWindow: scWindow)
                let cfg = SCStreamConfiguration()
                let aspect = scWindow.frame.height > 0 ? scWindow.frame.width / scWindow.frame.height : 1.6
                let width = max(140, min(maxWidth, Int((Double(maxHeight) * aspect).rounded())))
                cfg.width = width
                cfg.height = max(88, min(maxHeight, Int((Double(width) / max(aspect, 0.5)).rounded())))
                cfg.showsCursor = false
                if let cgImage = try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: cfg),
                   cgImage.width > 16,
                   cgImage.height > 16 {
                    pairs.append((scWindow.windowID, cgImage))
                }
            }
            return pairs
        } catch {
            OrbitLogger.switcher.debug("ScreenCaptureKit thumbnail capture skipped: \(error.localizedDescription, privacy: .public)")
            return []
        }
    }

    // MARK: - Accessibility helpers

    private static func findAXWindow(for target: SwitchableWindowDescriptor, in appElement: AXUIElement) -> AXUIElement? {
        var windowsRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsRef) == .success,
              let axWindows = windowsRef as? [AXUIElement] else {
            return nil
        }

        // 1. Exact title match when available.
        if target.hasDistinctTitle {
            for candidate in axWindows {
                var titleRef: CFTypeRef?
                if AXUIElementCopyAttributeValue(candidate, kAXTitleAttribute as CFString, &titleRef) == .success,
                   let title = titleRef as? String,
                   title == target.rawTitle {
                    return candidate
                }
            }
        }

        // 2. Match by closest window frame position & size.
        var best: AXUIElement?
        var bestDistance = CGFloat.greatestFiniteMagnitude
        for candidate in axWindows {
            if let rect = axWindowFrame(candidate) {
                let dist = abs(rect.origin.x - target.bounds.origin.x)
                    + abs(rect.origin.y - target.bounds.origin.y)
                    + abs(rect.width - target.bounds.width)
                    + abs(rect.height - target.bounds.height)
                if dist < bestDistance {
                    bestDistance = dist
                    best = candidate
                }
            }
        }
        return bestDistance < 24 ? best : axWindows.first
    }

    private static func fetchAXTitles(pids: Set<pid_t>) -> [pid_t: [(title: String, frame: CGRect)]] {
        var map: [pid_t: [(title: String, frame: CGRect)]] = [:]
        for pid in pids {
            let appElement = AXUIElementCreateApplication(pid)
            var windowsRef: CFTypeRef?
            guard AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsRef) == .success,
                  let axWindows = windowsRef as? [AXUIElement] else {
                continue
            }
            var entries: [(String, CGRect)] = []
            for win in axWindows {
                var titleRef: CFTypeRef?
                guard AXUIElementCopyAttributeValue(win, kAXTitleAttribute as CFString, &titleRef) == .success,
                      let title = titleRef as? String,
                      !title.isEmpty else {
                    continue
                }
                entries.append((title, axWindowFrame(win) ?? .zero))
            }
            if !entries.isEmpty {
                map[pid] = entries
            }
        }
        return map
    }

    private static func matchTitle(for win: SwitchableWindowDescriptor, in entries: [(title: String, frame: CGRect)]) -> String? {
        var bestTitle: String?
        var bestDistance = CGFloat.greatestFiniteMagnitude
        for entry in entries where entry.frame != .zero {
            let dist = abs(entry.frame.origin.x - win.bounds.origin.x)
                + abs(entry.frame.origin.y - win.bounds.origin.y)
                + abs(entry.frame.width - win.bounds.width)
                + abs(entry.frame.height - win.bounds.height)
            if dist < bestDistance {
                bestDistance = dist
                bestTitle = entry.title
            }
        }
        return bestDistance < 24 ? bestTitle : nil
    }

    private static func axWindowFrame(_ element: AXUIElement) -> CGRect? {
        var posRef: CFTypeRef?
        var sizeRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &posRef) == .success,
              AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &sizeRef) == .success,
              let posVal = posRef,
              let sizeVal = sizeRef else {
            return nil
        }
        var point = CGPoint.zero
        var size = CGSize.zero
        // swiftlint:disable force_cast
        guard AXValueGetValue(posVal as! AXValue, .cgPoint, &point),
              AXValueGetValue(sizeVal as! AXValue, .cgSize, &size) else {
            return nil
        }
        // swiftlint:enable force_cast
        return CGRect(origin: point, size: size)
    }
}
