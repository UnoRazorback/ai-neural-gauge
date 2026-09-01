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

    func testWakeWhilePausedForcesOneCollectionWithoutRestartingSchedule() async {
        let clock = TestMonitoringClock()
        let collector = FixtureCollector(snapshot: .fixture())
        let service = MonitoringService(
            collector: collector,
            clock: clock,
            automaticallyStarts: false
        )
        service.pause()

        await service.localAIActivityWakeHintReceived()

        let forceArguments = await collector.forceWorkloadArguments()
        let requestedIntervals = await clock.requestedIntervals()
        XCTAssertTrue(service.isPaused)
        XCTAssertEqual(forceArguments, [true])
        XCTAssertTrue(requestedIntervals.isEmpty)
    }

    func testDuplicateWakeHintsInsideOneSecondAreDropped() async {
        let clock = TestMonitoringClock(now: Date(timeIntervalSince1970: 2_000))
        let collector = FixtureCollector(snapshot: .fixture())
        let service = MonitoringService(
            collector: collector,
            clock: clock,
            automaticallyStarts: false
        )

        await service.localAIActivityWakeHintReceived()
        await service.localAIActivityWakeHintReceived()
        await clock.setNow(Date(timeIntervalSince1970: 2_001))
        await service.localAIActivityWakeHintReceived()

        let forceArguments = await collector.forceWorkloadArguments()
        XCTAssertEqual(forceArguments, [true, true])
    }

    func testWakeDuringNonForcedRefreshQueuesExactlyOneForcedFollowUp() async {
        let collector = BlockingCollector()
        let service = MonitoringService(
            collector: collector,
            clock: TestMonitoringClock(now: Date(timeIntervalSince1970: 2_000)),
            automaticallyStarts: false
        )

        service.start()
        let initialStarted = await collector.waitForCollectionCount(1)
        XCTAssertTrue(initialStarted)
        let firstWake = Task { await service.localAIActivityWakeHintReceived() }
        await Task.yield()
        let duplicateWake = Task { await service.localAIActivityWakeHintReceived() }
        await Task.yield()

        await collector.releaseCollection(at: 0)
        let followUpStarted = await collector.waitForCollectionCount(2)
        XCTAssertTrue(followUpStarted)
        await collector.releaseCollection(at: 1)
        _ = await firstWake.value
        _ = await duplicateWake.value

        let forceArguments = await collector.forceWorkloadArguments()
        XCTAssertEqual(forceArguments, [false, true])
        service.pause()
    }

    func testManualRefreshDuringNonForcedCollectionRunsOneForcedFollowUpForAllManualCallers() async {
        let collector = BlockingCollector()
        let service = MonitoringService(
            collector: collector,
            clock: TestMonitoringClock(),
            automaticallyStarts: false
        )

        service.start()
        let startedInitialCollection = await collector.waitForCollectionCount(1)
        let initialForceArguments = await collector.forceWorkloadArguments()
        XCTAssertTrue(startedInitialCollection)
        XCTAssertEqual(initialForceArguments, [false])

        let firstManual = Task { await service.refreshNow() }
        await Task.yield()
        let secondManual = Task { await service.refreshNow() }
        await Task.yield()

        await collector.releaseCollection(at: 0)
        guard await collector.waitForCollectionCount(2) else {
            XCTFail("Manual callers returned without starting the required forced follow-up")
            _ = await firstManual.value
            _ = await secondManual.value
            return
        }

        let overlappingForceArguments = await collector.forceWorkloadArguments()
        XCTAssertEqual(overlappingForceArguments, [false, true])
        XCTAssertEqual(service.latestSnapshot.timestamp, Date(timeIntervalSince1970: 1_000))

        await collector.releaseCollection(at: 1)
        _ = await firstManual.value
        _ = await secondManual.value

        let finalForceArguments = await collector.forceWorkloadArguments()
        XCTAssertEqual(finalForceArguments, [false, true])
        XCTAssertEqual(service.latestSnapshot.timestamp, Date(timeIntervalSince1970: 1_001))
        service.pause()
    }

    func testScheduledStartDuringForcedManualRefreshSharesForcedCollection() async {
        let collector = BlockingCollector()
        let service = MonitoringService(
            collector: collector,
            clock: TestMonitoringClock(),
            automaticallyStarts: false
        )

        let manual = Task { await service.refreshNow() }
        let startedManualCollection = await collector.waitForCollectionCount(1)
        let initialForceArguments = await collector.forceWorkloadArguments()
        XCTAssertTrue(startedManualCollection)
        XCTAssertEqual(initialForceArguments, [true])

        service.start()
        await Task.yield()
        await collector.releaseCollection(at: 0)
        _ = await manual.value
        await Task.yield()

        let finalForceArguments = await collector.forceWorkloadArguments()
        XCTAssertEqual(finalForceArguments, [true])
        XCTAssertEqual(service.latestSnapshot.timestamp, Date(timeIntervalSince1970: 1_000))
        service.pause()
    }

    func testConcurrentManualRefreshesPublishBeforeEveryCallerReturns() async {
        let collector = BlockingCollector()
        let service = MonitoringService(
            collector: collector,
            clock: TestMonitoringClock(),
            automaticallyStarts: false
        )

        let firstManual = Task { await service.refreshNow() }
        let startedManualCollection = await collector.waitForCollectionCount(1)
        XCTAssertTrue(startedManualCollection)
        let secondManual = Task { await service.refreshNow() }
        await Task.yield()

        await collector.releaseCollection(at: 0)
        _ = await secondManual.value

        let forceArguments = await collector.forceWorkloadArguments()
        XCTAssertEqual(forceArguments, [true])
        XCTAssertEqual(service.latestSnapshot.timestamp, Date(timeIntervalSince1970: 1_000))
        _ = await firstManual.value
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

    func testCoreMonitoringDiagnosticUsesPublishedSnapshotAndPauseState() async {
        let service = MonitoringService(
            collector: FixtureCollector(snapshot: .fixture()),
            clock: TestMonitoringClock(),
            automaticallyStarts: false
        )

        XCTAssertEqual(service.coreMonitoringDiagnostic, .unavailable)

        await service.refreshNow()
        XCTAssertEqual(service.coreMonitoringDiagnostic, .available)

        service.pause()
        XCTAssertEqual(service.coreMonitoringDiagnostic, .paused)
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

private actor BlockingCollector: SnapshotCollecting {
    private var forceArguments: [Bool] = []
    private var releaseContinuations: [Int: CheckedContinuation<Void, Never>] = [:]
    private var releasedCollections: Set<Int> = []

    func collect(forceWorkloads: Bool) async -> DashboardSnapshot {
        let index = forceArguments.count
        forceArguments.append(forceWorkloads)
        if releasedCollections.remove(index) == nil {
            await withCheckedContinuation { continuation in
                releaseContinuations[index] = continuation
            }
        }
        return .fixture(timestamp: Date(timeIntervalSince1970: 1_000 + Double(index)))
    }

    func waitForCollectionCount(_ expectedCount: Int) async -> Bool {
        for _ in 0..<100 {
            if forceArguments.count >= expectedCount { return true }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return forceArguments.count >= expectedCount
    }

    func releaseCollection(at index: Int) {
        if let continuation = releaseContinuations.removeValue(forKey: index) {
            continuation.resume()
        } else {
            releasedCollections.insert(index)
        }
    }

    func forceWorkloadArguments() -> [Bool] {
        forceArguments
    }
}

private actor TestMonitoringClock: MonitoringClock {
    private var currentDate: Date
    private var intervals: [Duration] = []
    private var cancellationCount = 0
    private var sleepRequestWaiters: [CheckedContinuation<Void, Never>] = []
    private var cancellationWaiters: [CheckedContinuation<Void, Never>] = []

    init(now: Date = Date(timeIntervalSince1970: 2_000)) {
        currentDate = now
    }

    func now() -> Date { currentDate }
    func setNow(_ date: Date) { currentDate = date }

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
