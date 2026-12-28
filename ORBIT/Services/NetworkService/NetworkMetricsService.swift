import Foundation
import Darwin
import Network
import OrbitCore

/// Tracks live connection status and interface type via Apple's `Network.framework` `NWPathMonitor`.
private final class PathMonitorBox: @unchecked Sendable {
    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "com.orbit.network.pathmonitor")
    private let lock = NSLock()
    private var state: NetworkConnectionState = .unknown
    private var primaryKind: NetworkInterfaceKind = .other
    private var primaryName: String?

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            guard let self else { return }
            let connState: NetworkConnectionState = switch path.status {
            case .satisfied: .connected
            case .unsatisfied: .offline
            case .requiresConnection: .requiresConnection
            @unknown default: .unknown
            }
            let kind: NetworkInterfaceKind
            if path.usesInterfaceType(.wifi) {
                kind = .wifi
            } else if path.usesInterfaceType(.wiredEthernet) {
                kind = .ethernet
            } else if path.usesInterfaceType(.cellular) {
                kind = .cellular
            } else if path.usesInterfaceType(.loopback) {
                kind = .loopback
            } else {
                kind = .other
            }
            let ifaceName = path.availableInterfaces.first?.name
            self.lock.lock()
            self.state = connState
            self.primaryKind = kind
            self.primaryName = ifaceName
            self.lock.unlock()
        }
        monitor.start(queue: queue)
    }

    deinit {
        monitor.cancel()
    }

    func snapshot() -> (NetworkConnectionState, NetworkInterfaceKind, String?) {
        lock.lock()
        defer { lock.unlock() }
        return (state, primaryKind, primaryName)
    }
}

/// Samples per-interface network counters via public `getifaddrs()` (`AF_LINK` / `if_data`)
/// and pairs them with `NWPathMonitor` status. Handles counter wrap-around and sleep/wake resets cleanly.
actor NetworkMetricsService {
    private var previousCounters: [String: NetworkInterfaceCounters] = [:]
    private var previousTimestamp: TimeInterval?
    private var sessionDownloaded: UInt64 = 0
    private var sessionUploaded: UInt64 = 0
    private let pathMonitor = PathMonitorBox()

    func resetBaseline() {
        previousCounters.removeAll()
        previousTimestamp = nil
    }

    func sample() -> NetworkReading {
        let now = ProcessInfo.processInfo.systemUptime
        let (counters, ipv4Map) = readInterfaces()
        let (connState, pathKind, pathIfaceName) = pathMonitor.snapshot()

        defer {
            previousCounters = counters
            previousTimestamp = now
        }

        let elapsed = previousTimestamp.map { now - $0 } ?? 0
        let isWarm = elapsed > 0.05 && !previousCounters.isEmpty

        let primaryName: String? = {
            if let pathIfaceName, counters[pathIfaceName] != nil {
                return pathIfaceName
            }
            return counters.values
                .filter { $0.isUp && $0.isRunning && !$0.isLoopback }
                .sorted { $0.receivedBytes > $1.receivedBytes }
                .first?.name
        }()

        var totalDownRate: Double = 0
        var totalUpRate: Double = 0
        var totalRx: UInt64 = 0
        var totalTx: UInt64 = 0
        var snapshots: [NetworkInterfaceSnapshot] = []

        for counter in counters.values where !counter.isLoopback {
            var downRate: Double = 0
            var upRate: Double = 0
            if isWarm, let prev = previousCounters[counter.name] {
                if let rxDelta = NetworkRateMath.safeDelta(previous: prev.receivedBytes, current: counter.receivedBytes) {
                    downRate = Double(rxDelta) / elapsed
                    if counter.name == primaryName || (primaryName == nil && counter.isRunning) {
                        sessionDownloaded &+= rxDelta
                    }
                }
                if let txDelta = NetworkRateMath.safeDelta(previous: prev.sentBytes, current: counter.sentBytes) {
                    upRate = Double(txDelta) / elapsed
                    if counter.name == primaryName || (primaryName == nil && counter.isRunning) {
                        sessionUploaded &+= txDelta
                    }
                }
            }

            if counter.isUp && counter.isRunning {
                totalDownRate += downRate
                totalUpRate += upRate
                totalRx &+= counter.receivedBytes
                totalTx &+= counter.sentBytes
            }

            let kind: NetworkInterfaceKind = {
                if counter.name == pathIfaceName { return pathKind }
                if counter.name.hasPrefix("en") { return .wifi }
                if counter.name.hasPrefix("lo") { return .loopback }
                return .other
            }()

            snapshots.append(
                NetworkInterfaceSnapshot(
                    name: counter.name,
                    kind: kind,
                    ipv4Address: ipv4Map[counter.name],
                    isUp: counter.isUp,
                    isRunning: counter.isRunning,
                    isPrimary: counter.name == primaryName,
                    downloadBytesPerSecond: downRate,
                    uploadBytesPerSecond: upRate,
                    totalReceivedBytes: counter.receivedBytes,
                    totalSentBytes: counter.sentBytes
                )
            )
        }

        snapshots.sort { lhs, rhs in
            if lhs.isPrimary != rhs.isPrimary { return lhs.isPrimary }
            if lhs.isRunning != rhs.isRunning { return lhs.isRunning }
            return lhs.name < rhs.name
        }

        return NetworkReading(
            connectionState: connState,
            primaryInterface: primaryName,
            primaryKind: pathKind,
            downloadBytesPerSecond: totalDownRate,
            uploadBytesPerSecond: totalUpRate,
            sessionDownloadedBytes: sessionDownloaded,
            sessionUploadedBytes: sessionUploaded,
            totalReceivedBytes: totalRx,
            totalSentBytes: totalTx,
            interfaces: snapshots,
            isWarm: isWarm
        )
    }

    private func readInterfaces() -> ([String: NetworkInterfaceCounters], [String: String]) {
        var addrList: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&addrList) == 0, let firstAddr = addrList else {
            return ([:], [:])
        }
        defer { freeifaddrs(addrList) }

        var counters: [String: NetworkInterfaceCounters] = [:]
        var ipv4: [String: String] = [:]

        var ptr: UnsafeMutablePointer<ifaddrs>? = firstAddr
        while let current = ptr {
            defer { ptr = current.pointee.ifa_next }
            guard let namePtr = current.pointee.ifa_name else { continue }
            let name = String(cString: namePtr)
            let flags = Int32(current.pointee.ifa_flags)
            let isUp = (flags & IFF_UP) != 0
            let isRunning = (flags & IFF_RUNNING) != 0
            let isLoopback = (flags & IFF_LOOPBACK) != 0

            guard let addr = current.pointee.ifa_addr else { continue }
            let family = Int32(addr.pointee.sa_family)

            if family == AF_LINK, let dataPtr = current.pointee.ifa_data {
                let ifData = dataPtr.assumingMemoryBound(to: if_data.self).pointee
                let rx = UInt64(ifData.ifi_ibytes)
                let tx = UInt64(ifData.ifi_obytes)
                counters[name] = NetworkInterfaceCounters(
                    name: name,
                    receivedBytes: rx,
                    sentBytes: tx,
                    isUp: isUp,
                    isRunning: isRunning,
                    isLoopback: isLoopback
                )
            } else if family == AF_INET, !isLoopback {
                var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                let res = getnameinfo(
                    addr,
                    socklen_t(addr.pointee.sa_len),
                    &host,
                    socklen_t(host.count),
                    nil,
                    0,
                    NI_NUMERICHOST
                )
                if res == 0 {
                    let ip = host.withUnsafeBufferPointer { buf -> String in
                        guard let base = buf.baseAddress else { return "" }
                        return String(cString: base)
                    }
                    if !ip.isEmpty {
                        ipv4[name] = ip
                    }
                }
            }
        }
        return (counters, ipv4)
    }
}
