import XCTest
@testable import AI_Neural_Gauge

final class SourceAvailabilityTests: XCTestCase {
    func testLlamaServerDeathExpiresEvidenceAndRestartReplacesModel() async {
        let counter = InvocationCounter()
        let sampler = WorkloadSourceSampler(
            ollamaSample: { .idle(backend: .ollama, sampledAt: .now) },
            lmStudioSample: { .idle(backend: .lmStudio, sampledAt: .now) },
            llamaCppSample: {
                counter.incrementSynchronously()
                let index = counter.valueSynchronously()
                let time = Date(timeIntervalSince1970: [0, 100, 115, 250, 265][min(index, 4)])
                if index == 2 || index == 3 { return .failed(backend: .llamaCpp, message: "Unavailable", sampledAt: time) }
                return LlamaCppStatusClient(responseLoader: { url in
                    .response(statusCode: 200, data: Data((url.path == "/health" ? #"{"status":"ok"}"# : (index == 1 ? #"{"data":[{"id":"gemma"}]}"# : #"{"data":[{"id":"gpt-oss"}]}"#)).utf8))
                }).sample(now: time)
            }
        )
        let first = await sampler.sample(now: Date(timeIntervalSince1970: 100), forceLocalModels: true)
        XCTAssertEqual(first.backendStates.first { $0.backend == .llamaCpp }?.model, "gemma")
        XCTAssertEqual(first.sources["llamaCpp"], .available)
        let dead = await sampler.sample(now: Date(timeIntervalSince1970: 115), forceLocalModels: true)
        XCTAssertEqual(dead.backendStates.first { $0.backend == .llamaCpp }?.isStale, true)
        XCTAssertFalse(dead.activities.contains { $0.kind == .llamaCpp })
        let expired = await sampler.sample(now: Date(timeIntervalSince1970: 250), forceLocalModels: true)
        XCTAssertEqual(expired.backendStates.first { $0.backend == .llamaCpp }?.status, .disconnected)
        XCTAssertNil(expired.backendStates.first { $0.backend == .llamaCpp }?.model)
        let restarted = await sampler.sample(now: Date(timeIntervalSince1970: 265), forceLocalModels: true)
        XCTAssertEqual(restarted.backendStates.first { $0.backend == .llamaCpp }?.model, "gpt-oss")
        XCTAssertEqual(restarted.backendStates.first { $0.backend == .llamaCpp }?.isStale, false)
    }

    func testMixedBackendSnapshotKeepsDisconnectedDetailIndividualAndAggregateFalse() {
        let disconnected = LocalBackendState(
            backend: .ollama,
            status: .disconnected,
            model: nil,
            provenance: .backendReported,
            sampledAt: Date(timeIntervalSince1970: 100),
            isStale: false,
            failureMessage: "GET http://127.0.0.1/private/path"
        )
        let loaded = LocalBackendState(
            backend: .lmStudio,
            status: .loaded,
            model: "private-model-name",
            provenance: .backendReported,
            sampledAt: Date(timeIntervalSince1970: 100),
            isStale: false,
            failureMessage: nil
        )

        let detail = OperationalStatusPresentation.backendDetail(disconnected)

        XCTAssertEqual(detail, "Ollama is unavailable. Core monitoring still works.")
        XCTAssertFalse(detail.contains(OperationalStatusPresentation.noSupportedLocalBackend))
        XCTAssertFalse(
            OperationalStatusPresentation.hasNoSupportedLocalBackend([disconnected, loaded])
        )
    }

    func testAggregateBackendEmptyStateRequiresEveryKnownBackendDisconnectedOrAbsent() {
        let disconnected = LocalBackendState(
            backend: .ollama,
            status: .disconnected,
            model: nil,
            provenance: .backendReported,
            sampledAt: Date(timeIntervalSince1970: 100),
            isStale: false,
            failureMessage: nil
        )

        XCTAssertTrue(OperationalStatusPresentation.hasNoSupportedLocalBackend([]))
        XCTAssertTrue(
            OperationalStatusPresentation.hasNoSupportedLocalBackend([disconnected])
        )
        XCTAssertEqual(
            OperationalStatusPresentation.noSupportedLocalBackend,
            "No supported local backend detected. Core AI process and system-health monitoring remain available."
        )
    }

    func testFailedOptionalSourceWordingNamesOnlyThatBackend() {
        let detail = OperationalStatusPresentation.sourceDetail(
            "ollama",
            availability: .failed(message: "response body at /private/path")
        )

        XCTAssertEqual(detail, "Ollama is unavailable. Core monitoring still works.")
        XCTAssertFalse(detail.contains(OperationalStatusPresentation.noSupportedLocalBackend))
        XCTAssertFalse(detail.contains("private/path"))
    }

    func testSafeLoadedPresentationNeverClaimsActivityOrExposesModelName() {
        let state = LocalBackendState(
            backend: .ollama,
            status: .loaded,
            model: "private-model-name",
            provenance: .backendReported,
            sampledAt: Date(timeIntervalSince1970: 100),
            isStale: false,
            failureMessage: "GET http://127.0.0.1/private/path"
        )

        let detail = OperationalStatusPresentation.backendDetail(state)

        XCTAssertEqual(detail, "A model is loaded; active inference is not proven.")
        XCTAssertFalse(detail.contains("private-model-name"))
        XCTAssertFalse(detail.contains("http"))
    }

    func testSafeEmptyStateWordingIsExactAndIgnoresRawFailures() {
        XCTAssertEqual(
            OperationalStatusPresentation.noSupportedLocalBackend,
            "No supported local backend detected. Core AI process and system-health monitoring remain available."
        )
        XCTAssertEqual(
            OperationalStatusPresentation.processMetricsDetail(
                .unavailable(message: "/private/path: ps failed")
            ),
            "macOS process metrics are unavailable for this sample."
        )
        XCTAssertEqual(
            OperationalStatusPresentation.pausedMonitoring,
            "Monitoring is paused. Values are from the last completed sample."
        )
    }

    func testStaleBackendPresentationRetainsSafeStatusWithoutFailureText() {
        let state = LocalBackendState(
            backend: .lmStudio,
            status: .loaded,
            model: "private-model-name",
            provenance: .backendReported,
            sampledAt: Date(timeIntervalSince1970: 100),
            isStale: true,
            failureMessage: "response body at /private/path"
        )

        let detail = OperationalStatusPresentation.backendDetail(state)

        XCTAssertEqual(
            detail,
            "A model is loaded; active inference is not proven. Status is from the last completed backend check."
        )
        XCTAssertFalse(detail.contains("private-model-name"))
        XCTAssertFalse(detail.contains("private/path"))
    }

    func testLocalModelSourcesPollAtMostOncePerFifteenSeconds() async {
        let counter = InvocationCounter()
        let sampler = WorkloadSourceSampler(
            browser: BrowserActivityScanner(commandRunner: { _ in "[]" }),
            ollamaSample: {
                counter.incrementSynchronously()
                return .idle(backend: .ollama, sampledAt: Date(timeIntervalSince1970: 0))
            },
            lmStudioSample: {
                .idle(backend: .lmStudio, sampledAt: Date(timeIntervalSince1970: 0))
            },
            localModelInterval: 15
        )

        _ = await sampler.sample(now: Date(timeIntervalSince1970: 0))
        _ = await sampler.sample(now: Date(timeIntervalSince1970: 5))
        _ = await sampler.sample(now: Date(timeIntervalSince1970: 10))
        _ = await sampler.sample(now: Date(timeIntervalSince1970: 15))

        XCTAssertEqual(counter.valueSynchronously(), 2)
    }

    func testLocalAIActivitySamplesEveryNormalWorkloadSampleWithoutChangingBackendPolling() async {
        let backendCounter = InvocationCounter()
        let activityCounter = InvocationCounter()
        let sampler = WorkloadSourceSampler(
            browser: BrowserActivityScanner(commandRunner: { _ in "[]" }),
            ollamaSample: {
                backendCounter.incrementSynchronously()
                return .idle(backend: .ollama, sampledAt: Date(timeIntervalSince1970: 0))
            },
            lmStudioSample: {
                .idle(backend: .lmStudio, sampledAt: Date(timeIntervalSince1970: 0))
            },
            localAIActivitySample: { _ in
                activityCounter.incrementSynchronously()
                return .notConfigured
            },
            localModelInterval: 15
        )

        _ = await sampler.sample(now: Date(timeIntervalSince1970: 0))
        _ = await sampler.sample(now: Date(timeIntervalSince1970: 5))
        _ = await sampler.sample(now: Date(timeIntervalSince1970: 10))
        _ = await sampler.sample(now: Date(timeIntervalSince1970: 15))

        XCTAssertEqual(activityCounter.valueSynchronously(), 4)
        XCTAssertEqual(backendCounter.valueSynchronously(), 2)
    }

    func testLocalAIActivityIsMappedIndependentlyOfBackendRefreshAndCarriesSafeState() async throws {
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        let activityID = UUID(uuidString: "44444444-4444-4444-8444-444444444444")!
        let record = LocalAIActivityRecord(
            schemaVersion: 1,
            activityID: activityID,
            producerID: "com.rayconsulting.localocr",
            producerRole: .mcp,
            platform: .macos,
            runtimeFamily: .foundationModels,
            runtimeIdentifier: "SystemLanguageModel.default",
            route: .onDevice,
            operation: .generation,
            productTask: .extract,
            state: .active,
            startedAt: now.addingTimeInterval(-30),
            heartbeatAt: now.addingTimeInterval(-5),
            expiresAt: now.addingTimeInterval(40),
            endedAt: nil,
            outcome: nil,
            evidence: .participatingAppReported
        )
        let ledger = LocalAIActivityLedgerSnapshot(
            active: [record],
            recent: [],
            state: .available(activeCount: 1, recentCount: 0, rejectedCount: 0),
            validationCounts: [:]
        )
        let sampler = WorkloadSourceSampler(
            browser: BrowserActivityScanner(commandRunner: { _ in "[]" }),
            ollamaSample: { .idle(backend: .ollama, sampledAt: now) },
            lmStudioSample: { .idle(backend: .lmStudio, sampledAt: now) },
            localAIActivitySample: { _ in ledger }
        )

        _ = await sampler.sample(now: now)
        let cachedBackendSample = await sampler.sample(now: now.addingTimeInterval(5))

        let activity = try XCTUnwrap(
            cachedBackendSample.activities.first { $0.kind == .localAIActivity }
        )
        XCTAssertEqual(activity.sourceID, activityID.uuidString)
        XCTAssertEqual(activity.provenance, .appReported)
        XCTAssertEqual(
            cachedBackendSample.sources["localAIActivity"],
            .available
        )
        XCTAssertEqual(
            cachedBackendSample.localAIActivityState,
            .available(activeCount: 1, recentCount: 0, rejectedCount: 0)
        )
        XCTAssertTrue(
            cachedBackendSample.backendStates.allSatisfy { $0.provenance == .backendReported }
        )
    }

    func testLocalModelPollingFloorCannotBeConfiguredBelowFifteenSeconds() async {
        let counter = InvocationCounter()
        let sampler = WorkloadSourceSampler(
            browser: BrowserActivityScanner(commandRunner: { _ in "[]" }),
            ollamaSample: {
                counter.incrementSynchronously()
                return .idle(backend: .ollama, sampledAt: Date(timeIntervalSince1970: 0))
            },
            lmStudioSample: {
                .idle(backend: .lmStudio, sampledAt: Date(timeIntervalSince1970: 0))
            },
            localModelInterval: 1
        )

        _ = await sampler.sample(now: Date(timeIntervalSince1970: 0))
        _ = await sampler.sample(now: Date(timeIntervalSince1970: 14))
        _ = await sampler.sample(now: Date(timeIntervalSince1970: 15))

        XCTAssertEqual(counter.valueSynchronously(), 2)
    }

    func testForcedLocalModelRefreshBypassesElapsedInterval() async {
        let counter = InvocationCounter()
        let sampler = WorkloadSourceSampler(
            browser: BrowserActivityScanner(commandRunner: { _ in "[]" }),
            ollamaSample: {
                counter.incrementSynchronously()
                return .idle(backend: .ollama, sampledAt: Date(timeIntervalSince1970: 0))
            },
            lmStudioSample: {
                .idle(backend: .lmStudio, sampledAt: Date(timeIntervalSince1970: 0))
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
                return .idle(backend: .ollama, sampledAt: Date(timeIntervalSince1970: 0))
            },
            lmStudioSample: {
                .idle(backend: .lmStudio, sampledAt: Date(timeIntervalSince1970: 0))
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
                .failed(
                    backend: .ollama,
                    message: "Endpoint did not respond.",
                    sampledAt: Date(timeIntervalSince1970: 0)
                )
            },
            lmStudioSample: {
                .idle(backend: .lmStudio, sampledAt: Date(timeIntervalSince1970: 0))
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

    func testRecentSuccessfulBackendStateSurvivesFailureAsStale() async throws {
        let sequence = LockedSampleSequence([
            LocalModelSourceSample(
                activities: [],
                availability: .available,
                backendState: LocalBackendState(
                    backend: .ollama,
                    status: .loaded,
                    model: "qwen",
                    provenance: .backendReported,
                    sampledAt: Date(timeIntervalSince1970: 100),
                    isStale: false,
                    failureMessage: nil
                )
            ),
            LocalModelSourceSample.failed(
                backend: .ollama,
                message: "Local endpoint could not be reached.",
                sampledAt: Date(timeIntervalSince1970: 128)
            )
        ])
        let sampler = WorkloadSourceSampler(
            browser: BrowserActivityScanner(commandRunner: { _ in "[]" }),
            ollamaSample: { sequence.next() },
            lmStudioSample: {
                LocalModelSourceSample.idle(
                    backend: .lmStudio,
                    sampledAt: Date(timeIntervalSince1970: 100)
                )
            }
        )

        _ = await sampler.sample(
            now: Date(timeIntervalSince1970: 100),
            forceLocalModels: true
        )
        let failed = await sampler.sample(
            now: Date(timeIntervalSince1970: 128),
            forceLocalModels: true
        )

        let state = try XCTUnwrap(failed.backendStates.first { $0.backend == .ollama })
        XCTAssertEqual(state.status, .loaded)
        XCTAssertTrue(state.isStale)
        XCTAssertEqual(state.failureMessage, "Local endpoint could not be reached.")
    }

    func testStaleBackendEvidenceExpiresAfterTwoMinutes() async throws {
        let sequence = LockedSampleSequence([
            LocalModelSourceSample(
                activities: [],
                availability: .available,
                backendState: LocalBackendState(
                    backend: .ollama,
                    status: .loaded,
                    model: "qwen",
                    provenance: .backendReported,
                    sampledAt: Date(timeIntervalSince1970: 100),
                    isStale: false,
                    failureMessage: nil
                )
            ),
            LocalModelSourceSample.failed(
                backend: .ollama,
                message: "Local endpoint could not be reached.",
                sampledAt: Date(timeIntervalSince1970: 221)
            )
        ])
        let sampler = WorkloadSourceSampler(
            browser: BrowserActivityScanner(commandRunner: { _ in "[]" }),
            ollamaSample: { sequence.next() },
            lmStudioSample: {
                LocalModelSourceSample.idle(
                    backend: .lmStudio,
                    sampledAt: Date(timeIntervalSince1970: 100)
                )
            }
        )

        _ = await sampler.sample(
            now: Date(timeIntervalSince1970: 100),
            forceLocalModels: true
        )
        let sample = await sampler.sample(
            now: Date(timeIntervalSince1970: 221),
            forceLocalModels: true
        )

        let state = try XCTUnwrap(sample.backendStates.first { $0.backend == .ollama })
        XCTAssertEqual(state.status, .disconnected)
        XCTAssertNil(state.model)
        XCTAssertFalse(state.isStale)
    }

    func testFailedBackendStateTimestampControlsStaleExpiryWhenBatchTimestampDiffers() async throws {
        let sequence = LockedSampleSequence([
            LocalModelSourceSample(
                activities: [],
                availability: .available,
                backendState: LocalBackendState(
                    backend: .ollama,
                    status: .loaded,
                    model: "qwen",
                    provenance: .backendReported,
                    sampledAt: Date(timeIntervalSince1970: 100),
                    isStale: false,
                    failureMessage: nil
                )
            ),
            LocalModelSourceSample.failed(
                backend: .ollama,
                message: "Local endpoint could not be reached.",
                sampledAt: Date(timeIntervalSince1970: 221)
            )
        ])
        let sampler = WorkloadSourceSampler(
            browser: BrowserActivityScanner(commandRunner: { _ in "[]" }),
            ollamaSample: { sequence.next() },
            lmStudioSample: {
                LocalModelSourceSample.idle(
                    backend: .lmStudio,
                    sampledAt: Date(timeIntervalSince1970: 100)
                )
            }
        )

        _ = await sampler.sample(
            now: Date(timeIntervalSince1970: 100),
            forceLocalModels: true
        )
        let sample = await sampler.sample(
            now: Date(timeIntervalSince1970: 128),
            forceLocalModels: true
        )

        let state = try XCTUnwrap(sample.backendStates.first { $0.backend == .ollama })
        XCTAssertEqual(state.status, .disconnected)
        XCTAssertNil(state.model)
        XCTAssertFalse(state.isStale)
    }

    func testFailureTimestampBeforeSuccessfulEvidenceIsNotRetainedAsStale() async throws {
        let sequence = LockedSampleSequence([
            LocalModelSourceSample(
                activities: [],
                availability: .available,
                backendState: LocalBackendState(
                    backend: .ollama,
                    status: .loaded,
                    model: "qwen",
                    provenance: .backendReported,
                    sampledAt: Date(timeIntervalSince1970: 100),
                    isStale: false,
                    failureMessage: nil
                )
            ),
            LocalModelSourceSample.failed(
                backend: .ollama,
                message: "Local endpoint could not be reached.",
                sampledAt: Date(timeIntervalSince1970: 99)
            )
        ])
        let sampler = WorkloadSourceSampler(
            browser: BrowserActivityScanner(commandRunner: { _ in "[]" }),
            ollamaSample: { sequence.next() },
            lmStudioSample: {
                LocalModelSourceSample.idle(
                    backend: .lmStudio,
                    sampledAt: Date(timeIntervalSince1970: 100)
                )
            }
        )

        _ = await sampler.sample(
            now: Date(timeIntervalSince1970: 100),
            forceLocalModels: true
        )
        let sample = await sampler.sample(
            now: Date(timeIntervalSince1970: 128),
            forceLocalModels: true
        )

        let state = try XCTUnwrap(sample.backendStates.first { $0.backend == .ollama })
        XCTAssertEqual(state.status, .disconnected)
        XCTAssertNil(state.model)
        XCTAssertFalse(state.isStale)
    }

    func testStaleBackendEvidenceIsRetainedAtExactTwoMinuteBoundary() async throws {
        let sequence = LockedSampleSequence([
            LocalModelSourceSample(
                activities: [],
                availability: .available,
                backendState: LocalBackendState(
                    backend: .ollama,
                    status: .loaded,
                    model: "qwen",
                    provenance: .backendReported,
                    sampledAt: Date(timeIntervalSince1970: 100),
                    isStale: false,
                    failureMessage: nil
                )
            ),
            LocalModelSourceSample.failed(
                backend: .ollama,
                message: "Local endpoint could not be reached.",
                sampledAt: Date(timeIntervalSince1970: 220)
            )
        ])
        let sampler = WorkloadSourceSampler(
            browser: BrowserActivityScanner(commandRunner: { _ in "[]" }),
            ollamaSample: { sequence.next() },
            lmStudioSample: {
                LocalModelSourceSample.idle(
                    backend: .lmStudio,
                    sampledAt: Date(timeIntervalSince1970: 100)
                )
            }
        )

        _ = await sampler.sample(
            now: Date(timeIntervalSince1970: 100),
            forceLocalModels: true
        )
        let sample = await sampler.sample(
            now: Date(timeIntervalSince1970: 400),
            forceLocalModels: true
        )

        let state = try XCTUnwrap(sample.backendStates.first { $0.backend == .ollama })
        XCTAssertEqual(state.status, .loaded)
        XCTAssertEqual(state.model, "qwen")
        XCTAssertTrue(state.isStale)
    }
}

private final class LockedSampleSequence: @unchecked Sendable {
    private let lock = NSLock()
    private var samples: [LocalModelSourceSample]

    init(_ samples: [LocalModelSourceSample]) {
        self.samples = samples
    }

    func next() -> LocalModelSourceSample {
        lock.lock()
        defer { lock.unlock() }
        precondition(!samples.isEmpty, "LockedSampleSequence exhausted")
        return samples.removeFirst()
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
