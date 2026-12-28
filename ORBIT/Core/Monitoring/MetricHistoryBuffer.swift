import Foundation

/// Bounded in-memory sample history buffer shared by Overview, System Monitor, and Menu Bar charts.
public struct MetricHistoryPoint: Equatable, Identifiable, Sendable {
    public let id: UUID
    public let timestamp: Date
    public let cpuTotal: Double
    public let memoryUtilization: Double

    public init(id: UUID = UUID(), timestamp: Date, cpuTotal: Double, memoryUtilization: Double) {
        self.id = id
        self.timestamp = timestamp
        self.cpuTotal = min(max(cpuTotal.isFinite ? cpuTotal : 0, 0), 1)
        self.memoryUtilization = min(max(memoryUtilization.isFinite ? memoryUtilization : 0, 0), 1)
    }
}

public struct MetricHistoryBuffer: Equatable, Sendable {
    public let capacity: Int
    public private(set) var points: [MetricHistoryPoint] = []

    public init(capacity: Int = 36) {
        self.capacity = max(2, capacity)
    }

    public mutating func append(snapshot: SystemSnapshot) {
        guard snapshot.isWarm else { return }
        let point = MetricHistoryPoint(
            timestamp: snapshot.capturedAt,
            cpuTotal: snapshot.cpu.total,
            memoryUtilization: snapshot.memory.utilization
        )
        points.append(point)
        if points.count > capacity {
            points.removeFirst(points.count - capacity)
        }
    }

    public mutating func reset() {
        points.removeAll(keepingCapacity: true)
    }
}
