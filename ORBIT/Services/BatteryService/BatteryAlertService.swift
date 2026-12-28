import Foundation
import UserNotifications
import OrbitCore

/// Optional local battery threshold notification alerts via `UNUserNotificationCenter`.
/// Requests notification permission strictly when the user enables an alert toggle.
@MainActor
final class BatteryAlertService: ObservableObject {
    @Published var lowBatteryEnabled: Bool {
        didSet { persistAndRequestIfNeeded(key: Self.lowEnabledKey, value: lowBatteryEnabled) }
    }
    @Published var lowBatteryThreshold: Int {
        didSet { UserDefaults.standard.set(lowBatteryThreshold, forKey: Self.lowThresholdKey) }
    }
    @Published var fullChargeAlertEnabled: Bool {
        didSet { persistAndRequestIfNeeded(key: Self.fullEnabledKey, value: fullChargeAlertEnabled) }
    }

    private var didFireLowForCurrentCycle = false
    private var didFireFullForCurrentCycle = false

    private static let lowEnabledKey = "batteryAlertLowEnabled"
    private static let lowThresholdKey = "batteryAlertLowThreshold"
    private static let fullEnabledKey = "batteryAlertFullEnabled"

    init() {
        let d = UserDefaults.standard
        self.lowBatteryEnabled = d.bool(forKey: Self.lowEnabledKey)
        let savedThreshold = d.integer(forKey: Self.lowThresholdKey)
        self.lowBatteryThreshold = [10, 15, 20, 30].contains(savedThreshold) ? savedThreshold : 20
        self.fullChargeAlertEnabled = d.bool(forKey: Self.fullEnabledKey)
    }

    func evaluate(battery: BatteryReading) {
        guard battery.hasInternalBattery, let fraction = battery.chargeFraction else { return }
        let percent = Int((fraction * 100.0).rounded())

        // Reset cooldown flags when state flips so alerts fire once per discharge/charge cycle.
        if percent >= lowBatteryThreshold + 5 || battery.chargingState == .charging {
            didFireLowForCurrentCycle = false
        }
        if percent <= 90 || battery.chargingState == .discharging {
            didFireFullForCurrentCycle = false
        }

        if lowBatteryEnabled,
           battery.chargingState == .discharging,
           percent <= lowBatteryThreshold,
           !didFireLowForCurrentCycle {
            didFireLowForCurrentCycle = true
            postNotification(
                title: "Low Battery (\(percent)%)",
                body: "Connect your charger to avoid sleep or lost work."
            )
        }

        if fullChargeAlertEnabled,
           (battery.chargingState == .charged || (battery.chargingState == .charging && percent >= 100)),
           !didFireFullForCurrentCycle {
            didFireFullForCurrentCycle = true
            postNotification(
                title: "Battery Charged (\(percent)%)",
                body: "Your Mac battery is full."
            )
        }
    }

    private func persistAndRequestIfNeeded(key: String, value: Bool) {
        UserDefaults.standard.set(value, forKey: key)
        guard value else { return }
        Task.detached(priority: .utility) {
            _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        }
    }

    private func postNotification(title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let req = UNNotificationRequest(identifier: "com.orbit.battery.\(UUID().uuidString)", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req)
    }
}
