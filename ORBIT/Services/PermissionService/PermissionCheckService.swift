import AppKit
import ApplicationServices
import CoreGraphics
import OrbitCore

/// Permission status checker and explicit user-triggered prompt helpers.
/// `currentSnapshot()` is strictly read-only and never prompts on launch.
enum PermissionCheckService {
    static func currentSnapshot() -> OrbitPermissionSnapshot {
        let axTrusted = AXIsProcessTrusted()
        let screenCapture = CGPreflightScreenCaptureAccess()
        return OrbitPermissionSnapshot(
            accessibility: axTrusted ? .granted : .notGranted,
            screenRecording: screenCapture ? .granted : .notGranted,
            checkedAt: .now
        )
    }

    /// Call ONLY in direct response to a user clicking "Accessibility…".
    /// Registers ORBIT cleanly in System Settings and opens the pane.
    @MainActor
    static func requestAccessibility() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Call ONLY in direct response to a user clicking "Screen Recording…".
    /// Registers ORBIT cleanly in System Settings and opens the pane.
    @MainActor
    static func requestScreenRecording() {
        _ = CGRequestScreenCaptureAccess()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }
}
