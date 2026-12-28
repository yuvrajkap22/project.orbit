import Foundation
import ServiceManagement
import OrbitCore

/// Manages native macOS Launch at Login via `ServiceManagement.SMAppService.mainApp`.
/// Requires zero helper bundles or background daemons on macOS 13+.
@MainActor
final class LaunchAtLoginService: ObservableObject {
    @Published private(set) var isEnabled: Bool = false
    @Published private(set) var statusMessage: String?

    init() {
        refresh()
    }

    func refresh() {
        let status = SMAppService.mainApp.status
        isEnabled = (status == .enabled)
        switch status {
        case .requiresApproval:
            statusMessage = "Approve Orbit in System Settings → General → Login Items."
        default:
            statusMessage = nil
        }
    }

    func setEnabled(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            refresh()
        } catch {
            statusMessage = "Could not update Login Items. Move Orbit into /Applications first."
            OrbitLogger.app.warning("SMAppService update failed: \(error.localizedDescription, privacy: .public)")
            refresh()
        }
    }
}
