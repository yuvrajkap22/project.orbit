import Foundation
import XCTest
@testable import OrbitCore

final class OrbitPhase3Tests: XCTestCase {
    func testDownsamplePreservesMemoryCPUGPUAndNetworkPeaksAcrossRawBuckets() {
        let base = Date(timeIntervalSince1970: 1_800_000_000)
        // 6 raw samples downsampled into 2 buckets (3 samples each).
        // Bucket 0 has a sharp CPU (0.95) and Memory (12_000) spike.
        // Bucket 1 has a sharp Network Download (5_000_000) and Upload (2_000_000) spike.
        let samples: [HistorySample] = [
            HistorySample(timestamp: base.addingTimeInterval(0), cpuTotal: 0.10, cpuUser: 0.08, cpuSystem: 0.02, memoryUsedBytes: 4_000, memoryPhysicalBytes: 16_000, swapUsedBytes: 0, pressureLevel: .normal, gpuUtilization: 0.10, networkDownBps: 100_000, networkUpBps: 50_000),
            HistorySample(timestamp: base.addingTimeInterval(2), cpuTotal: 0.95, cpuUser: 0.70, cpuSystem: 0.25, memoryUsedBytes: 12_000, memoryPhysicalBytes: 16_000, swapUsedBytes: 100, pressureLevel: .critical, gpuUtilization: 0.85, networkDownBps: 200_000, networkUpBps: 60_000),
            HistorySample(timestamp: base.addingTimeInterval(4), cpuTotal: 0.15, cpuUser: 0.10, cpuSystem: 0.05, memoryUsedBytes: 5_000, memoryPhysicalBytes: 16_000, swapUsedBytes: 0, pressureLevel: .normal, gpuUtilization: 0.15, networkDownBps: 150_000, networkUpBps: 70_000),

            HistorySample(timestamp: base.addingTimeInterval(6), cpuTotal: 0.20, cpuUser: 0.15, cpuSystem: 0.05, memoryUsedBytes: 6_000, memoryPhysicalBytes: 16_000, swapUsedBytes: 0, pressureLevel: .normal, gpuUtilization: 0.20, networkDownBps: 5_000_000, networkUpBps: 2_000_000),
            HistorySample(timestamp: base.addingTimeInterval(8), cpuTotal: 0.20, cpuUser: 0.15, cpuSystem: 0.05, memoryUsedBytes: 6_000, memoryPhysicalBytes: 16_000, swapUsedBytes: 0, pressureLevel: .normal, gpuUtilization: 0.20, networkDownBps: 100_000, networkUpBps: 50_000),
            HistorySample(timestamp: base.addingTimeInterval(10), cpuTotal: 0.20, cpuUser: 0.15, cpuSystem: 0.05, memoryUsedBytes: 6_000, memoryPhysicalBytes: 16_000, swapUsedBytes: 0, pressureLevel: .normal, gpuUtilization: 0.20, networkDownBps: 100_000, networkUpBps: 50_000)
        ]

        let downsampled = MetricsHistoryStore.downsample(samples, maxPoints: 2)
        XCTAssertEqual(downsampled.count, 2)

        // Bucket 0 average is (0.10 + 0.95 + 0.15) / 3 = 0.40, peak MUST stay 0.95!
        XCTAssertEqual(downsampled[0].cpuTotal, 0.40, accuracy: 0.001)
        XCTAssertEqual(downsampled[0].cpuTotalPeak ?? 0, 0.95, accuracy: 0.001)
        // Memory peak MUST preserve 12_000 while average is (4_000 + 12_000 + 5_000) / 3 = 7_000.
        XCTAssertEqual(downsampled[0].memoryUsedBytes, 7_000)
        XCTAssertEqual(downsampled[0].memoryUsedPeakBytes, 12_000)
        XCTAssertEqual(downsampled[0].gpuUtilizationPeak ?? 0, 0.85, accuracy: 0.001)
        XCTAssertEqual(downsampled[0].pressureLevel, .critical)

        // Bucket 1 network peaks preserved.
        XCTAssertEqual(downsampled[1].networkDownPeakBps ?? 0, 5_000_000, accuracy: 1)
        XCTAssertEqual(downsampled[1].networkUpPeakBps ?? 0, 2_000_000, accuracy: 1)
        XCTAssertEqual(downsampled[1].memoryUsedPeakBytes, 6_000)
    }

    func testHistoryRollupQueryReadsMemoryUsedPeakFromSQLite() async {
        let store = MetricsHistoryStore(inMemory: true, retentionPolicy: .sevenDays)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let bucket = now.addingTimeInterval(-2 * 86_400)

        await store.append(HistorySample(timestamp: bucket.addingTimeInterval(5), cpuTotal: 0.2, cpuUser: 0.1, cpuSystem: 0.1, memoryUsedBytes: 4_000, memoryPhysicalBytes: 16_000, swapUsedBytes: 0, pressureLevel: .normal))
        await store.append(HistorySample(timestamp: bucket.addingTimeInterval(35), cpuTotal: 0.4, cpuUser: 0.3, cpuSystem: 0.1, memoryUsedBytes: 10_000, memoryPhysicalBytes: 16_000, swapUsedBytes: 0, pressureLevel: .warning))
        await store.prune(now: now)

        let queried = await store.query(range: .sevenDays, now: now, maxPoints: 50)
        XCTAssertEqual(queried.count, 1)
        XCTAssertEqual(queried[0].memoryUsedBytes, 7_000)
        XCTAssertEqual(queried[0].memoryUsedPeakBytes, 10_000)
    }
}
