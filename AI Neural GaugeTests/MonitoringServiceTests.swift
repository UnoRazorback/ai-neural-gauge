import XCTest
@testable import AI_Neural_Gauge

@MainActor
final class MonitoringServiceTests: XCTestCase {
    func testManualRefreshCollectsOnceWhilePaused() async {
        let collector = FixtureCollector(snapshot: .fixture())
        let service = MonitoringService(
            collector: collector,
            clock: TestMonitoringClock(),
            automaticallyStarts: false
        )

        service.pause()
        await service.refreshNow()

        XCTAssertTrue(service.isPaused)
        let collectionCount = await collector.collectionCount()
        XCTAssertEqual(collectionCount, 1)
        XCTAssertEqual(service.latestSnapshot.aiCPUPercent, 21)
        XCTAssertNotNil(service.lastRefresh)
    }

    func testManualRefreshForcesWorkloadCollection() async {
        let collector = FixtureCollector(snapshot: .fixture())
        let service = MonitoringService(
            collector: collector,
            clock: TestMonitoringClock(),
            automaticallyStarts: false
        )

        await service.refreshNow()

        let forceWorkloadArguments = await collector.forceWorkloadArguments()
        XCTAssertEqual(forceWorkloadArguments, [true])
    }

    func testPowerStateChangeReplacesScheduledInterval() async {
        let clock = TestMonitoringClock()
        let service = MonitoringService(
            collector: FixtureCollector(snapshot: .fixture()),
            clock: clock,
            automaticallyStarts: false
        )

        service.start()
        await clock.waitForSleepRequests(count: 1)
        service.updatePowerState(.fixture(powerSource: .battery))
        await clock.waitForSleepRequests(count: 2)
        await clock.waitForCancelledSleepCount(1)

        let intervals = await clock.requestedIntervals()
        let cancellationCount = await clock.cancelledSleepCount()
        XCTAssertEqual(intervals, [.seconds(5), .seconds(15)])
        XCTAssertEqual(cancellationCount, 1)
    }

    func testStartupCollectsBeforeSelectingBatteryCadence() async {
        let clock = TestMonitoringClock()
        let collector = FixtureCollector(snapshot: .fixture(powerSource: .battery))
        let service = MonitoringService(
            collector: collector,
            clock: clock,
            automaticallyStarts: true
        )

        await clock.waitForSleepRequests(count: 1)

        let intervals = await clock.requestedIntervals()
        let collectionCount = await collector.collectionCount()
        let forceWorkloadArguments = await collector.forceWorkloadArguments()
        XCTAssertEqual(collectionCount, 1)
        XCTAssertEqual(forceWorkloadArguments, [false])
        XCTAssertEqual(intervals, [.seconds(15)])
        service.pause()
    }

    func testPauseCancelsScheduledWork() async {
        let clock = TestMonitoringClock()
        let service = MonitoringService(
            collector: FixtureCollector(snapshot: .fixture()),
            clock: clock,
            automaticallyStarts: false
        )

        service.start()
        await clock.waitForSleepRequests(count: 1)
        service.pause()
        await clock.waitForCancelledSleepCount(1)

        XCTAssertTrue(service.isPaused)
        let cancellationCount = await clock.cancelledSleepCount()
        let intervals = await clock.requestedIntervals()
        XCTAssertEqual(cancellationCount, 1)
        XCTAssertEqual(intervals, [.seconds(5)])
    }

    func testStaleProcessMetricsDoNotAppendAFalseHistorySample() async {
        let collector = SequenceCollector(snapshots: [
            .fixture(timestamp: Date(timeIntervalSince1970: 1_000)),
            .fixture(
                timestamp: Date(timeIntervalSince1970: 1_005),
                processMetricAvailability: .stale(message: "ps timed out")
            )
        ])
        let service = MonitoringService(
            collector: collector,
            clock: TestMonitoringClock(),
            automaticallyStarts: false
        )

        await service.refreshNow()
        await service.refreshNow()

        XCTAssertEqual(service.latestSnapshot.history.count, 1)
        XCTAssertEqual(service.latestSnapshot.history.first?.timestamp, Date(timeIntervalSince1970: 1_000))
        XCTAssertEqual(service.assessment.primaryExplanationCategory, .processMetricsStale)
    }
}

private actor FixtureCollector: SnapshotCollecting {
    private let snapshot: DashboardSnapshot
    private var count = 0
    private var recordedForceWorkloadArguments: [Bool] = []

    init(snapshot: DashboardSnapshot) {
        self.snapshot = snapshot
    }

    func collect(forceWorkloads: Bool) async -> DashboardSnapshot {
        count += 1
        recordedForceWorkloadArguments.append(forceWorkloads)
        return snapshot
    }

    func collectionCount() -> Int { count }
    func forceWorkloadArguments() -> [Bool] { recordedForceWorkloadArguments }
}

private actor SequenceCollector: SnapshotCollecting {
    private var snapshots: [DashboardSnapshot]

    init(snapshots: [DashboardSnapshot]) {
        self.snapshots = snapshots
    }

    func collect(forceWorkloads: Bool) -> DashboardSnapshot {
        snapshots.removeFirst()
    }
}

private actor TestMonitoringClock: MonitoringClock {
    private var intervals: [Duration] = []
    private var cancellationCount = 0
    private var sleepRequestWaiters: [CheckedContinuation<Void, Never>] = []
    private var cancellationWaiters: [CheckedContinuation<Void, Never>] = []

    func now() -> Date { Date(timeIntervalSince1970: 2_000) }

    func sleep(for duration: Duration) async throws {
        intervals.append(duration)
        let requestWaiters = sleepRequestWaiters
        sleepRequestWaiters.removeAll()
        requestWaiters.forEach { $0.resume() }
        do {
            try await Task.sleep(for: .seconds(3_600))
        } catch {
            cancellationCount += 1
            let waiters = cancellationWaiters
            cancellationWaiters.removeAll()
            waiters.forEach { $0.resume() }
            throw error
        }
    }

    func waitForSleepRequests(count: Int) async {
        guard intervals.count < count else { return }
        await withCheckedContinuation { sleepRequestWaiters.append($0) }
    }

    func waitForCancelledSleepCount(_ count: Int) async {
        guard cancellationCount < count else { return }
        await withCheckedContinuation { cancellationWaiters.append($0) }
    }

    func requestedIntervals() -> [Duration] { intervals }
    func cancelledSleepCount() -> Int { cancellationCount }
}

private extension DashboardSnapshot {
    static func fixture(
        timestamp: Date = Date(timeIntervalSince1970: 2_000),
        powerSource: PowerSource = .ac,
        processMetricAvailability: ProcessMetricAvailability = .available
    ) -> DashboardSnapshot {
        DashboardSnapshot(
            timestamp: timestamp,
            isAvailable: true,
            health: .fixture(powerSource: powerSource),
            aiCPUPercent: 21,
            aiMemoryBytes: 2_048,
            leadingAIApplicationName: "Claude",
            hasActiveLocalModel: false,
            processMetricAvailability: processMetricAvailability
        )
    }
}

private extension SystemHealthSnapshot {
    static func fixture(powerSource: PowerSource) -> SystemHealthSnapshot {
        SystemHealthSnapshot(
            timestamp: Date(timeIntervalSince1970: 2_000),
            systemCPUPercent: 20,
            perCoreCPUPercent: [20],
            availableMemoryBytes: 8_000_000_000,
            memoryPressure: .normal,
            swapUsedBytes: 0,
            thermalState: .nominal,
            powerSource: powerSource,
            isLowPowerModeEnabled: false,
            batteryChargePercent: 75
        )
    }
}
