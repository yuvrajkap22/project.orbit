import Foundation

public enum BatteryPowerSource: String, Equatable, Sendable {
    case battery = "Battery"
    case acPower = "AC Power"
    case ups = "UPS"
    case unknown = "Unknown"
}

public enum BatteryChargingState: String, Equatable, Sendable {
    case charging = "Charging"
    case discharging = "Discharging"
    case charged = "Fully Charged"
    case onHold = "Not Charging (AC)"
    case noBattery = "AC Desktop Power"
    case unknown = "Unknown"
}

public enum KeepAwakeDuration: String, CaseIterable, Identifiable, Sendable {
    case off = "Off"
    case minutes15 = "15 min"
    case minutes30 = "30 min"
    case hour1 = "1 hour"
    case hours2 = "2 hours"
    case hours4 = "4 hours"
    case indefinite = "Indefinite"

    public var id: String { rawValue }

    public var seconds: TimeInterval? {
        switch self {
        case .off: 0
        case .minutes15: 15 * 60
        case .minutes30: 30 * 60
        case .hour1: 3_600
        case .hours2: 2 * 3_600
        case .hours4: 4 * 3_600
        case .indefinite: nil
        }
    }
}

public struct BatteryReading: Equatable, Sendable {
    public let hasInternalBattery: Bool
    /// Normalized 0...1 when present; `nil` on desktop Macs without an internal battery.
    public let chargeFraction: Double?
    public let chargingState: BatteryChargingState
    public let powerSource: BatteryPowerSource
    public let isLowPowerModeEnabled: Bool
    public let condition: String?
    public let cycleCount: Int?
    public let designCycleCount: Int?
    public let voltageMillivolts: Int?
    public let amperageMilliamps: Int?
    public let timeRemainingMinutes: Int?
    public let maxCapacityPercent: Int?
    public let designCapacityMah: Int?
    public let rawMaxCapacityMah: Int?
    public let nominalCapacityMah: Int?
    public let rawCurrentCapacityMah: Int?
    public let temperatureCelsius: Double?
    /// Signed battery power in watts (positive = charging, negative = discharging, 0 = on hold).
    public let batteryWatts: Double?
    /// Power drawn from the USB-C / MagSafe adapter right now, in watts.
    public let systemPowerInWatts: Double?
    /// Total Mac system load right now, in watts.
    public let systemLoadWatts: Double?
    public let adapterWatts: Int?
    public let adapterVoltageMillivolts: Int?
    public let adapterCurrentMilliamps: Int?
    public let adapterDescription: String?

    /// Real battery health using `NominalChargeCapacity` (preferred, matching System Settings & Stats)
    /// falling back to `AppleRawMaxCapacity`, divided by `DesignCapacity` and clamped to `0...100`.
    public var healthPercent: Double? {
        guard let maxCap = nominalCapacityMah ?? rawMaxCapacityMah,
              let design = designCapacityMah,
              maxCap > 0, design > 0 else {
            return nil
        }
        return min(max((Double(maxCap) / Double(design)) * 100.0, 0), 100)
    }

    public var effectiveMaxCapacityMah: Int? {
        nominalCapacityMah ?? rawMaxCapacityMah
    }

    /// Safely decodes signed two's-complement milliwatt counters from IOKit `PowerTelemetryData`.
    public static func signedWatts(fromRawMilliwatts raw: UInt64) -> Double? {
        let signed = Int64(bitPattern: raw)
        let watts = Double(signed) / 1000.0
        guard watts.isFinite, abs(watts) <= 250 else { return nil }
        return watts
    }

    public init(
        hasInternalBattery: Bool = false,
        chargeFraction: Double? = nil,
        chargingState: BatteryChargingState = .noBattery,
        powerSource: BatteryPowerSource = .acPower,
        isLowPowerModeEnabled: Bool = false,
        condition: String? = nil,
        cycleCount: Int? = nil,
        designCycleCount: Int? = nil,
        voltageMillivolts: Int? = nil,
        amperageMilliamps: Int? = nil,
        timeRemainingMinutes: Int? = nil,
        maxCapacityPercent: Int? = nil,
        designCapacityMah: Int? = nil,
        rawMaxCapacityMah: Int? = nil,
        nominalCapacityMah: Int? = nil,
        rawCurrentCapacityMah: Int? = nil,
        temperatureCelsius: Double? = nil,
        batteryWatts: Double? = nil,
        systemPowerInWatts: Double? = nil,
        systemLoadWatts: Double? = nil,
        adapterWatts: Int? = nil,
        adapterVoltageMillivolts: Int? = nil,
        adapterCurrentMilliamps: Int? = nil,
        adapterDescription: String? = nil
    ) {
        self.hasInternalBattery = hasInternalBattery
        self.chargeFraction = chargeFraction.map { min(max($0.isFinite ? $0 : 0, 0), 1) }
        self.chargingState = chargingState
        self.powerSource = powerSource
        self.isLowPowerModeEnabled = isLowPowerModeEnabled
        self.condition = condition
        self.cycleCount = cycleCount
        self.designCycleCount = designCycleCount
        self.voltageMillivolts = voltageMillivolts
        self.amperageMilliamps = amperageMilliamps
        self.timeRemainingMinutes = timeRemainingMinutes.flatMap { $0 > 0 && $0 < 10_000 ? $0 : nil }
        self.maxCapacityPercent = maxCapacityPercent.flatMap { (0...100).contains($0) ? $0 : nil }
        self.designCapacityMah = designCapacityMah.flatMap { $0 > 0 ? $0 : nil }
        self.rawMaxCapacityMah = rawMaxCapacityMah.flatMap { $0 > 0 ? $0 : nil }
        self.nominalCapacityMah = nominalCapacityMah.flatMap { $0 > 0 ? $0 : nil }
        self.rawCurrentCapacityMah = rawCurrentCapacityMah.flatMap { $0 >= 0 ? $0 : nil }
        self.temperatureCelsius = temperatureCelsius.flatMap { $0.isFinite && $0 > 0 && $0 < 100 ? $0 : nil }
        self.batteryWatts = batteryWatts.flatMap { $0.isFinite && abs($0) <= 250 ? $0 : nil }
        self.systemPowerInWatts = systemPowerInWatts.flatMap { $0.isFinite && $0 >= 0 && $0 <= 250 ? $0 : nil }
        self.systemLoadWatts = systemLoadWatts.flatMap { $0.isFinite && $0 >= 0 && $0 <= 250 ? $0 : nil }
        self.adapterWatts = adapterWatts.flatMap { $0 > 0 && $0 <= 300 ? $0 : nil }
        self.adapterVoltageMillivolts = adapterVoltageMillivolts.flatMap { $0 >= 0 && $0 < 50_000 ? $0 : nil }
        self.adapterCurrentMilliamps = adapterCurrentMilliamps.flatMap { $0 >= 0 && $0 < 20_000 ? $0 : nil }
        self.adapterDescription = adapterDescription
    }

    public static let desktopAC = BatteryReading()
}
