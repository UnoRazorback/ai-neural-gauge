import XCTest
@testable import AI_Neural_Gauge

final class SourceAvailabilityTests: XCTestCase {
    func testUnavailableBrowserSourceIsIncludedAsDiagnosticInsteadOfNoActivity() async {
        let timestamp = Date(timeIntervalSince1970: 1_000)
        let collector = SnapshotCollector(
            processSample: { .success([]) },
            coreSample: { .success([]) },
            gpuSample: { .success(.unavailable("test")) },
            healthSample: { .fixture(timestamp: timestamp) },
            workloadSample: {
                WorkloadSample(
                    activities: [],
                    sources: ["browser": .permissionDenied(message: "Browser activity requires Automation access.")]
                )
            },
            now: { timestamp }
        )

        let snapshot = await collector.collect()

        XCTAssertEqual(snapshot.activities, [])
        XCTAssertEqual(snapshot.sourceAvailability["browser"], .permissionDenied(message: "Browser activity requires Automation access."))
        XCTAssertTrue(snapshot.diagnostics.contains(.init(source: .workloads, message: "Browser activity requires Automation access.")))
    }
}

private extension SystemHealthSnapshot {
    static func fixture(timestamp: Date) -> SystemHealthSnapshot {
        SystemHealthSnapshot(timestamp: timestamp, systemCPUPercent: 0, perCoreCPUPercent: [], availableMemoryBytes: 1, memoryPressure: .normal, swapUsedBytes: 0, thermalState: .nominal, powerSource: .ac, isLowPowerModeEnabled: false, batteryChargePercent: 100)
    }
}
