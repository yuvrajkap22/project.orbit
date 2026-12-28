import Foundation
import IOKit
import IOKit.ps
import IOKit.pwr_mgt
import OrbitCore

/// Reads battery and power telemetry from public `IOKit.ps` and `AppleSmartBattery` properties.
/// Handles desktop Macs without internal batteries safely and never fabricates unsupported health metrics.
struct BatteryMetricsService: Sendable {
    func sample(temperatureCelsius: Double? = nil) -> BatteryReading {
        let lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef],
              !list.isEmpty else {
            return BatteryReading(
                hasInternalBattery: false,
                chargeFraction: nil,
                chargingState: .noBattery,
                powerSource: .acPower,
                isLowPowerModeEnabled: lowPower
            )
        }

        var batteryDesc: [String: Any]?
        for source in list {
            if let desc = IOPSGetPowerSourceDescription(snapshot, source)?.takeUnretainedValue() as? [String: Any],
               (desc[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType {
                batteryDesc = desc
                break
            }
        }

        guard let desc = batteryDesc else {
            return BatteryReading(
                hasInternalBattery: false,
                chargeFraction: nil,
                chargingState: .noBattery,
                powerSource: .acPower,
                isLowPowerModeEnabled: lowPower
            )
        }

        let currentCap = (desc[kIOPSCurrentCapacityKey] as? NSNumber)?.doubleValue ?? 0
        let maxCap = (desc[kIOPSMaxCapacityKey] as? NSNumber)?.doubleValue ?? 100
        let fraction = maxCap > 0 ? currentCap / maxCap : 0
        let isCharging = (desc[kIOPSIsChargingKey] as? Bool) ?? false
        let isCharged = (desc[kIOPSIsChargedKey] as? Bool) ?? false
        let sourceState = (desc[kIOPSPowerSourceStateKey] as? String) ?? ""
        let designCycleCount = (desc["DesignCycleCount"] as? NSNumber)?.intValue
        let healthCondition = desc["BatteryHealthCondition"] as? String

        let powerSource: BatteryPowerSource = switch sourceState {
        case kIOPSACPowerValue: .acPower
        case kIOPSBatteryPowerValue: .battery
        case "UPS Power": .ups
        default: .unknown
        }

        let chargingState: BatteryChargingState
        if isCharging {
            chargingState = .charging
        } else if isCharged {
            chargingState = .charged
        } else if powerSource == .battery {
            chargingState = .discharging
        } else if powerSource == .acPower {
            chargingState = .onHold
        } else {
            chargingState = .unknown
        }

        let rawMinutes: Int? = if isCharging {
            (desc[kIOPSTimeToFullChargeKey] as? NSNumber)?.intValue
        } else if powerSource == .battery {
            (desc[kIOPSTimeToEmptyKey] as? NSNumber)?.intValue
        } else {
            nil
        }

        let smart = readSmartBatteryExtras()
        let fallbackBatteryWatts: Double? = {
            if let v = smart.voltageMillivolts, let a = smart.amperageMilliamps {
                return (Double(v) * Double(a)) / 1_000_000.0
            }
            return nil
        }()
        return BatteryReading(
            hasInternalBattery: true,
            chargeFraction: fraction,
            chargingState: chargingState,
            powerSource: powerSource,
            isLowPowerModeEnabled: lowPower,
            condition: healthCondition,
            cycleCount: smart.cycleCount,
            designCycleCount: designCycleCount,
            voltageMillivolts: smart.voltageMillivolts,
            amperageMilliamps: smart.amperageMilliamps,
            timeRemainingMinutes: rawMinutes,
            maxCapacityPercent: smart.maxCapacityPercent ?? Int(maxCap.rounded()),
            designCapacityMah: smart.designCapacityMah,
            rawMaxCapacityMah: smart.rawMaxCapacityMah,
            nominalCapacityMah: smart.nominalCapacityMah,
            rawCurrentCapacityMah: smart.rawCurrentCapacityMah,
            temperatureCelsius: temperatureCelsius,
            batteryWatts: smart.batteryWatts ?? fallbackBatteryWatts,
            systemPowerInWatts: smart.systemPowerInWatts,
            systemLoadWatts: smart.systemLoadWatts,
            adapterWatts: smart.adapterWatts,
            adapterVoltageMillivolts: smart.adapterVoltageMillivolts,
            adapterCurrentMilliamps: smart.adapterCurrentMilliamps,
            adapterDescription: smart.adapterDescription
        )
    }

    private struct SmartBatteryExtras {
        var cycleCount: Int?
        var voltageMillivolts: Int?
        var amperageMilliamps: Int?
        var maxCapacityPercent: Int?
        var designCapacityMah: Int?
        var rawMaxCapacityMah: Int?
        var nominalCapacityMah: Int?
        var rawCurrentCapacityMah: Int?
        var batteryWatts: Double?
        var systemPowerInWatts: Double?
        var systemLoadWatts: Double?
        var adapterWatts: Int?
        var adapterVoltageMillivolts: Int?
        var adapterCurrentMilliamps: Int?
        var adapterDescription: String?
    }

    private func readSmartBatteryExtras() -> SmartBatteryExtras {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"), &iterator) == KERN_SUCCESS else {
            return SmartBatteryExtras()
        }
        defer { IOObjectRelease(iterator) }
        let service = IOIteratorNext(iterator)
        guard service != 0 else { return SmartBatteryExtras() }
        defer { IOObjectRelease(service) }

        var props: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(service, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let dict = props?.takeRetainedValue() as? [String: Any] else {
            return SmartBatteryExtras()
        }

        let batteryData = dict["BatteryData"] as? [String: Any]
        let powerTelemetry = dict["PowerTelemetryData"] as? [String: Any]
        let adapterDetails = dict["AdapterDetails"] as? [String: Any]

        let rawBatteryPower = (powerTelemetry?["BatteryPower"] as? NSNumber)?.uint64Value
        let rawPowerIn = (powerTelemetry?["SystemPowerIn"] as? NSNumber)?.doubleValue
        let rawSystemLoad = (powerTelemetry?["SystemLoad"] as? NSNumber)?.doubleValue

        let signedAmperage = (dict["InstantAmperage"] as? NSNumber).map { Int(Int64(bitPattern: $0.uint64Value)) }

        return SmartBatteryExtras(
            cycleCount: (dict["CycleCount"] as? NSNumber)?.intValue,
            voltageMillivolts: (dict["Voltage"] as? NSNumber)?.intValue,
            amperageMilliamps: signedAmperage,
            maxCapacityPercent: (dict["MaxCapacity"] as? NSNumber)?.intValue,
            designCapacityMah: (batteryData?["DesignCapacity"] as? NSNumber)?.intValue,
            rawMaxCapacityMah: (batteryData?["AppleRawMaxCapacity"] as? NSNumber)?.intValue
                ?? (batteryData?["FullChargeCapacity"] as? NSNumber)?.intValue,
            nominalCapacityMah: (batteryData?["NominalChargeCapacity"] as? NSNumber)?.intValue,
            rawCurrentCapacityMah: (batteryData?["AppleRawCurrentCapacity"] as? NSNumber)?.intValue,
            batteryWatts: rawBatteryPower.flatMap { BatteryReading.signedWatts(fromRawMilliwatts: $0) },
            systemPowerInWatts: rawPowerIn.map { $0 / 1000.0 },
            systemLoadWatts: rawSystemLoad.map { $0 / 1000.0 },
            adapterWatts: (adapterDetails?["Watts"] as? NSNumber)?.intValue,
            adapterVoltageMillivolts: (powerTelemetry?["SystemVoltageIn"] as? NSNumber)?.intValue
                ?? (adapterDetails?["AdapterVoltage"] as? NSNumber)?.intValue,
            adapterCurrentMilliamps: (powerTelemetry?["SystemCurrentIn"] as? NSNumber)?.intValue,
            adapterDescription: adapterDetails?["Description"] as? String
        )
    }
}

/// Manages macOS `IOPMAssertion` keep-awake sleep prevention with automatic timer expiry and guaranteed cleanup.
@MainActor
final class KeepAwakeController: ObservableObject {
    @Published private(set) var activeDuration: KeepAwakeDuration = .off
    @Published private(set) var expiresAt: Date?
    @Published private(set) var remainingSeconds: TimeInterval = 0

    private var assertionID: IOPMAssertionID = 0
    private var hasAssertion = false
    private var timerTask: Task<Void, Never>?

    var isActive: Bool { hasAssertion }

    func setDuration(_ duration: KeepAwakeDuration, preventDisplaySleep: Bool = true) {
        releaseAssertion()
        activeDuration = duration
        guard duration != .off else { return }

        let assertionType = (preventDisplaySleep
            ? kIOPMAssertionTypePreventUserIdleDisplaySleep
            : kIOPMAssertionTypePreventUserIdleSystemSleep) as CFString
        let reason = "ORBIT Keep Awake (\(duration.rawValue))" as CFString

        var createdID: IOPMAssertionID = 0
        let status = IOPMAssertionCreateWithName(assertionType, IOPMAssertionLevel(kIOPMAssertionLevelOn), reason, &createdID)
        guard status == kIOReturnSuccess else {
            OrbitLogger.monitoring.error("IOPMAssertionCreateWithName failed with status \(status)")
            activeDuration = .off
            return
        }

        assertionID = createdID
        hasAssertion = true
        if let seconds = duration.seconds {
            let end = Date().addingTimeInterval(seconds)
            expiresAt = end
            remainingSeconds = seconds
            startCountdown(until: end)
        } else {
            expiresAt = nil
            remainingSeconds = 0
        }
        OrbitLogger.monitoring.info("Keep Awake enabled: \(duration.rawValue, privacy: .public)")
    }

    func releaseAssertion() {
        timerTask?.cancel()
        timerTask = nil
        if hasAssertion {
            IOPMAssertionRelease(assertionID)
            hasAssertion = false
            assertionID = 0
            OrbitLogger.monitoring.info("Keep Awake assertion released")
        }
        expiresAt = nil
        remainingSeconds = 0
        activeDuration = .off
    }

    private func startCountdown(until endDate: Date) {
        timerTask = Task { [weak self] in
            while !Task.isCancelled {
                let left = endDate.timeIntervalSinceNow
                if left <= 0 {
                    self?.releaseAssertion()
                    return
                }
                self?.remainingSeconds = left
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }
}
