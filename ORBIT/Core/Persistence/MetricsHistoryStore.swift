import Foundation
import SQLite3

private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

public enum HistoryRetentionPolicy: String, CaseIterable, Identifiable, Codable, Sendable {
    case oneHour = "1 hour"
    case oneDay = "24 hours"
    case sevenDays = "7 days"
    case thirtyDays = "30 days"

    public var id: String { rawValue }

    public var durationSeconds: TimeInterval {
        switch self {
        case .oneHour: 3_600
        case .oneDay: 86_400
        case .sevenDays: 7 * 86_400
        case .thirtyDays: 30 * 86_400
        }
    }

    public var maxRows: Int {
        switch self {
        case .oneHour: 4_000
        case .oneDay: 45_000
        case .sevenDays: 120_000
        case .thirtyDays: 250_000
        }
    }

    public static func from(storedValue: String?) -> HistoryRetentionPolicy {
        guard let storedValue, let policy = HistoryRetentionPolicy(rawValue: storedValue) else {
            return .oneDay
        }
        return policy
    }
}

public enum HistoryRange: String, CaseIterable, Identifiable, Sendable {
    case fiveMinutes = "5m"
    case oneHour = "1h"
    case oneDay = "24h"
    case sevenDays = "7d"

    public var id: String { rawValue }

    public var durationSeconds: TimeInterval {
        switch self {
        case .fiveMinutes: 300
        case .oneHour: 3_600
        case .oneDay: 86_400
        case .sevenDays: 7 * 86_400
        }
    }

    public var displayName: String { rawValue }
}

public struct HistorySample: Equatable, Identifiable, Sendable {
    public let id: UUID
    public let timestamp: Date
    public let cpuTotal: Double
    public let cpuUser: Double
    public let cpuSystem: Double
    public let memoryUsedBytes: UInt64
    public let memoryPhysicalBytes: UInt64
    public let swapUsedBytes: UInt64
    public let pressureLevel: MemoryPressureLevel
    public let gpuUtilization: Double?
    public let networkDownBps: Double?
    public let networkUpBps: Double?
    public let diskUsedBytes: UInt64?

    public var memoryUtilization: Double {
        memoryPhysicalBytes == 0 ? 0 : min(Double(memoryUsedBytes) / Double(memoryPhysicalBytes), 1)
    }

    public init(
        id: UUID = UUID(),
        timestamp: Date,
        cpuTotal: Double,
        cpuUser: Double,
        cpuSystem: Double,
        memoryUsedBytes: UInt64,
        memoryPhysicalBytes: UInt64,
        swapUsedBytes: UInt64,
        pressureLevel: MemoryPressureLevel,
        gpuUtilization: Double? = nil,
        networkDownBps: Double? = nil,
        networkUpBps: Double? = nil,
        diskUsedBytes: UInt64? = nil
    ) {
        self.id = id
        self.timestamp = timestamp
        self.cpuTotal = min(max(cpuTotal.isFinite ? cpuTotal : 0, 0), 1)
        self.cpuUser = min(max(cpuUser.isFinite ? cpuUser : 0, 0), 1)
        self.cpuSystem = min(max(cpuSystem.isFinite ? cpuSystem : 0, 0), 1)
        self.memoryUsedBytes = memoryUsedBytes
        self.memoryPhysicalBytes = memoryPhysicalBytes
        self.swapUsedBytes = swapUsedBytes
        self.pressureLevel = pressureLevel
        self.gpuUtilization = gpuUtilization.map { min(max($0.isFinite ? $0 : 0, 0), 1) }
        self.networkDownBps = networkDownBps
        self.networkUpBps = networkUpBps
        self.diskUsedBytes = diskUsedBytes
    }

    public init(snapshot: SystemSnapshot) {
        self.init(
            timestamp: snapshot.capturedAt,
            cpuTotal: snapshot.cpu.total,
            cpuUser: snapshot.cpu.user,
            cpuSystem: snapshot.cpu.system,
            memoryUsedBytes: snapshot.memory.usedBytes,
            memoryPhysicalBytes: snapshot.memory.physicalBytes,
            swapUsedBytes: snapshot.memory.swapUsedBytes,
            pressureLevel: snapshot.memory.pressure,
            gpuUtilization: snapshot.gpu.utilization,
            networkDownBps: snapshot.network.isWarm ? snapshot.network.downloadBytesPerSecond : nil,
            networkUpBps: snapshot.network.isWarm ? snapshot.network.uploadBytesPerSecond : nil,
            diskUsedBytes: snapshot.diskVolume.totalBytes > 0 ? snapshot.diskVolume.usedBytes : nil
        )
    }
}

private final class SQLiteConnection: @unchecked Sendable {
    let handle: OpaquePointer

    init(handle: OpaquePointer) {
        self.handle = handle
    }

    deinit {
        sqlite3_close(handle)
    }
}

/// Zero-dependency local SQLite3 store for resource history with configurable retention and row caps.
/// Columns for network and disk are provisioned as nullable so Milestone 4 plugs straight in.
public actor MetricsHistoryStore {
    private let connection: SQLiteConnection?
    private var db: OpaquePointer? { connection?.handle }
    private var retentionPolicy: HistoryRetentionPolicy
    private var writesSinceLastPrune = 0

    public init(databaseURL: URL, retentionPolicy: HistoryRetentionPolicy = .oneDay) {
        self.retentionPolicy = retentionPolicy
        do {
            let parent = databaseURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
            var handle: OpaquePointer?
            let flags = SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX
            if sqlite3_open_v2(databaseURL.path, &handle, flags, nil) == SQLITE_OK, let handle {
                Self.execute(handle, sql: "PRAGMA journal_mode=WAL;")
                Self.execute(handle, sql: "PRAGMA synchronous=NORMAL;")
                Self.createSchema(handle)
                self.connection = SQLiteConnection(handle: handle)
            } else {
                if let handle { sqlite3_close(handle) }
                self.connection = nil
                OrbitLogger.monitoring.error("Failed to open metrics SQLite store at \(databaseURL.path, privacy: .public)")
            }
        } catch {
            self.connection = nil
            OrbitLogger.monitoring.error("Failed to create metrics store directory: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Convenience in-memory initializer for isolated unit tests.
    public init(inMemory: Bool, retentionPolicy: HistoryRetentionPolicy = .oneDay) {
        self.retentionPolicy = retentionPolicy
        var handle: OpaquePointer?
        if sqlite3_open_v2(":memory:", &handle, SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK, let handle {
            Self.createSchema(handle)
            self.connection = SQLiteConnection(handle: handle)
        } else {
            if let handle { sqlite3_close(handle) }
            self.connection = nil
        }
    }

    public static func defaultDatabaseURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base
            .appendingPathComponent("ORBIT", isDirectory: true)
            .appendingPathComponent("metrics-history.sqlite", isDirectory: false)
    }

    public func updateRetention(_ policy: HistoryRetentionPolicy) {
        retentionPolicy = policy
        prune(now: .now)
    }

    public func append(_ sample: HistorySample) {
        guard let db else { return }
        let sql = """
        INSERT INTO metric_samples (
            id, timestamp, cpu_total, cpu_user, cpu_system,
            mem_used, mem_physical, swap_used, pressure_level,
            gpu_utilization, net_down_bps, net_up_bps, disk_used
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
        """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return }
        defer { sqlite3_finalize(stmt) }

        sqlite3_bind_text(stmt, 1, sample.id.uuidString, -1, SQLITE_TRANSIENT)
        sqlite3_bind_double(stmt, 2, sample.timestamp.timeIntervalSince1970)
        sqlite3_bind_double(stmt, 3, sample.cpuTotal)
        sqlite3_bind_double(stmt, 4, sample.cpuUser)
        sqlite3_bind_double(stmt, 5, sample.cpuSystem)
        sqlite3_bind_int64(stmt, 6, Int64(bitPattern: sample.memoryUsedBytes))
        sqlite3_bind_int64(stmt, 7, Int64(bitPattern: sample.memoryPhysicalBytes))
        sqlite3_bind_int64(stmt, 8, Int64(bitPattern: sample.swapUsedBytes))
        sqlite3_bind_int(stmt, 9, Int32(sample.pressureLevel.numericCode))
        Self.bindOptionalDouble(stmt, index: 10, value: sample.gpuUtilization)
        Self.bindOptionalDouble(stmt, index: 11, value: sample.networkDownBps)
        Self.bindOptionalDouble(stmt, index: 12, value: sample.networkUpBps)
        if let disk = sample.diskUsedBytes {
            sqlite3_bind_int64(stmt, 13, Int64(bitPattern: disk))
        } else {
            sqlite3_bind_null(stmt, 13)
        }

        sqlite3_step(stmt)
        writesSinceLastPrune += 1
        if writesSinceLastPrune >= 60 {
            writesSinceLastPrune = 0
            prune(now: sample.timestamp)
        }
    }

    public func query(range: HistoryRange, now: Date = .now, maxPoints: Int = 180) -> [HistorySample] {
        guard let db else { return [] }
        let cutoff = now.timeIntervalSince1970 - range.durationSeconds
        let sql = """
        SELECT id, timestamp, cpu_total, cpu_user, cpu_system,
               mem_used, mem_physical, swap_used, pressure_level,
               gpu_utilization, net_down_bps, net_up_bps, disk_used
        FROM metric_samples
        WHERE timestamp >= ?
        ORDER BY timestamp ASC;
        """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return [] }
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_double(stmt, 1, cutoff)

        var rows: [HistorySample] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            let idText = sqlite3_column_text(stmt, 0).map { String(cString: $0) } ?? ""
            let id = UUID(uuidString: idText) ?? UUID()
            let timestamp = Date(timeIntervalSince1970: sqlite3_column_double(stmt, 1))
            let cpuTotal = sqlite3_column_double(stmt, 2)
            let cpuUser = sqlite3_column_double(stmt, 3)
            let cpuSystem = sqlite3_column_double(stmt, 4)
            let memUsed = UInt64(bitPattern: sqlite3_column_int64(stmt, 5))
            let memPhysical = UInt64(bitPattern: sqlite3_column_int64(stmt, 6))
            let swapUsed = UInt64(bitPattern: sqlite3_column_int64(stmt, 7))
            let pressure = MemoryPressureLevel.from(numericCode: Int(sqlite3_column_int(stmt, 8)))
            let gpu = Self.readOptionalDouble(stmt, index: 9)
            let down = Self.readOptionalDouble(stmt, index: 10)
            let up = Self.readOptionalDouble(stmt, index: 11)
            let disk = sqlite3_column_type(stmt, 12) == SQLITE_NULL ? nil : UInt64(bitPattern: sqlite3_column_int64(stmt, 12))

            rows.append(
                HistorySample(
                    id: id,
                    timestamp: timestamp,
                    cpuTotal: cpuTotal,
                    cpuUser: cpuUser,
                    cpuSystem: cpuSystem,
                    memoryUsedBytes: memUsed,
                    memoryPhysicalBytes: memPhysical,
                    swapUsedBytes: swapUsed,
                    pressureLevel: pressure,
                    gpuUtilization: gpu,
                    networkDownBps: down,
                    networkUpBps: up,
                    diskUsedBytes: disk
                )
            )
        }
        return Self.downsample(rows, maxPoints: max(2, maxPoints))
    }

    public func prune(now: Date = .now) {
        guard let db else { return }
        let cutoff = now.timeIntervalSince1970 - retentionPolicy.durationSeconds
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(db, "DELETE FROM metric_samples WHERE timestamp < ?;", -1, &stmt, nil) == SQLITE_OK, let stmt {
            sqlite3_bind_double(stmt, 1, cutoff)
            sqlite3_step(stmt)
            sqlite3_finalize(stmt)
        }

        // Enforce row cap to keep local storage strictly bounded.
        let capSQL = """
        DELETE FROM metric_samples
        WHERE rowid IN (
            SELECT rowid FROM metric_samples
            ORDER BY timestamp DESC
            LIMIT -1 OFFSET ?
        );
        """
        var capStmt: OpaquePointer?
        if sqlite3_prepare_v2(db, capSQL, -1, &capStmt, nil) == SQLITE_OK, let capStmt {
            sqlite3_bind_int(capStmt, 1, Int32(retentionPolicy.maxRows))
            sqlite3_step(capStmt)
            sqlite3_finalize(capStmt)
        }
    }

    public func sampleCount() -> Int {
        guard let db else { return 0 }
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT COUNT(*) FROM metric_samples;", -1, &stmt, nil) == SQLITE_OK, let stmt else {
            return 0
        }
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_step(stmt) == SQLITE_ROW else { return 0 }
        return Int(sqlite3_column_int(stmt, 0))
    }

    public func clear() {
        guard let db else { return }
        Self.execute(db, sql: "DELETE FROM metric_samples;")
    }

    // MARK: - Helpers

    private static func createSchema(_ db: OpaquePointer) {
        execute(db, sql: """
        CREATE TABLE IF NOT EXISTS metric_samples (
            id TEXT PRIMARY KEY,
            timestamp REAL NOT NULL,
            cpu_total REAL NOT NULL,
            cpu_user REAL NOT NULL,
            cpu_system REAL NOT NULL,
            mem_used INTEGER NOT NULL,
            mem_physical INTEGER NOT NULL,
            swap_used INTEGER NOT NULL,
            pressure_level INTEGER NOT NULL,
            gpu_utilization REAL,
            net_down_bps REAL,
            net_up_bps REAL,
            disk_used INTEGER
        );
        CREATE INDEX IF NOT EXISTS idx_metric_samples_timestamp ON metric_samples(timestamp);
        """)
    }

    private static func execute(_ db: OpaquePointer, sql: String) {
        sqlite3_exec(db, sql, nil, nil, nil)
    }

    private static func bindOptionalDouble(_ stmt: OpaquePointer, index: Int32, value: Double?) {
        if let value, value.isFinite {
            sqlite3_bind_double(stmt, index, value)
        } else {
            sqlite3_bind_null(stmt, index)
        }
    }

    private static func readOptionalDouble(_ stmt: OpaquePointer, index: Int32) -> Double? {
        sqlite3_column_type(stmt, index) == SQLITE_NULL ? nil : sqlite3_column_double(stmt, index)
    }

    public static func downsample(_ samples: [HistorySample], maxPoints: Int) -> [HistorySample] {
        guard samples.count > maxPoints, maxPoints >= 2 else { return samples }
        let strideValue = Double(samples.count - 1) / Double(maxPoints - 1)
        var result: [HistorySample] = []
        result.reserveCapacity(maxPoints)
        for index in 0..<maxPoints {
            let sourceIndex = min(samples.count - 1, Int((Double(index) * strideValue).rounded()))
            result.append(samples[sourceIndex])
        }
        return result
    }
}
