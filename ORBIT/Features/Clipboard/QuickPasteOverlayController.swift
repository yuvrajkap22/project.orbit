import AppKit
import ApplicationServices
import Carbon.HIToolbox
import Combine
import SwiftUI
import OrbitCore

/// Non-activating floating panel that can still become key for search-field typing.
private final class QuickPastePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Manages the floating Quick-Paste Clipboard overlay triggered by `⌃ ⌥ V`.
/// - Captures the frontmost app at the exact moment the hotkey is pressed.
/// - Never sends `⌘ V` if Accessibility is missing, if Orbit itself was active,
///   or if the target app has quit or could not be refocused.
@MainActor
final class QuickPasteOverlayController: ObservableObject {
    @Published var query = ""
    @Published var selectedIndex = 0
    @Published var statusMessage: String?
    @Published var showAccessibilityButton = false
    @Published private(set) var isVisible = false

    private let clipboard: ClipboardMonitorService
    private var panel: QuickPastePanel?
    private var keyMonitor: Any?
    private var resignObserver: Any?
    private var autoDismissWork: DispatchWorkItem?
    private var capturedTargetApp: NSRunningApplication?

    init(clipboard: ClipboardMonitorService) {
        self.clipboard = clipboard
    }

    var filteredItems: [ClipboardItem] {
        Array(
            ClipboardLogic.filterAndSort(
                clipboard.items,
                query: query,
                kind: nil,
                favoritesOnly: false
            ).prefix(12)
        )
    }

    func toggle() {
        if isVisible {
            dismiss()
        } else {
            show()
        }
    }

    func show() {
        autoDismissWork?.cancel()
        autoDismissWork = nil
        // Capture target app right when shortcut fires!
        capturedTargetApp = NSWorkspace.shared.frontmostApplication
        query = ""
        selectedIndex = 0
        statusMessage = nil
        showAccessibilityButton = false

        let panel = ensurePanel()
        let content = QuickPasteOverlayView(controller: self, clipboard: clipboard)
        panel.contentView = NSHostingView(rootView: content)
        positionPanel(panel)
        panel.makeKeyAndOrderFront(nil)
        isVisible = true
        installKeyMonitor()
    }

    func dismiss() {
        autoDismissWork?.cancel()
        autoDismissWork = nil
        removeKeyMonitor()
        panel?.orderOut(nil)
        isVisible = false
        statusMessage = nil
        showAccessibilityButton = false
    }

    func commitSelected() {
        let items = filteredItems
        guard items.indices.contains(selectedIndex) else { return }
        commit(item: items[selectedIndex])
    }

    func commit(item: ClipboardItem) {
        // Verify encrypted image can actually be decrypted before touching the pasteboard.
        if item.kind == .image, clipboard.imageData(for: item) == nil {
            statusMessage = "Stored image could not be decrypted or is missing."
            showAccessibilityButton = false
            return
        }

        clipboard.copyToPasteboard(item)

        guard let target = capturedTargetApp else {
            showCopyOnlyNotice("Copied to clipboard — no previous app to paste into.", needsAX: false, delay: 1.5)
            return
        }

        if target.processIdentifier == getpid() {
            showCopyOnlyNotice("Copied to clipboard (Orbit was active).", needsAX: false, delay: 1.4)
            return
        }

        if target.isTerminated {
            showCopyOnlyNotice("Copied to clipboard — target app has quit.", needsAX: false, delay: 1.6)
            return
        }

        guard AXIsProcessTrusted() else {
            showCopyOnlyNotice(
                "Copied to clipboard. Grant Accessibility to auto-paste.",
                needsAX: true,
                delay: 2.6
            )
            return
        }

        // Valid live non-Orbit target + Accessibility granted: dismiss, refocus, and send Cmd+V.
        dismiss()
        if target.isHidden {
            target.unhide()
        }
        NSApp.yieldActivation(to: target)
        target.activate(options: [])

        let targetPID = target.processIdentifier
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(70))
            guard let self else { return }
            guard let front = NSWorkspace.shared.frontmostApplication,
                  front.processIdentifier == targetPID,
                  !front.isTerminated else {
                // Target refused/lost focus — NEVER send Cmd+V into some other app!
                self.reopenWithCopyNotice("Copied to clipboard — could not focus target app.")
                return
            }
            Self.postCommandV()
        }
    }

    func moveSelection(delta: Int) {
        let count = filteredItems.count
        selectedIndex = ClipboardQuickPasteLogic.moveSelection(
            currentIndex: selectedIndex,
            delta: delta,
            count: count
        )
    }

    // MARK: - Private

    private func showCopyOnlyNotice(_ message: String, needsAX: Bool, delay: TimeInterval) {
        statusMessage = message
        showAccessibilityButton = needsAX
        autoDismissWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.dismiss()
        }
        autoDismissWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func reopenWithCopyNotice(_ message: String) {
        let panel = ensurePanel()
        panel.contentView = NSHostingView(rootView: QuickPasteOverlayView(controller: self, clipboard: clipboard))
        positionPanel(panel)
        panel.makeKeyAndOrderFront(nil)
        isVisible = true
        installKeyMonitor()
        showCopyOnlyNotice(message, needsAX: false, delay: 1.8)
    }

    private static func postCommandV() {
        let source = CGEventSource(stateID: .hidSystemState)
        let keyCode = CGKeyCode(kVK_ANSI_V)
        guard let down = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false) else {
            return
        }
        down.flags = .maskCommand
        up.flags = .maskCommand
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }

    private func ensurePanel() -> QuickPastePanel {
        if let panel { return panel }
        let p = QuickPastePanel(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 390),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.level = .floating
        p.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle, .fullScreenAuxiliary]
        p.isReleasedWhenClosed = false
        p.hidesOnDeactivate = false
        panel = p
        return p
    }

    private func positionPanel(_ panel: QuickPastePanel) {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main ?? NSScreen.screens.first
        guard let visible = screen?.visibleFrame else {
            panel.center()
            return
        }
        let size = panel.frame.size
        let x = visible.midX - size.width / 2
        let y = visible.midY - size.height / 2 + 40
        panel.setFrameOrigin(NSPoint(x: x.rounded(), y: y.rounded()))
    }

    private func installKeyMonitor() {
        removeKeyMonitor()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.isVisible else { return event }
            switch event.keyCode {
            case 53: // Escape
                self.dismiss()
                return nil
            case 125: // Down Arrow
                self.moveSelection(delta: 1)
                return nil
            case 126: // Up Arrow
                self.moveSelection(delta: -1)
                return nil
            case 36: // Return
                self.commitSelected()
                return nil
            default:
                return event
            }
        }
        resignObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification,
            object: panel,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isVisible, self.statusMessage == nil else { return }
                self.dismiss()
            }
        }
    }

    private func removeKeyMonitor() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
        if let resignObserver {
            NotificationCenter.default.removeObserver(resignObserver)
            self.resignObserver = nil
        }
    }
}
