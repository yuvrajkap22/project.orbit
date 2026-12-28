import Foundation
import Darwin

/// Read-only host and application diagnostics derived exclusively from public APIs.
public struct OrbitHostInfo: Equatable, Sendable {
    public let chipName: String
    public let logicalCoreCount: Int
    public let physicalCoreCount: Int
    public let performanceCoreCount: Int?
    public let efficiencyCoreCount: Int?
    public let osVersion: String
    public let architecture: String
    public let physicalMemoryBytes: UInt64
    public let appVersion: String
    public let buildNumber: String

    public init(
        chipName: String,
        logicalCoreCount: Int,
        physicalCoreCount: Int,
        performanceCoreCount: Int? = nil,
        efficiencyCoreCount: Int? = nil,
        osVersion: String,
        architecture: String,
        physicalMemoryBytes: UInt64,
        appVersion: String,
        buildNumber: String
    ) {
        self.chipName = chipName
        self.logicalCoreCount = logicalCoreCount
        self.physicalCoreCount = physicalCoreCount
        self.performanceCoreCount = performanceCoreCount
        self.efficiencyCoreCount = efficiencyCoreCount
        self.osVersion = osVersion
        self.architecture = architecture
        self.physicalMemoryBytes = physicalMemoryBytes
        self.appVersion = appVersion
        self.buildNumber = buildNumber
    }

    public var topologySummary: String {
        if let p = performanceCoreCount, let e = efficiencyCoreCount {
            return "\(physicalCoreCount) cores (\(p)P + \(e)E)"
        }
        return "\(physicalCoreCount) physical cores"
    }

    public static func current(bundle: Bundle = .main) -> OrbitHostInfo {
        let chip = sysctlString("machdep.cpu.brand_string") ?? "Apple Silicon"
        let physicalCores = sysctlInt("hw.physicalcpu") ?? ProcessInfo.processInfo.processorCount
        let logicalCores = ProcessInfo.processInfo.processorCount
        let pCores = sysctlInt("hw.perflevel0.physicalcpu")
        let eCores = sysctlInt("hw.perflevel1.physicalcpu")
        let version = ProcessInfo.processInfo.operatingSystemVersion
        let osVersion = version.patchVersion > 0
            ? "\(version.majorVersion).\(version.minorVersion).\(version.patchVersion)"
            : "\(version.majorVersion).\(version.minorVersion)"
        let appVersion = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.0"
        let buildNumber = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        #if arch(arm64)
        let arch = "arm64"
        #else
        let arch = "unknown"
        #endif
        return OrbitHostInfo(
            chipName: chip,
            logicalCoreCount: logicalCores,
            physicalCoreCount: physicalCores,
            performanceCoreCount: pCores,
            efficiencyCoreCount: eCores,
            osVersion: osVersion,
            architecture: arch,
            physicalMemoryBytes: ProcessInfo.processInfo.physicalMemory,
            appVersion: appVersion,
            buildNumber: buildNumber
        )
    }

    private static func sysctlString(_ name: String) -> String? {
        var size: size_t = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return nil }
        return buffer.withUnsafeBufferPointer { ptr in
            guard let base = ptr.baseAddress else { return nil }
            return String(cString: base)
        }
    }

    private static func sysctlInt(_ name: String) -> Int? {
        var value: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname(name, &value, &size, nil, 0) == 0 else { return nil }
        return Int(value)
    }
}
