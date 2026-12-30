import SwiftUI
import AppKit
import OrbitCore

/// Coordinates native AppKit windows so first-launch Onboarding appears strictly ALONE
/// (no main window opened behind it), and the main ORBIT window opens cleanly once
/// the user finishes onboarding via "Let's Go".
@MainActor
final class OrbitWindowCoordinator: NSObject, NSWindowDelegate {
    let model: OrbitAppModel
    private var mainWindow: NSWindow?
    private var onboardingWindow: NSWindow?

    init(model: OrbitAppModel) {
        self.model = model
    }

    private var showInDockPreference: Bool {
        UserDefaults.standard.object(forKey: OrbitPreferenceKey.showInDock) as? Bool ?? true
    }

    /// Returns true if any primary Orbit window (main, onboarding, or standalone Settings window) is currently visible.
    private func hasVisibleAppWindow() -> Bool {
        if let mainWindow, mainWindow.isVisible {
            return true
        }
        if let onboardingWindow, onboardingWindow.isVisible {
            return true
        }
        for window in NSApp.windows {
            guard window.isVisible, !(window is NSPanel) else { continue }
            let className = NSStringFromClass(type(of: window))
            if className.contains("NSStatusBarWindow") || className.contains("Popover") {
                continue
            }
            if window.canBecomeMain {
                return true
            }
        }
        return false
    }

    /// Keeps Orbit in the Dock / ⌘Tab list only while an app window is open AND the user's Dock icon setting is on.
    func updateActivationPolicyForWindows() {
        let shouldBeRegular = showInDockPreference && hasVisibleAppWindow()
        let desired: NSApplication.ActivationPolicy = shouldBeRegular ? .regular : .accessory
        if NSApp.activationPolicy() != desired {
            NSApp.setActivationPolicy(desired)
        }
    }

    private func restoreActivationPolicyForWindowOpen() {
        let desired: NSApplication.ActivationPolicy = showInDockPreference ? .regular : .accessory
        if NSApp.activationPolicy() != desired {
            NSApp.setActivationPolicy(desired)
        }
    }

    func windowWillClose(_ notification: Notification) {
        if let closed = notification.object as? NSWindow, closed == mainWindow {
            model.isMainWindowVisible = false
        }
        Task { @MainActor [weak self] in
            self?.updateActivationPolicyForWindows()
        }
    }

    func windowDidMiniaturize(_ notification: Notification) {
        if let win = notification.object as? NSWindow, win == mainWindow {
            model.isMainWindowVisible = false
        }
    }

    func windowDidDeminiaturize(_ notification: Notification) {
        if let win = notification.object as? NSWindow, win == mainWindow {
            model.isMainWindowVisible = true
            model.refresh(forceProcessScan: true)
        }
    }

    func handleLaunch() {
        let completed = UserDefaults.standard.bool(forKey: OrbitPreferenceKey.hasCompletedOnboarding)
        if completed {
            showMainWindow()
        } else {
            showOnboardingWindow()
        }
    }

    func handleReopen() {
        let completed = UserDefaults.standard.bool(forKey: OrbitPreferenceKey.hasCompletedOnboarding)
        if completed {
            showMainWindow()
        } else {
            showOnboardingWindow()
        }
    }

    func showOnboardingWindow() {
        restoreActivationPolicyForWindowOpen()
        if let existing = onboardingWindow {
            existing.center()
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let hosting = NSHostingView(
            rootView: OnboardingView { [weak self] in
                self?.completeOnboardingAndOpenMain()
            }
            .environmentObject(model)
        )

        let window = OnboardingPanelWindow(
            contentRect: NSRect(x: 0, y: 0, width: 780, height: 500),
            styleMask: [.borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        window.delegate = self
        window.contentView = hosting
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        onboardingWindow = window
    }

    func completeOnboardingAndOpenMain() {
        UserDefaults.standard.set(true, forKey: OrbitPreferenceKey.hasCompletedOnboarding)
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        guard let oldWindow = onboardingWindow, !reduceMotion else {
            onboardingWindow?.close()
            onboardingWindow = nil
            showMainWindow()
            return
        }
        onboardingWindow = nil
        showMainWindow(fadeIn: true)
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.24
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            oldWindow.animator().alphaValue = 0
        }, completionHandler: {
            Task { @MainActor in
                oldWindow.close()
                oldWindow.alphaValue = 1
            }
        })
    }

    func showMainWindow(selecting section: NavigationSection? = nil, fadeIn: Bool = false) {
        restoreActivationPolicyForWindowOpen()
        if let section {
            model.selectedSection = section
        }

        if let existing = mainWindow {
            if existing.isMiniaturized {
                existing.deminiaturize(nil)
            }
            model.isMainWindowVisible = true
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            model.refresh(forceProcessScan: true)
            return
        }

        let hosting = NSHostingView(
            rootView: OrbitRootView(onReplayOnboarding: { [weak self] in
                self?.showOnboardingWindow()
            })
            .environmentObject(model)
        )

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1220, height: 800),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "Orbit"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.toolbarStyle = .unified
        window.minSize = NSSize(width: 1040, height: 700)
        window.setContentSize(NSSize(width: 1080, height: 720))
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        window.delegate = self
        window.contentView = hosting
        window.center()
        model.isMainWindowVisible = true
        if fadeIn {
            window.alphaValue = 0
        }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        if fadeIn {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.30
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                window.animator().alphaValue = 1
            }
        }
        mainWindow = window
        model.refresh(forceProcessScan: true)
    }
}

/// Borderless translucent window that can still become key for keyboard navigation (← / → / Return / Esc).
private final class OnboardingPanelWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

@MainActor
final class OrbitAppDelegate: NSObject, NSApplicationDelegate {
    let model = OrbitAppModel()
    lazy var coordinator = OrbitWindowCoordinator(model: model)
    var menuBarController: MenuBarStatusController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        UserDefaults.standard.register(defaults: ["NSQuitAlwaysKeepsWindows": false])
        let showInDock = UserDefaults.standard.object(forKey: OrbitPreferenceKey.showInDock) as? Bool ?? true
        NSApp.setActivationPolicy(showInDock ? .regular : .accessory)
        menuBarController = MenuBarStatusController(model: model) { [weak self] section in
            self?.coordinator.showMainWindow(selecting: section)
        }
        model.updateToast.onReleaseNotesWillClose = { [weak self] in
            Task { @MainActor [weak self] in
                self?.coordinator.updateActivationPolicyForWindows()
            }
        }
        coordinator.handleLaunch()
        Task { @MainActor [weak self] in
            self?.closeStandaloneSwiftUISettingsWindows()
        }
    }

    func closeStandaloneSwiftUISettingsWindows() {
        for window in NSApp.windows {
            let id = window.identifier?.rawValue ?? ""
            if id.contains("com_apple_SwiftUI_Settings_window") || window.title == "Orbit Settings" {
                window.isRestorable = false
                window.orderOut(nil)
                window.close()
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            coordinator.handleReopen()
        }
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // Stay alive in the menu bar when the main window is closed.
        false
    }

    func applicationWillTerminate(_ notification: Notification) {
        menuBarController?.tearDown()
        model.prepareForTermination()
    }
}

@main
struct OrbitApp: App {
    @NSApplicationDelegateAdaptor(OrbitAppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings {
            // Orbit manages Settings inside the main window via CommandGroup(replacing: .appSettings).
            // Never keep a duplicate standalone Settings window open or hijack launch.
            Color.clear
                .frame(width: 0, height: 0)
                .onAppear {
                    appDelegate.closeStandaloneSwiftUISettingsWindows()
                }
        }
        .commands {
            SidebarCommands()
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") {
                    appDelegate.coordinator.showMainWindow(selecting: .settings)
                }
                .keyboardShortcut(",", modifiers: [.command])
            }
            CommandGroup(after: .appInfo) {
                Button("Check for Updates…") {
                    appDelegate.model.checkForUpdates()
                }

                Button("Release Notes") {
                    appDelegate.model.showReleaseNotes()
                }

                Divider()

                Button("Refresh Metrics") {
                    appDelegate.model.refresh(forceProcessScan: true)
                }
                .keyboardShortcut("r", modifiers: [.command])
            }
            CommandGroup(replacing: .newItem) {
                Button("Open Orbit") {
                    appDelegate.coordinator.showMainWindow()
                }
                .keyboardShortcut("o", modifiers: [.command])
            }
        }
    }
}
