import XCTest
@testable import AI_Neural_Gauge

final class BackendConnectionControllerTests: XCTestCase {
    func testConcurrentTestsForSameBackendShareOneRequest() async {
        let probe = BlockingBackendProbe(result: .activeFixture(backend: .ollama))
        let joinGate = BackendCleanupGate()
        let controller = BackendConnectionController(
            ollamaProbe: probe.call,
            lmStudioProbe: probe.call,
            joinObserver: { backend in await joinGate.didJoin(backend) }
        )

        let first = Task { await controller.test(.ollama) }
        await probe.waitForCallCount(1)
        let second = Task { await controller.test(.ollama) }
        await joinGate.waitForJoin()
        await probe.release()
        let results = await (first.value, second.value)

        XCTAssertEqual(results.0, results.1)
        let callCount = await probe.currentCallCount()
        XCTAssertEqual(callCount, 1)
    }

    func testCoalescedWaiterReturningAllowsImmediateThirdTestToStartNewProbe() async {
        let probe = BlockingBackendProbe(result: .activeFixture(backend: .ollama))
        let cleanupGate = BackendCleanupGate()
        let controller = BackendConnectionController(
            ollamaProbe: probe.call,
            lmStudioProbe: probe.call,
            joinObserver: { backend in await cleanupGate.didJoin(backend) },
            postAwaitObserver: { backend, isCreator in
                await cleanupGate.didAwaitResult(backend, isCreator: isCreator)
            }
        )

        let creator = Task { await controller.test(.ollama) }
        await probe.waitForCallCount(1)
        let waiter = Task { await controller.test(.ollama) }
        await cleanupGate.waitForJoin()

        await probe.release()
        await cleanupGate.waitForFirstCreatorToBlockAfterAwait()
        _ = await waiter.value

        let third = Task { await controller.test(.ollama) }
        let thirdStartedNewProbe = await waitForProbeCallCount(2, probe: probe)

        await cleanupGate.releaseFirstCreator()
        _ = await creator.value
        _ = await third.value

        XCTAssertTrue(thirdStartedNewProbe)
        let callCount = await probe.currentCallCount()
        XCTAssertEqual(callCount, 2)
    }

    func testDifferentBackendsCanProbeIndependently() async {
        let probe = BlockingBackendProbe(result: .activeFixture(backend: .ollama))
        let controller = BackendConnectionController(
            ollamaProbe: { await probe.call(for: .ollama) },
            lmStudioProbe: { await probe.call(for: .lmStudio) }
        )

        let ollama = Task { await controller.test(.ollama) }
        let lmStudio = Task { await controller.test(.lmStudio) }
        await probe.waitForCallCount(2)

        let startedBackendNames = await probe.startedBackendNames()
        XCTAssertEqual(startedBackendNames, ["LM Studio", "Ollama"])

        await probe.release()
        let results = await (ollama.value, lmStudio.value)
        XCTAssertEqual(results.0.backend, .ollama)
        XCTAssertEqual(results.1.backend, .lmStudio)
    }

    func testCompletedTestDoesNotCreateRepeatingProbe() async throws {
        let probe = BlockingBackendProbe(result: .idle(backend: .ollama, sampledAt: .now))
        await probe.release()
        let controller = BackendConnectionController(
            ollamaProbe: probe.call,
            lmStudioProbe: probe.call
        )

        _ = await controller.test(.ollama)
        try await Task.sleep(for: .milliseconds(50))

        let callCount = await probe.currentCallCount()
        XCTAssertEqual(callCount, 1)
    }

    func testProbeResultUsesTheRequestedBackendIdentity() async {
        let controller = BackendConnectionController(
            ollamaProbe: { .idle(backend: .ollama, sampledAt: .now) },
            lmStudioProbe: { .idle(backend: .lmStudio, sampledAt: .now) }
        )

        let ollama = await controller.test(.ollama)
        let lmStudio = await controller.test(.lmStudio)

        XCTAssertEqual(ollama.backend, .ollama)
        XCTAssertEqual(lmStudio.backend, .lmStudio)
    }
}

private func waitForProbeCallCount(
    _ expected: Int,
    probe: BlockingBackendProbe
) async -> Bool {
    for _ in 0 ..< 100 {
        if await probe.currentCallCount() >= expected { return true }
        try? await Task.sleep(for: .milliseconds(1))
    }
    return await probe.currentCallCount() >= expected
}

private actor BackendCleanupGate {
    private var didJoinRequest = false
    private var joinWaiters: [CheckedContinuation<Void, Never>] = []
    private var didBlockFirstCreator = false
    private var creatorBlockedWaiters: [CheckedContinuation<Void, Never>] = []
    private var creatorReleaseWaiter: CheckedContinuation<Void, Never>?
    private var isFirstCreatorReleased = false

    func didJoin(_ backend: LocalBackendKind) {
        didJoinRequest = true
        let waiters = joinWaiters
        joinWaiters.removeAll()
        waiters.forEach { $0.resume() }
    }

    func waitForJoin() async {
        guard !didJoinRequest else { return }
        await withCheckedContinuation { joinWaiters.append($0) }
    }

    func didAwaitResult(_ backend: LocalBackendKind, isCreator: Bool) async {
        guard isCreator, !didBlockFirstCreator else { return }
        didBlockFirstCreator = true
        let waiters = creatorBlockedWaiters
        creatorBlockedWaiters.removeAll()
        waiters.forEach { $0.resume() }
        guard !isFirstCreatorReleased else { return }
        await withCheckedContinuation { creatorReleaseWaiter = $0 }
    }

    func waitForFirstCreatorToBlockAfterAwait() async {
        guard !didBlockFirstCreator else { return }
        await withCheckedContinuation { creatorBlockedWaiters.append($0) }
    }

    func releaseFirstCreator() {
        isFirstCreatorReleased = true
        creatorReleaseWaiter?.resume()
        creatorReleaseWaiter = nil
    }
}

private actor BlockingBackendProbe {
    private let result: LocalModelSourceSample
    private var callCount = 0
    private var backends: [LocalBackendKind] = []
    private var isReleased = false
    private var releaseWaiters: [CheckedContinuation<Void, Never>] = []
    private var countWaiters: [(Int, CheckedContinuation<Void, Never>)] = []

    init(result: LocalModelSourceSample) {
        self.result = result
    }

    func call() async -> LocalModelSourceSample {
        await call(for: result.backendState.backend)
    }

    func call(for backend: LocalBackendKind) async -> LocalModelSourceSample {
        callCount += 1
        backends.append(backend)
        let ready = countWaiters.filter { $0.0 <= callCount }
        countWaiters.removeAll { $0.0 <= callCount }
        ready.forEach { $0.1.resume() }
        if !isReleased {
            await withCheckedContinuation { releaseWaiters.append($0) }
        }
        return LocalModelSourceSample(
            activities: result.activities,
            availability: result.availability,
            backendState: LocalBackendState(
                backend: backend,
                status: result.backendState.status,
                model: result.backendState.model,
                provenance: result.backendState.provenance,
                sampledAt: result.backendState.sampledAt,
                isStale: result.backendState.isStale,
                failureMessage: result.backendState.failureMessage
            )
        )
    }

    func waitForCallCount(_ expected: Int) async {
        guard callCount < expected else { return }
        await withCheckedContinuation { countWaiters.append((expected, $0)) }
    }

    func release() {
        isReleased = true
        let waiters = releaseWaiters
        releaseWaiters.removeAll()
        waiters.forEach { $0.resume() }
    }

    func currentCallCount() -> Int { callCount }
    func startedBackendNames() -> [String] { backends.map(\.rawValue).sorted() }
}

private extension LocalModelSourceSample {
    static func activeFixture(backend: LocalBackendKind) -> Self {
        LocalModelSourceSample(
            activities: [],
            availability: .available,
            backendState: LocalBackendState(
                backend: backend,
                status: .active,
                model: "private-model-name",
                provenance: .backendReported,
                sampledAt: Date(timeIntervalSince1970: 1_000),
                isStale: false,
                failureMessage: nil
            )
        )
    }
}
