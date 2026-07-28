import XCTest
@testable import AI_Neural_Gauge

final class SourceAvailabilityTests: XCTestCase {
    func testLocalModelSourcesPollAtMostOncePerFifteenSeconds() async {
        let counter = InvocationCounter()
        let sampler = WorkloadSourceSampler(
            browser: BrowserActivityScanner(commandRunner: { _ in "[]" }),
            ollamaSample: {
                counter.incrementSynchronously()
                return LocalModelSourceSample(activities: [], availability: .available)
            },
            lmStudioSample: {
                LocalModelSourceSample(activities: [], availability: .available)
            },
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
                return LocalModelSourceSample(activities: [], availability: .available)
            },
            lmStudioSample: {
                LocalModelSourceSample(activities: [], availability: .available)
            }
        )

        _ = await sampler.sample(now: Date(timeIntervalSince1970: 0))
        _ = await sampler.sample(
            now: Date(timeIntervalSince1970: 5),
            forceLocalModels: true
        )

        XCTAssertEqual(counter.valueSynchronously(), 2)
    }

    func testConcurrentLocalModelSamplesCoalesceInFlightRequests() async {
        let counter = BlockingInvocationCounter()
        let joinGate = LocalModelJoinGate()
        let sampler = WorkloadSourceSampler(
            browser: BrowserActivityScanner(commandRunner: { _ in "[]" }),
            ollamaSample: {
                counter.incrementAndBlock()
                return LocalModelSourceSample(activities: [], availability: .available)
            },
            lmStudioSample: {
                LocalModelSourceSample(activities: [], availability: .available)
            },
            localModelInterval: 15,
            localModelSampleJoinObserver: { await joinGate.waitUntilReleased() }
        )
        let timestamp = Date(timeIntervalSince1970: 0)

        let first = Task.detached { await sampler.sample(now: timestamp) }
        let didStart = await counter.waitForFirstInvocation()
        XCTAssertTrue(didStart)

        let concurrentSamples = (0 ..< 3).map { _ in
            Task.detached {
                await sampler.sample(now: timestamp, forceLocalModels: true)
            }
        }

        await joinGate.waitForJoinCount(3)
        await joinGate.release()
        counter.release()

        _ = await first.value
        for sample in concurrentSamples {
            _ = await sample.value
        }

        XCTAssertEqual(counter.valueSynchronously(), 1)
    }

    func testLocalModelSourceAvailabilityComesFromEndpointResults() async {
        let sampler = WorkloadSourceSampler(
            browser: BrowserActivityScanner(commandRunner: { _ in "[]" }),
            ollamaSample: {
                LocalModelSourceSample(
                    activities: [],
                    availability: .failed(message: "Endpoint did not respond.")
                )
            },
            lmStudioSample: {
                LocalModelSourceSample(
                    activities: [],
                    availability: .available
                )
            }
        )

        let sample = await sampler.sample(
            now: Date(timeIntervalSince1970: 0),
            forceLocalModels: true
        )

        XCTAssertNotEqual(sample.sources["ollama"], .available)
        XCTAssertEqual(sample.sources["lmStudio"], .available)
    }

    func testUnavailableBrowserSourceIsRepresentedOnceBySourceAvailability() async {
        let timestamp = Date(timeIntervalSince1970: 1_000)
        let collector = SnapshotCollector(
            processSample: { .success([]) },
            coreSample: { .success([]) },
            gpuSample: { .success(.unavailable("test")) },
            healthSample: { .fixture(timestamp: timestamp) },
            workloadSample: { _ in
                WorkloadSample(
                    activities: [],
                    sources: ["browser": .permissionDenied(message: "Browser activity requires Automation access.")]
                )
            },
            now: { timestamp }
        )

        let snapshot = await collector.collect(forceWorkloads: false)

        XCTAssertEqual(snapshot.activities, [])
        XCTAssertEqual(snapshot.sourceAvailability["browser"], .permissionDenied(message: "Browser activity requires Automation access."))
        XCTAssertFalse(snapshot.diagnostics.contains(.init(source: .workloads, message: "Browser activity requires Automation access.")))
    }
}

private actor LocalModelJoinGate {
    private var joinedCount = 0
    private var joinWaiters = [(count: Int, continuation: CheckedContinuation<Void, Never>)]()
    private var releaseWaiters = [CheckedContinuation<Void, Never>]()
    private var isReleased = false

    func waitUntilReleased() async {
        joinedCount += 1
        let readyWaiters = joinWaiters.filter { $0.count <= joinedCount }
        joinWaiters.removeAll { $0.count <= joinedCount }
        readyWaiters.forEach { $0.continuation.resume() }

        guard !isReleased else { return }
        await withCheckedContinuation { continuation in
            releaseWaiters.append(continuation)
        }
    }

    func waitForJoinCount(_ target: Int) async {
        guard joinedCount < target else { return }
        await withCheckedContinuation { continuation in
            joinWaiters.append((target, continuation))
        }
    }

    func release() {
        isReleased = true
        let waiters = releaseWaiters
        releaseWaiters.removeAll()
        waiters.forEach { $0.resume() }
    }
}

private final class BlockingInvocationCounter: @unchecked Sendable {
    private let lock = NSLock()
    private let condition = NSCondition()
    private let firstInvocation: AsyncStream<Void>
    private let firstInvocationContinuation: AsyncStream<Void>.Continuation
    private var count = 0
    private var isReleased = false

    init() {
        let stream = AsyncStream.makeStream(of: Void.self)
        firstInvocation = stream.stream
        firstInvocationContinuation = stream.continuation
    }

    func incrementAndBlock() {
        lock.lock()
        count += 1
        lock.unlock()
        firstInvocationContinuation.yield()

        condition.lock()
        while !isReleased {
            condition.wait()
        }
        condition.unlock()
    }

    func waitForFirstInvocation() async -> Bool {
        for await _ in firstInvocation {
            return true
        }
        return false
    }

    func release() {
        condition.lock()
        isReleased = true
        condition.broadcast()
        condition.unlock()
    }

    func valueSynchronously() -> Int {
        lock.lock()
        defer { lock.unlock() }
        return count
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
