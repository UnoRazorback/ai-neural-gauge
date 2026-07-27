import XCTest
@testable import AI_Neural_Gauge

final class SnapshotCollectorTests: XCTestCase {
    func testCollectsClassifiedProcessesHealthAndPartialSamplerDiagnostics() async {
        let timestamp = Date(timeIntervalSince1970: 1_000)
        let health = SystemHealthSnapshot.fixture(timestamp: timestamp)
        let collector = SnapshotCollector(
            processSample: {
                .success([
                    ProcessRecord(
                        pid: 1,
                        ppid: 0,
                        cpuPercent: 12,
                        memoryPercent: 1,
                        rssKilobytes: 1_000,
                        commandName: "Claude",
                        arguments: "Claude"
                    )
                ])
            },
            coreSample: { .failure(source: .coreUsage, message: "Core ticks unavailable", fallback: []) },
            gpuSample: { .success(.unavailable("GPU unavailable in test")) },
            healthSample: { health },
            now: { timestamp }
        )

        let snapshot = await collector.collect()

        XCTAssertEqual(snapshot.timestamp, timestamp)
        XCTAssertEqual(snapshot.processes.map(\.record.pid), [1])
        XCTAssertEqual(snapshot.summary.totalCPUPercent, 12, accuracy: 0.001)
        XCTAssertEqual(snapshot.aiMemoryBytes, 1_024_000)
        XCTAssertEqual(snapshot.health, health)
        XCTAssertEqual(snapshot.diagnostics, [.init(source: .coreUsage, message: "Core ticks unavailable")])
    }
}

private extension SystemHealthSnapshot {
    static func fixture(timestamp: Date) -> SystemHealthSnapshot {
        SystemHealthSnapshot(
            timestamp: timestamp,
            systemCPUPercent: 15,
            perCoreCPUPercent: [15],
            availableMemoryBytes: 8_000_000_000,
            memoryPressure: .normal,
            swapUsedBytes: 0,
            thermalState: .nominal,
            powerSource: .ac,
            isLowPowerModeEnabled: false,
            batteryChargePercent: 100
        )
    }
}
