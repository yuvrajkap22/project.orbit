import Foundation

public enum NetworkConnectionState: String, Equatable, Sendable {
    case connected = "Connected"
    case offline = "Offline"
    case requiresConnection = "Connecting"
    case unknown = "Unknown"
}

public enum NetworkInterfaceKind: String, Equatable, Sendable {
    case wifi = "Wi-Fi"
    case ethernet = "Ethernet"
    case cellular = "Cellular"
    case loopback = "Loopback"
    case other = "Network"
}

public struct NetworkInterfaceCounters: Equatable, Sendable {
    public let name: String
    public let receivedBytes: UInt64
    public let sentBytes: UInt64
    public let isUp: Bool
    public let isRunning: Bool
    public let isLoopback: Bool

    public init(
        name: String,
        receivedBytes: UInt64,
        sentBytes: UInt64,
        isUp: Bool,
        isRunning: Bool,
        isLoopback: Bool
    ) {
        self.name = name
        self.receivedBytes = receivedBytes
        self.sentBytes = sentBytes
        self.isUp = isUp
        self.isRunning = isRunning
        self.isLoopback = isLoopback
    }
}

public struct NetworkInterfaceSnapshot: Equatable, Identifiable, Sendable {
    public var id: String { name }
    public let name: String
    public let kind: NetworkInterfaceKind
    public let ipv4Address: String?
    public let isUp: Bool
    public let isRunning: Bool
    public let isPrimary: Bool
    public let downloadBytesPerSecond: Double
    public let uploadBytesPerSecond: Double
    public let totalReceivedBytes: UInt64
    public let totalSentBytes: UInt64

    public init(
        name: String,
        kind: NetworkInterfaceKind,
        ipv4Address: String?,
        isUp: Bool,
        isRunning: Bool,
        isPrimary: Bool,
        downloadBytesPerSecond: Double,
        uploadBytesPerSecond: Double,
        totalReceivedBytes: UInt64,
        totalSentBytes: UInt64
    ) {
        self.name = name
        self.kind = kind
        self.ipv4Address = ipv4Address
        self.isUp = isUp
        self.isRunning = isRunning
        self.isPrimary = isPrimary
        self.downloadBytesPerSecond = max(0, downloadBytesPerSecond.isFinite ? downloadBytesPerSecond : 0)
        self.uploadBytesPerSecond = max(0, uploadBytesPerSecond.isFinite ? uploadBytesPerSecond : 0)
        self.totalReceivedBytes = totalReceivedBytes
        self.totalSentBytes = totalSentBytes
    }
}

public struct NetworkReading: Equatable, Sendable {
    public let connectionState: NetworkConnectionState
    public let primaryInterface: String?
    public let primaryKind: NetworkInterfaceKind
    public let downloadBytesPerSecond: Double
    public let uploadBytesPerSecond: Double
    public let sessionDownloadedBytes: UInt64
    public let sessionUploadedBytes: UInt64
    public let totalReceivedBytes: UInt64
    public let totalSentBytes: UInt64
    public let interfaces: [NetworkInterfaceSnapshot]
    public let isWarm: Bool

    public init(
        connectionState: NetworkConnectionState = .unknown,
        primaryInterface: String? = nil,
        primaryKind: NetworkInterfaceKind = .other,
        downloadBytesPerSecond: Double = 0,
        uploadBytesPerSecond: Double = 0,
        sessionDownloadedBytes: UInt64 = 0,
        sessionUploadedBytes: UInt64 = 0,
        totalReceivedBytes: UInt64 = 0,
        totalSentBytes: UInt64 = 0,
        interfaces: [NetworkInterfaceSnapshot] = [],
        isWarm: Bool = false
    ) {
        self.connectionState = connectionState
        self.primaryInterface = primaryInterface
        self.primaryKind = primaryKind
        self.downloadBytesPerSecond = max(0, downloadBytesPerSecond.isFinite ? downloadBytesPerSecond : 0)
        self.uploadBytesPerSecond = max(0, uploadBytesPerSecond.isFinite ? uploadBytesPerSecond : 0)
        self.sessionDownloadedBytes = sessionDownloadedBytes
        self.sessionUploadedBytes = sessionUploadedBytes
        self.totalReceivedBytes = totalReceivedBytes
        self.totalSentBytes = totalSentBytes
        self.interfaces = interfaces
        self.isWarm = isWarm
    }

    public static let empty = NetworkReading()
}

public enum NetworkRateMath {
    /// Safely computes byte delta handling 32-bit `if_data` counter wrap-around and resets.
    /// Returns `nil` when counters dropped unexpectedly far (e.g., interface reset or sleep glitch).
    public static func safeDelta(previous: UInt64, current: UInt64) -> UInt64? {
        if current >= previous {
            return current - previous
        }
        // Standard Darwin `if_data.ifi_ibytes` / `ifi_obytes` are UInt32 on many interfaces.
        let uint32Max = UInt64(UInt32.max)
        if previous <= uint32Max && current <= uint32Max {
            let wrapped = (uint32Max - previous) + current + 1
            // Guard against implausible jumps (> 4 GB in a single poll interval) indicating reset.
            return wrapped <= 2_000_000_000 ? wrapped : nil
        }
        return nil
    }

    public static func bytesPerSecond(previous: UInt64, current: UInt64, elapsedSeconds: Double) -> Double {
        guard elapsedSeconds.isFinite, elapsedSeconds > 0.05,
              let delta = safeDelta(previous: previous, current: current) else {
            return 0
        }
        return Double(delta) / elapsedSeconds
    }
}
