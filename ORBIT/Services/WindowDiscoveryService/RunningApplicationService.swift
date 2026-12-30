import AppKit
import OrbitCore

struct SwitchableApplication: Identifiable, Sendable {
    let id: Int32
    let name: String
    let bundleIdentifier: String?
    let icon: NSImage?
    let lastActiveRank: Int
    let isHidden: Bool
    let isActive: Bool

    init(application: NSRunningApplication, lastActiveRank: Int) {
        self.id = application.processIdentifier
        self.name = application.localizedName ?? application.bundleIdentifier ?? "Unknown Application"
        self.bundleIdentifier = application.bundleIdentifier
        self.icon = application.icon
        self.lastActiveRank = lastActiveRank
        self.isHidden = application.isHidden
        self.isActive = application.isActive
    }
}

private final class ActivationObserverToken: @unchecked Sendable {
    private let token: any NSObjectProtocol
    init(token: any NSObjectProtocol) { self.token = token }
    deinit { NSWorkspace.shared.notificationCenter.removeObserver(token) }
}

/// Tracks running regular applications (excluding ORBIT) in live most-recently-used (MRU) order.
@MainActor
final class RunningApplicationService {
    private var mruOrder: [pid_t] = []
    private var lastActiveNonOrbitPID: pid_t?
    private var observerToken: ActivationObserverToken?

    init() {
        let selfPID = getpid()
        if let frontmost = NSWorkspace.shared.frontmostApplication {
            mruOrder = [frontmost.processIdentifier]
            if frontmost.processIdentifier != selfPID && frontmost.activationPolicy == .regular {
                lastActiveNonOrbitPID = frontmost.processIdentifier
            }
        }
        let token = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else {
                return
            }
            let pid = app.processIdentifier
            Task { @MainActor [weak self] in
                self?.recordActivation(pid: pid)
            }
        }
        observerToken = ActivationObserverToken(token: token)
    }

    func recordActivation(pid: pid_t) {
        guard pid > 0 else { return }
        mruOrder.removeAll { $0 == pid }
        mruOrder.insert(pid, at: 0)
        if mruOrder.count > 128 {
            mruOrder.removeLast(mruOrder.count - 128)
        }
        if pid != getpid(),
           let app = NSRunningApplication(processIdentifier: pid),
           app.activationPolicy == .regular,
           !app.isTerminated {
            lastActiveNonOrbitPID = pid
        }
    }

    /// Returns the most recently activated regular non-Orbit application still running,
    /// or `nil` if none has been activated yet (never picks an arbitrary background app).
    func lastActiveNonOrbitApplication() -> NSRunningApplication? {
        let selfPID = getpid()
        if let front = NSWorkspace.shared.frontmostApplication,
           front.processIdentifier != selfPID,
           front.activationPolicy == .regular,
           !front.isTerminated {
            return front
        }
        if let tracked = lastActiveNonOrbitPID,
           tracked != selfPID,
           let app = NSRunningApplication(processIdentifier: tracked),
           app.activationPolicy == .regular,
           !app.isTerminated {
            return app
        }
        for pid in mruOrder where pid != selfPID {
            if let app = NSRunningApplication(processIdentifier: pid),
               app.activationPolicy == .regular,
               !app.isTerminated {
                lastActiveNonOrbitPID = pid
                return app
            }
        }
        return nil
    }

    func mruRank(for pid: pid_t) -> Int {
        if let idx = mruOrder.firstIndex(of: pid) {
            return idx
        }
        return 10_000
    }

    func runningApplications(
        sortOrder: SwitcherSortOrder = .recentlyUsed,
        excludedBundleIDs: Set<String> = []
    ) -> [SwitchableApplication] {
        let selfPID = getpid()
        let selfHasVisibleWindow = NSApp.windows.contains { window in
            guard window.isVisible, !(window is NSPanel), window.canBecomeMain else { return false }
            guard window.frame.width > 0 && window.frame.height > 0 else { return false }
            let className = NSStringFromClass(type(of: window))
            return !className.contains("NSStatusBarWindow") && !className.contains("Popover")
        }
        let apps = NSWorkspace.shared.runningApplications
            .filter { app in
                let isSelf = app.processIdentifier == selfPID
                guard !app.isTerminated,
                      app.activationPolicy == .regular,
                      !(app.bundleIdentifier.map { excludedBundleIDs.contains($0) } ?? false) else {
                    return false
                }
                if isSelf {
                    return selfHasVisibleWindow
                }
                return true
            }
            .map { app in
                SwitchableApplication(application: app, lastActiveRank: mruRank(for: app.processIdentifier))
            }

        switch sortOrder {
        case .recentlyUsed, .appGrouped:
            return apps.sorted { lhs, rhs in
                if lhs.lastActiveRank != rhs.lastActiveRank {
                    return lhs.lastActiveRank < rhs.lastActiveRank
                }
                return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
            }
        case .alphabetical:
            return apps.sorted {
                $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
        }
    }

    func activate(_ descriptor: SwitchableApplication) -> Bool {
        guard let application = NSRunningApplication(processIdentifier: descriptor.id), !application.isTerminated else {
            return false
        }
        if application.isHidden {
            application.unhide()
        }
        // macOS 14+ uses cooperative activation: yield focus from ORBIT and fall back to
        // NSWorkspace.openApplication so switching works reliably even when ORBIT's main window
        // is closed and another app was frontmost.
        NSApp.yieldActivation(to: application)
        let ok = application.activate(options: [.activateAllWindows])
        recordActivation(pid: descriptor.id)
        if !ok, let url = application.bundleURL {
            let openConfig = NSWorkspace.OpenConfiguration()
            openConfig.activates = true
            openConfig.addsToRecentItems = false
            NSWorkspace.shared.openApplication(at: url, configuration: openConfig) { _, error in
                if let error {
                    OrbitLogger.switcher.warning("Fallback activation failed: \(error.localizedDescription, privacy: .public)")
                }
            }
            return true
        }
        return ok
    }

    func quit(_ descriptor: SwitchableApplication, force: Bool = false) -> Bool {
        guard let application = NSRunningApplication(processIdentifier: descriptor.id), !application.isTerminated else {
            return false
        }
        return force ? application.forceTerminate() : application.terminate()
    }
}
