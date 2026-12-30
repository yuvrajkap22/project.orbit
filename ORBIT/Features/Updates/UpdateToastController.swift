import AppKit
import SwiftUI
import OrbitCore

private final class UpdateToastPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Presents the non-activating floating update banner top-right right beneath the macOS menu bar.
@MainActor
final class UpdateToastController: NSObject, NSWindowDelegate {
    private var panel: UpdateToastPanel?
    private var releaseNotesWindow: NSWindow?
    private var autoDismissTask: Task<Void, Never>?
    var onReleaseNotesWillClose: (() -> Void)?

    func windowWillClose(_ notification: Notification) {
        if let closed = notification.object as? NSWindow, closed == releaseNotesWindow {
            onReleaseNotesWillClose?()
        }
    }

    func present(
        notice: OrbitUpdateNotice,
        onOpenDownload: @escaping (URL) -> Void = { NSWorkspace.shared.open($0) }
    ) {
        dismiss()

        let hosting = NSHostingView(
            rootView: UpdateToastView(
                notice: notice,
                onReleaseNotes: { [weak self] in
                    self?.dismiss()
                    self?.showReleaseNotes(for: notice)
                },
                onPrimaryAction: { [weak self] url in
                    self?.dismiss()
                    onOpenDownload(url)
                },
                onDismiss: { [weak self] in
                    self?.dismiss()
                }
            )
        )

        let toastWidth: CGFloat = 344
        let toastHeight: CGFloat = 124
        let screen = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) }
            ?? NSScreen.main
            ?? NSScreen.screens.first
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let frame = NSRect(
            x: visible.maxX - toastWidth - 16,
            y: visible.maxY - toastHeight - 10,
            width: toastWidth,
            height: toastHeight
        )

        let newPanel = UpdateToastPanel(
            contentRect: frame,
            styleMask: [.nonactivatingPanel, .borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        newPanel.level = .statusBar
        newPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        newPanel.isOpaque = false
        newPanel.backgroundColor = .clear
        newPanel.hasShadow = true
        newPanel.isMovableByWindowBackground = false
        newPanel.isReleasedWhenClosed = false
        newPanel.contentView = hosting

        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if reduceMotion {
            newPanel.alphaValue = 1
            newPanel.orderFrontRegardless()
        } else {
            newPanel.alphaValue = 0
            newPanel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.22
                ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.23, 1.0, 0.32, 1.0)
                newPanel.animator().alphaValue = 1
            }
        }
        panel = newPanel

        // Gently auto-dismiss post-update notices after 14 seconds so they never clutter the screen.
        autoDismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(14))
            guard !Task.isCancelled else { return }
            self?.dismiss()
        }
    }

    func dismiss() {
        autoDismissTask?.cancel()
        autoDismissTask = nil
        guard let current = panel else { return }
        panel = nil
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if reduceMotion {
            current.orderOut(nil)
        } else {
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.16
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                current.animator().alphaValue = 0
            }, completionHandler: {
                Task { @MainActor in
                    current.orderOut(nil)
                }
            })
        }
    }

    func showReleaseNotes(for notice: OrbitUpdateNotice) {
        let notes = OrbitReleaseNotes(
            version: notice.version,
            dateLabel: notice.dateLabel,
            headline: notice.headline,
            highlights: notice.highlights
        )
        let downloadURL: URL?
        let sha256: String?
        if case let .updateAvailable(url, digest) = notice.kind {
            downloadURL = url
            sha256 = digest
        } else {
            downloadURL = nil
            sha256 = nil
        }
        showReleaseNotes(notes: notes, downloadURL: downloadURL, sha256: sha256)
    }

    func showReleaseNotes(notes: OrbitReleaseNotes, downloadURL: URL? = nil, sha256: String? = nil) {
        if let existing = releaseNotesWindow {
            existing.contentView = NSHostingView(
                rootView: ReleaseNotesView(notes: notes, downloadURL: downloadURL, sha256: sha256) { [weak existing] in
                    existing?.close()
                }
            )
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 420),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "Release Notes"
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.contentView = NSHostingView(
            rootView: ReleaseNotesView(notes: notes, downloadURL: downloadURL, sha256: sha256) { [weak window] in
                window?.close()
            }
        )
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        releaseNotesWindow = window
    }
}
