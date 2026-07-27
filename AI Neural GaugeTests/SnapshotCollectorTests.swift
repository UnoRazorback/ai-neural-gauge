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
            now: { timestamp },
            logicalCoreCount: 4
        )

        let snapshot = await collector.collect()

        XCTAssertEqual(snapshot.timestamp, timestamp)
        XCTAssertEqual(snapshot.processMetricAvailability, .available)
        XCTAssertEqual(snapshot.processes.map(\.record.pid), [1])
        XCTAssertEqual(snapshot.summary.totalCPUPercent, 12, accuracy: 0.001)
        XCTAssertEqual(snapshot.aiSummedCPUPercent, 12, accuracy: 0.001)
        XCTAssertEqual(snapshot.aiCPUPercent, 3, accuracy: 0.001)
        XCTAssertEqual(snapshot.aiMemoryBytes, 1_024_000)
        XCTAssertEqual(snapshot.health, health)
        XCTAssertEqual(snapshot.sourceAvailability[SamplingSource.processList.rawValue], .available)
        XCTAssertEqual(snapshot.diagnostics, [.init(source: .coreUsage, message: "Core ticks unavailable")])
    }

    func testProcessListFailureWithoutPriorDataIsExplicitlyUnavailable() async {
        let collector = SnapshotCollector(
            processSample: {
                .failure(source: .processList, message: "ps exited 1", fallback: [])
            },
            coreSample: { .success([]) },
            gpuSample: { .success(.unavailable("GPU unavailable in test")) },
            healthSample: { .fixture(timestamp: Date(timeIntervalSince1970: 1_000)) }
        )

        let snapshot = await collector.collect()

        XCTAssertEqual(snapshot.processMetricAvailability, .unavailable(message: "ps exited 1"))
        XCTAssertNil(snapshot.leadingAIApplicationName)
        XCTAssertEqual(snapshot.sourceAvailability[SamplingSource.processList.rawValue], .failed(message: "ps exited 1"))
        XCTAssertFalse(snapshot.diagnostics.contains { $0.source == .processList })
    }

    func testProcessListFailureRetainsLastGoodMetricsAsStale() async {
        let samples = ProcessSampleSequence([
            .success([.claude(cpuPercent: 160)]),
            .failure(source: .processList, message: "ps timed out", fallback: [])
        ])
        let collector = SnapshotCollector(
            processSample: { await samples.next() },
            coreSample: { .success([]) },
            gpuSample: { .success(.unavailable("GPU unavailable in test")) },
            healthSample: { .fixture(timestamp: Date(timeIntervalSince1970: 1_000)) },
            logicalCoreCount: 8
        )

        _ = await collector.collect()
        let stale = await collector.collect()

        XCTAssertEqual(stale.processMetricAvailability, .stale(message: "ps timed out"))
        XCTAssertEqual(stale.aiSummedCPUPercent, 160, accuracy: 0.001)
        XCTAssertEqual(stale.aiCPUPercent, 20, accuracy: 0.001)
        XCTAssertEqual(stale.leadingAIApplicationName, "Claude")
        XCTAssertEqual(
            stale.sourceAvailability[SamplingSource.processList.rawValue],
            .failed(message: "Showing stale process metrics: ps timed out")
        )
    }

    func testWholeMacCPUIsClampedButSummedProcessCPUIsPreserved() async {
        let collector = SnapshotCollector(
            processSample: { .success([.claude(cpuPercent: 900)]) },
            coreSample: { .success([]) },
            gpuSample: { .success(.unavailable("GPU unavailable in test")) },
            healthSample: { .fixture(timestamp: Date(timeIntervalSince1970: 1_000)) },
            logicalCoreCount: 8
        )

        let snapshot = await collector.collect()

        XCTAssertEqual(snapshot.aiSummedCPUPercent, 900, accuracy: 0.001)
        XCTAssertEqual(snapshot.aiCPUPercent, 100, accuracy: 0.001)
    }

    func testWorkloadSourceFailureIsNotDuplicatedAsAggregateDiagnostic() async {
        let message = "Browser activity requires Automation access."
        let collector = SnapshotCollector(
            processSample: { .success([]) },
            coreSample: { .success([]) },
            gpuSample: { .success(.unavailable("GPU unavailable in test")) },
            healthSample: { .fixture(timestamp: Date(timeIntervalSince1970: 1_000)) },
            workloadSample: {
                WorkloadSample(
                    activities: [],
                    sources: ["browser": .permissionDenied(message: message)]
                )
            }
        )

        let snapshot = await collector.collect()

        XCTAssertEqual(snapshot.sourceAvailability["browser"], .permissionDenied(message: message))
        XCTAssertFalse(snapshot.diagnostics.contains { $0.source == .workloads && $0.message == message })
    }
}

private actor ProcessSampleSequence {
    private var samples: [SampleResult<[ProcessRecord]>]

    init(_ samples: [SampleResult<[ProcessRecord]>]) {
        self.samples = samples
    }

    func next() -> SampleResult<[ProcessRecord]> {
        samples.removeFirst()
    }
}

private extension ProcessRecord {
    static func claude(cpuPercent: Double) -> ProcessRecord {
        ProcessRecord(
            pid: 1,
            ppid: 0,
            cpuPercent: cpuPercent,
            memoryPercent: 1,
            rssKilobytes: 1_000,
            commandName: "Claude",
            arguments: "Claude"
        )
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
