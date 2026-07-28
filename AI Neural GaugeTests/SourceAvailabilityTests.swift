import XCTest
@testable import AI_Neural_Gauge

final class SourceAvailabilityTests: XCTestCase {
    func testLocalModelSourcesPollAtMostOncePerFifteenSeconds() async {
        let counter = InvocationCounter()
        let sampler = WorkloadSourceSampler(
            browser: BrowserActivityScanner(commandRunner: { _ in "[]" }),
            ollamaSample: {
                counter.incrementSynchronously()
                return []
            },
            lmStudioSample: { [] },
            localModelInterval: 15
        )

        _ = await sampler.sample(now: Date(timeIntervalSince1970: 0))
        _ = await sampler.sample(now: Date(timeIntervalSince1970: 5))
        _ = await sampler.sample(now: Date(timeIntervalSince1970: 10))
        _ = await sampler.sample(now: Date(timeIntervalSince1970: 15))

        XCTAssertEqual(counter.valueSynchronously(), 2)
    }

    func testForcedLocalModelRefreshBypassesElapsedInterval() async {
        let counter = InvocationCounter()
        let sampler = WorkloadSourceSampler(
            browser: BrowserActivityScanner(commandRunner: { _ in "[]" }),
            ollamaSample: {
                counter.incrementSynchronously()
                return []
            },
            lmStudioSample: { [] }
        )

        _ = await sampler.sample(now: Date(timeIntervalSince1970: 0))
        _ = await sampler.sample(
            now: Date(timeIntervalSince1970: 5),
            forceLocalModels: true
        )

        XCTAssertEqual(counter.valueSynchronously(), 2)
    }

    func testUnavailableBrowserSourceIsRepresentedOnceBySourceAvailability() async {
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
        XCTAssertFalse(snapshot.diagnostics.contains(.init(source: .workloads, message: "Browser activity requires Automation access.")))
    }
}

private final class InvocationCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0

    func incrementSynchronously() {
        lock.lock()
        count += 1
        lock.unlock()
    }

    func valueSynchronously() -> Int {
        lock.lock()
        defer { lock.unlock() }
        return count
    }
}

private extension SystemHealthSnapshot {
    static func fixture(timestamp: Date) -> SystemHealthSnapshot {
        SystemHealthSnapshot(timestamp: timestamp, systemCPUPercent: 0, perCoreCPUPercent: [], availableMemoryBytes: 1, memoryPressure: .normal, swapUsedBytes: 0, thermalState: .nominal, powerSource: .ac, isLowPowerModeEnabled: false, batteryChargePercent: 100)
    }
}
