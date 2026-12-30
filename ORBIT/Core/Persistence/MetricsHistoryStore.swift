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
        case .sevenDays: 45_000 // Raw 24h window; older 6 days stored in metric_rollups_1m (<= 8,640 rows).
        case .thirtyDays: 45_000 // Raw 24h window; older 29 days stored in metric_rollups_1m (<= 41,760 rows).
        }
    }

    public var rawWindowSeconds: TimeInterval {
        min(durationSeconds, 86_400)
    }

    public var maxRollupRows: Int {
        switch self {
        case .oneHour, .oneDay: 0
        case .sevenDays: 7 * 1_440
        case .thirtyDays: 30 * 1_440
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

    public func isSupported(by policy: HistoryRetentionPolicy) -> Bool {
        durationSeconds <= policy.durationSeconds
    }
}

public struct HistorySample: Equatable, Identifiable, Sendable {
    public let id: UUID
    public let timestamp: Date
    public let cpuTotal: Double
    public let cpuTotalPeak: Double?
    public let cpuUser: Double
    public let cpuSystem: Double
    public let memoryUsedBytes: UInt64
    public let memoryUsedPeakBytes: UInt64?
    public let memoryPhysicalBytes: UInt64
    public let swapUsedBytes: UInt64
    public let pressureLevel: MemoryPressureLevel
    public let gpuUtilization: Double?
    public let gpuUtilizationPeak: Double?
    public let networkDownBps: Double?
    public let networkDownPeakBps: Double?
    public let networkUpBps: Double?
    public let networkUpPeakBps: Double?
    public let diskUsedBytes: UInt64?

    public var memoryUtilization: Double {
        memoryPhysicalBytes == 0 ? 0 : min(Double(memoryUsedBytes) / Double(memoryPhysicalBytes), 1)
    }

    public init(
        id: UUID = UUID(),
        timestamp: Date,
        cpuTotal: Double,
        cpuTotalPeak: Double? = nil,
        cpuUser: Double,
        cpuSystem: Double,
        memoryUsedBytes: UInt64,
        memoryUsedPeakBytes: UInt64? = nil,
        memoryPhysicalBytes: UInt64,
        swapUsedBytes: UInt64,
        pressureLevel: MemoryPressureLevel,
        gpuUtilization: Double? = nil,
        gpuUtilizationPeak: Double? = nil,
        networkDownBps: Double? = nil,
        networkDownPeakBps: Double? = nil,
        networkUpBps: Double? = nil,
        networkUpPeakBps: Double? = nil,
        diskUsedBytes: UInt64? = nil
    ) {
        self.id = id
        self.timestamp = timestamp
        self.cpuTotal = min(max(cpuTotal.isFinite ? cpuTotal : 0, 0), 1)
        self.cpuTotalPeak = cpuTotalPeak.map { min(max($0.isFinite ? $0 : 0, 0), 1) }
        self.cpuUser = min(max(cpuUser.isFinite ? cpuUser : 0, 0), 1)
        self.cpuSystem = min(max(cpuSystem.isFinite ? cpuSystem : 0, 0), 1)
        self.memoryUsedBytes = memoryUsedBytes
        self.memoryUsedPeakBytes = memoryUsedPeakBytes
        self.memoryPhysicalBytes = memoryPhysicalBytes
        self.swapUsedBytes = swapUsedBytes
        self.pressureLevel = pressureLevel
        self.gpuUtilization = gpuUtilization.map { min(max($0.isFinite ? $0 : 0, 0), 1) }
        self.gpuUtilizationPeak = gpuUtilizationPeak.map { min(max($0.isFinite ? $0 : 0, 0), 1) }
        self.networkDownBps = networkDownBps
        self.networkDownPeakBps = networkDownPeakBps
        self.networkUpBps = networkUpBps
        self.networkUpPeakBps = networkUpPeakBps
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
        var rows: [HistorySample] = []

        // 1. Load 1-minute rollup rows (averages + peaks) for data older than the 24h raw window.
        let rollupSQL = """
        SELECT bucket_start, cpu_total_avg, cpu_total_peak, cpu_user_avg, cpu_system_avg,
               mem_used_avg, mem_used_peak, mem_physical, swap_used_avg, pressure_peak,
               gpu_util_avg, gpu_util_peak, net_down_avg, net_down_peak,
               net_up_avg, net_up_peak, disk_used_avg
        FROM metric_rollups_1m
        WHERE bucket_start >= ?
        ORDER BY bucket_start ASC;
        """
        var rStmt: OpaquePointer?
        if sqlite3_prepare_v2(db, rollupSQL, -1, &rStmt, nil) == SQLITE_OK, let rStmt {
            sqlite3_bind_double(rStmt, 1, cutoff)
            while sqlite3_step(rStmt) == SQLITE_ROW {
                let bucket = Date(timeIntervalSince1970: sqlite3_column_double(rStmt, 0))
                let pressure = MemoryPressureLevel.from(numericCode: Int(sqlite3_column_int(rStmt, 9)))
                let disk = sqlite3_column_type(rStmt, 16) == SQLITE_NULL ? nil : UInt64(max(0, sqlite3_column_int64(rStmt, 16)))
                rows.append(
                    HistorySample(
                        timestamp: bucket,
                        cpuTotal: sqlite3_column_double(rStmt, 1),
                        cpuTotalPeak: sqlite3_column_double(rStmt, 2),
                        cpuUser: sqlite3_column_double(rStmt, 3),
                        cpuSystem: sqlite3_column_double(rStmt, 4),
                        memoryUsedBytes: UInt64(max(0, sqlite3_column_int64(rStmt, 5))),
                        memoryUsedPeakBytes: UInt64(max(0, sqlite3_column_int64(rStmt, 6))),
                        memoryPhysicalBytes: UInt64(max(0, sqlite3_column_int64(rStmt, 7))),
                        swapUsedBytes: UInt64(max(0, sqlite3_column_int64(rStmt, 8))),
                        pressureLevel: pressure,
                        gpuUtilization: Self.readOptionalDouble(rStmt, index: 10),
                        gpuUtilizationPeak: Self.readOptionalDouble(rStmt, index: 11),
                        networkDownBps: Self.readOptionalDouble(rStmt, index: 12),
                        networkDownPeakBps: Self.readOptionalDouble(rStmt, index: 13),
                        networkUpBps: Self.readOptionalDouble(rStmt, index: 14),
                        networkUpPeakBps: Self.readOptionalDouble(rStmt, index: 15),
                        diskUsedBytes: disk
                    )
                )
            }
            sqlite3_finalize(rStmt)
        }

        // 2. Load raw samples (last 24h) after the latest rollup bucket so timestamps stay ordered.
        let sql = """
        SELECT id, timestamp, cpu_total, cpu_user, cpu_system,
               mem_used, mem_physical, swap_used, pressure_level,
               gpu_utilization, net_down_bps, net_up_bps, disk_used
        FROM metric_samples
        WHERE timestamp >= ?
        ORDER BY timestamp ASC;
        """
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt {
            sqlite3_bind_double(stmt, 1, cutoff)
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
            sqlite3_finalize(stmt)
        }

        rows.sort { $0.timestamp < $1.timestamp }
        return Self.downsample(rows, maxPoints: max(2, maxPoints))
    }

    public func prune(now: Date = .now) {
        guard let db else { return }
        let retentionCutoff = now.timeIntervalSince1970 - retentionPolicy.durationSeconds
        let rawCutoff = now.timeIntervalSince1970 - retentionPolicy.rawWindowSeconds

        Self.execute(db, sql: "BEGIN IMMEDIATE TRANSACTION;")

        // 1. Roll up raw samples older than the 24h raw window into 1-minute averages AND peaks
        //    when retention exceeds 24h (7d / 30d).
        if retentionPolicy.maxRollupRows > 0 {
            let rollupSQL = """
            INSERT OR REPLACE INTO metric_rollups_1m (
                bucket_start, sample_count,
                cpu_total_avg, cpu_total_peak, cpu_user_avg, cpu_system_avg,
                mem_used_avg, mem_used_peak, mem_physical,
                swap_used_avg, swap_used_peak, pressure_peak,
                gpu_util_avg, gpu_util_peak,
                net_down_avg, net_down_peak,
                net_up_avg, net_up_peak,
                disk_used_avg, disk_used_peak
            )
            SELECT
                CAST(FLOOR(timestamp / 60.0) * 60 AS INTEGER) AS bucket_start,
                COUNT(*),
                AVG(cpu_total), MAX(cpu_total), AVG(cpu_user), AVG(cpu_system),
                CAST(AVG(mem_used) AS INTEGER), MAX(mem_used), MAX(mem_physical),
                CAST(AVG(swap_used) AS INTEGER), MAX(swap_used), MAX(pressure_level),
                AVG(gpu_utilization), MAX(gpu_utilization),
                AVG(net_down_bps), MAX(net_down_bps),
                AVG(net_up_bps), MAX(net_up_bps),
                CAST(AVG(disk_used) AS INTEGER), MAX(disk_used)
            FROM metric_samples
            WHERE timestamp < ? AND timestamp >= ?
            GROUP BY bucket_start;
            """
            var rStmt: OpaquePointer?
            if sqlite3_prepare_v2(db, rollupSQL, -1, &rStmt, nil) == SQLITE_OK, let rStmt {
                sqlite3_bind_double(rStmt, 1, rawCutoff)
                sqlite3_bind_double(rStmt, 2, retentionCutoff)
                sqlite3_step(rStmt)
                sqlite3_finalize(rStmt)
            }
        }

        // 2. Delete raw samples outside the 24h raw window (or shorter retention).
        var rawStmt: OpaquePointer?
        if sqlite3_prepare_v2(db, "DELETE FROM metric_samples WHERE timestamp < ?;", -1, &rawStmt, nil) == SQLITE_OK, let rawStmt {
            sqlite3_bind_double(rawStmt, 1, max(retentionCutoff, rawCutoff))
            sqlite3_step(rawStmt)
            sqlite3_finalize(rawStmt)
        }

        // 3. Enforce raw row cap (protects 24h window under 1s sampling).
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

        // 4. Apply retention and row cap to 1-minute rollup rows too.
        if retentionPolicy.maxRollupRows == 0 {
            Self.execute(db, sql: "DELETE FROM metric_rollups_1m;")
        } else {
            var prStmt: OpaquePointer?
            if sqlite3_prepare_v2(db, "DELETE FROM metric_rollups_1m WHERE bucket_start < ?;", -1, &prStmt, nil) == SQLITE_OK, let prStmt {
                sqlite3_bind_double(prStmt, 1, retentionCutoff)
                sqlite3_step(prStmt)
                sqlite3_finalize(prStmt)
            }
            let rollupCapSQL = """
            DELETE FROM metric_rollups_1m
            WHERE bucket_start IN (
                SELECT bucket_start FROM metric_rollups_1m
                ORDER BY bucket_start DESC
                LIMIT -1 OFFSET ?
            );
            """
            var rcStmt: OpaquePointer?
            if sqlite3_prepare_v2(db, rollupCapSQL, -1, &rcStmt, nil) == SQLITE_OK, let rcStmt {
                sqlite3_bind_int(rcStmt, 1, Int32(retentionPolicy.maxRollupRows))
                sqlite3_step(rcStmt)
                sqlite3_finalize(rcStmt)
            }
        }

        Self.execute(db, sql: "COMMIT;")
    }

    public func sampleCount() -> Int {
        countRows(table: "metric_samples")
    }

    public func rollupCount() -> Int {
        countRows(table: "metric_rollups_1m")
    }

    private func countRows(table: String) -> Int {
        guard let db else { return 0 }
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT COUNT(*) FROM \(table);", -1, &stmt, nil) == SQLITE_OK, let stmt else {
            return 0
        }
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_step(stmt) == SQLITE_ROW else { return 0 }
        return Int(sqlite3_column_int(stmt, 0))
    }

    public func clear() {
        guard let db else { return }
        Self.execute(db, sql: "DELETE FROM metric_samples;")
        Self.execute(db, sql: "DELETE FROM metric_rollups_1m;")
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

        CREATE TABLE IF NOT EXISTS metric_rollups_1m (
            bucket_start INTEGER PRIMARY KEY,
            sample_count INTEGER NOT NULL,
            cpu_total_avg REAL NOT NULL,
            cpu_total_peak REAL NOT NULL,
            cpu_user_avg REAL NOT NULL,
            cpu_system_avg REAL NOT NULL,
            mem_used_avg INTEGER NOT NULL,
            mem_used_peak INTEGER NOT NULL,
            mem_physical INTEGER NOT NULL,
            swap_used_avg INTEGER NOT NULL,
            swap_used_peak INTEGER NOT NULL,
            pressure_peak INTEGER NOT NULL,
            gpu_util_avg REAL,
            gpu_util_peak REAL,
            net_down_avg REAL,
            net_down_peak REAL,
            net_up_avg REAL,
            net_up_peak REAL,
            disk_used_avg INTEGER,
            disk_used_peak INTEGER
        );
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

    /// Bucketed max-preserving downsampling: computes BOTH average and peak across every bucket
    /// (including raw samples from the last 24h) so short spikes are never flattened away.
    public static func downsample(_ samples: [HistorySample], maxPoints: Int) -> [HistorySample] {
        guard samples.count > maxPoints, maxPoints >= 2 else { return samples }
        let bucketSize = Double(samples.count) / Double(maxPoints)
        var result: [HistorySample] = []
        result.reserveCapacity(maxPoints)

        for bucketIndex in 0..<maxPoints {
            let start = Int((Double(bucketIndex) * bucketSize).rounded(.down))
            let rawEnd = bucketIndex == maxPoints - 1
                ? samples.count
                : Int((Double(bucketIndex + 1) * bucketSize).rounded(.down))
            let end = min(samples.count, max(start + 1, rawEnd))
            guard start < end else { continue }
            let slice = samples[start..<end]
            let count = Double(slice.count)

            let tsAvg = slice.reduce(0.0) { $0 + $1.timestamp.timeIntervalSince1970 } / count
            let cpuAvg = slice.reduce(0.0) { $0 + $1.cpuTotal } / count
            let cpuPeak = slice.map { $0.cpuTotalPeak ?? $0.cpuTotal }.max()
            let userAvg = slice.reduce(0.0) { $0 + $1.cpuUser } / count
            let sysAvg = slice.reduce(0.0) { $0 + $1.cpuSystem } / count
            let memAvg = UInt64((slice.reduce(0.0) { $0 + Double($1.memoryUsedBytes) } / count).rounded())
            let memPeak = slice.map { $0.memoryUsedPeakBytes ?? $0.memoryUsedBytes }.max()
            let memPhys = slice.map(\.memoryPhysicalBytes).max() ?? 0
            let swapAvg = UInt64((slice.reduce(0.0) { $0 + Double($1.swapUsedBytes) } / count).rounded())
            let worstPressure = slice.max { $0.pressureLevel.numericCode < $1.pressureLevel.numericCode }?.pressureLevel ?? .unknown

            let gpuVals = slice.compactMap(\.gpuUtilization)
            let gpuAvg = gpuVals.isEmpty ? nil : (gpuVals.reduce(0.0, +) / Double(gpuVals.count))
            let gpuPeak = slice.compactMap { $0.gpuUtilizationPeak ?? $0.gpuUtilization }.max()

            let downVals = slice.compactMap(\.networkDownBps)
            let downAvg = downVals.isEmpty ? nil : (downVals.reduce(0.0, +) / Double(downVals.count))
            let downPeak = slice.compactMap { $0.networkDownPeakBps ?? $0.networkDownBps }.max()

            let upVals = slice.compactMap(\.networkUpBps)
            let upAvg = upVals.isEmpty ? nil : (upVals.reduce(0.0, +) / Double(upVals.count))
            let upPeak = slice.compactMap { $0.networkUpPeakBps ?? $0.networkUpBps }.max()

            let diskVals = slice.compactMap(\.diskUsedBytes)
            let diskAvg = diskVals.isEmpty ? nil : UInt64((diskVals.reduce(0.0) { $0 + Double($1) } / Double(diskVals.count)).rounded())

            result.append(
                HistorySample(
                    timestamp: Date(timeIntervalSince1970: tsAvg),
                    cpuTotal: cpuAvg,
                    cpuTotalPeak: cpuPeak,
                    cpuUser: userAvg,
                    cpuSystem: sysAvg,
                    memoryUsedBytes: memAvg,
                    memoryUsedPeakBytes: memPeak,
                    memoryPhysicalBytes: memPhys,
                    swapUsedBytes: swapAvg,
                    pressureLevel: worstPressure,
                    gpuUtilization: gpuAvg,
                    gpuUtilizationPeak: gpuPeak,
                    networkDownBps: downAvg,
                    networkDownPeakBps: downPeak,
                    networkUpBps: upAvg,
                    networkUpPeakBps: upPeak,
                    diskUsedBytes: diskAvg
                )
            )
        }
        return result
    }
}
