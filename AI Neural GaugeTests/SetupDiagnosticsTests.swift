import UserNotifications
import XCTest
@testable import AI_Neural_Gauge

@MainActor
final class SetupDiagnosticsTests: XCTestCase {
    private let fixtureDate = Date(timeIntervalSince1970: 1_000)

    func testLoadedNeverClaimsActiveInference() {
        let diagnostic = BackendDiagnostic(
            backend: .ollama,
            state: .loaded,
            sampledAt: fixtureDate,
            failure: nil
        )

        XCTAssertEqual(diagnostic.title, "Loaded")
        XCTAssertEqual(diagnostic.detail, "A model is resident; active inference is not proven.")
        XCTAssertFalse(diagnostic.detail.localizedCaseInsensitiveContains("active inference is running"))
    }

    func testFailureMessageIsReducedToSafeCategory() {
        let state = LocalBackendState(
            backend: .ollama,
            status: .disconnected,
            model: nil,
            provenance: .backendReported,
            sampledAt: fixtureDate,
            isStale: false,
            failureMessage: "GET http://127.0.0.1:11434/private/path failed"
        )

        let diagnostic = BackendDiagnostic(state: state)

        XCTAssertEqual(diagnostic.failure, .connectionFailed)
        XCTAssertFalse(diagnostic.detail.contains("http"))
        XCTAssertFalse(diagnostic.detail.contains("private"))
    }

    func testKnownBackendFailuresMapOnlyToApprovedSafeCategories() {
        let cases: [(String, BackendFailureCategory)] = [
            ("Local endpoint did not provide a response.", .notRunning),
            ("Local endpoint could not be reached.", .connectionFailed),
            ("Local endpoint returned an unsuccessful response.", .responseInvalid),
            ("Local endpoint returned malformed data.", .responseInvalid),
            ("Local endpoint response exceeded the safety limit.", .responseInvalid),
            ("Local endpoint timed out.", .timedOut)
        ]

        for (message, expected) in cases {
            let state = LocalBackendState(
                backend: .lmStudio,
                status: .disconnected,
                model: "private-model-name",
                provenance: .backendReported,
                sampledAt: fixtureDate,
                isStale: false,
                failureMessage: message
            )
            let diagnostic = BackendDiagnostic(state: state)

            XCTAssertEqual(diagnostic.failure, expected, "Unexpected category for \(message)")
            XCTAssertFalse(diagnostic.detail.contains(message))
            XCTAssertFalse(diagnostic.detail.contains("private-model-name"))
        }
    }

    func testReachableBackendWithoutActivityCapabilityUsesSafeUnavailableState() {
        let sample = LocalModelSourceSample(
            activities: [],
            availability: .available,
            backendState: LocalBackendState(
                backend: .lmStudio,
                status: .activityUnavailable,
                model: nil,
                provenance: .backendReported,
                sampledAt: fixtureDate,
                isStale: false,
                failureMessage: nil
            )
        )

        let diagnostic = BackendDiagnostic(sample: sample)

        XCTAssertEqual(diagnostic.title, "Activity unavailable")
        XCTAssertEqual(diagnostic.failure, .activityUnavailable)
        XCTAssertEqual(diagnostic.detail, "The backend is reachable; activity cannot be confirmed.")
    }

    func testSetupDerivesFiveIndependentStatesAndKeepsOptionalAbsenceNeutral() {
        let snapshot = DashboardSnapshot.setupFixture(
            backendStates: [
                LocalBackendState(
                    backend: .ollama,
                    status: .loaded,
                    model: "private-model-name",
                    provenance: .backendReported,
                    sampledAt: fixtureDate,
                    isStale: false,
                    failureMessage: nil
                )
            ]
        )

        let state = SetupDiagnosticState(
            snapshot: snapshot,
            isPaused: false,
            notificationPresentation: .authorized,
            notificationsEnabled: false,
            launchAtLoginStatus: .disabled
        )

        XCTAssertEqual(state.core, .available)
        XCTAssertEqual(state.ollama.state, .loaded)
        XCTAssertEqual(state.ollama.sampledAt, fixtureDate)
        XCTAssertEqual(state.lmStudio.title, "Not detected")
        XCTAssertNil(state.lmStudio.failure)
        XCTAssertEqual(state.notifications, .availableDisabled)
        XCTAssertEqual(state.launchAtLogin, .disabled)
    }

    func testCoreStateDistinguishesPausedStaleAndUnavailable() {
        XCTAssertEqual(
            CoreMonitoringDiagnostic(snapshot: .setupFixture(), isPaused: true),
            .paused
        )
        XCTAssertEqual(
            CoreMonitoringDiagnostic(
                snapshot: .setupFixture(
                    processMetricAvailability: .stale(message: "/private/path should not escape")
                ),
                isPaused: false
            ),
            .stale
        )
        XCTAssertEqual(
            CoreMonitoringDiagnostic(snapshot: .unavailable, isPaused: false),
            .unavailable
        )
    }

    func testNotificationAndLaunchFailuresAreClosedSafeStates() {
        let state = SetupDiagnosticState(
            snapshot: .setupFixture(),
            isPaused: false,
            notificationPresentation: .unavailable,
            notificationsEnabled: true,
            launchAtLoginStatus: .failed("/private/path service failure")
        )

        XCTAssertEqual(state.notifications, .unavailable)
        XCTAssertEqual(state.launchAtLogin, .unavailable)
    }

    func testRefreshAllForcesMonitoringAndRefreshesNotificationAuthorization() async {
        let collector = SetupFixtureCollector(snapshot: .setupFixture())
        let notificationService = SetupNotificationService(status: .authorized)
        let model = AppModel(
            monitoringService: MonitoringService(
                collector: collector,
                automaticallyStarts: false
            ),
            notificationController: NotificationController(service: notificationService),
            backendConnectionController: BackendConnectionController(
                ollamaProbe: { .idle(backend: .ollama, sampledAt: .now) },
                lmStudioProbe: { .idle(backend: .lmStudio, sampledAt: .now) }
            )
        )
        await Task.yield()
        let authorizationChecksBeforeRefresh = notificationService.authorizationCheckCount

        await model.refreshSetupDiagnostics()

        let forceWorkloadArguments = await collector.forceWorkloadArguments()
        XCTAssertEqual(forceWorkloadArguments, [true])
        XCTAssertGreaterThan(
            notificationService.authorizationCheckCount,
            authorizationChecksBeforeRefresh
        )
    }

    func testExplicitBackendResultUpdatesOnlyThatBackendAndRemainsVisibleWhileRetesting() async {
        let probe = SequencedSetupBackendProbe(
            first: .loaded(backend: .ollama, sampledAt: fixtureDate),
            second: .idle(backend: .ollama, sampledAt: fixtureDate.addingTimeInterval(1))
        )
        let model = AppModel(
            monitoringService: MonitoringService(automaticallyStarts: false),
            backendConnectionController: BackendConnectionController(
                ollamaProbe: probe.call,
                lmStudioProbe: {
                    .idle(backend: .lmStudio, sampledAt: Date(timeIntervalSince1970: 2_000))
                }
            )
        )

        await model.testBackend(.ollama)
        let priorOllama = model.setupDiagnostics.ollama
        let priorLMStudio = model.setupDiagnostics.lmStudio
        let pending = Task { @MainActor in await model.testBackend(.ollama) }
        await probe.waitForCallCount(2)

        XCTAssertTrue(model.isTestingBackend(.ollama))
        XCTAssertEqual(model.setupDiagnostics.ollama, priorOllama)
        XCTAssertEqual(model.setupDiagnostics.lmStudio, priorLMStudio)

        await probe.releaseSecond()
        await pending.value

        XCTAssertFalse(model.isTestingBackend(.ollama))
        XCTAssertEqual(model.setupDiagnostics.ollama.state, .idle)
        XCTAssertEqual(model.setupDiagnostics.lmStudio, priorLMStudio)
    }
}

private actor SetupFixtureCollector: SnapshotCollecting {
    private let snapshot: DashboardSnapshot
    private var arguments: [Bool] = []

    init(snapshot: DashboardSnapshot) {
        self.snapshot = snapshot
    }

    func collect(forceWorkloads: Bool) -> DashboardSnapshot {
        arguments.append(forceWorkloads)
        return snapshot
    }

    func forceWorkloadArguments() -> [Bool] { arguments }
}

@MainActor
private final class SetupNotificationService: NotificationServicing {
    private let status: UNAuthorizationStatus
    private(set) var authorizationCheckCount = 0

    init(status: UNAuthorizationStatus) {
        self.status = status
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        authorizationCheckCount += 1
        return status
    }

    func requestAuthorization() async throws -> Bool { status == .authorized }
    func send(_ alert: GaugeAlert) async throws {}
    func sendTestNotification() async throws {}
}

private actor SequencedSetupBackendProbe {
    private let first: LocalModelSourceSample
    private let second: LocalModelSourceSample
    private var callCount = 0
    private var callCountWaiters: [CheckedContinuation<Void, Never>] = []
    private var releaseWaiter: CheckedContinuation<Void, Never>?

    init(first: LocalModelSourceSample, second: LocalModelSourceSample) {
        self.first = first
        self.second = second
    }

    func call() async -> LocalModelSourceSample {
        callCount += 1
        if callCount >= 2 {
            let waiters = callCountWaiters
            callCountWaiters.removeAll()
            waiters.forEach { $0.resume() }
            await withCheckedContinuation { releaseWaiter = $0 }
            return second
        }
        return first
    }

    func waitForCallCount(_ expected: Int) async {
        guard callCount < expected else { return }
        await withCheckedContinuation { callCountWaiters.append($0) }
    }

    func releaseSecond() {
        releaseWaiter?.resume()
        releaseWaiter = nil
    }
}

private extension LocalModelSourceSample {
    static func loaded(backend: LocalBackendKind, sampledAt: Date) -> Self {
        LocalModelSourceSample(
            activities: [],
            availability: .available,
            backendState: LocalBackendState(
                backend: backend,
                status: .loaded,
                model: "private-model-name",
                provenance: .backendReported,
                sampledAt: sampledAt,
                isStale: false,
                failureMessage: nil
            )
        )
    }
}

private extension DashboardSnapshot {
    static func setupFixture(
        backendStates: [LocalBackendState] = [],
        processMetricAvailability: ProcessMetricAvailability = .available
    ) -> DashboardSnapshot {
        DashboardSnapshot(
            timestamp: Date(timeIntervalSince1970: 1_000),
            isAvailable: true,
            health: DashboardSnapshot.unavailable.health,
            aiCPUPercent: 0,
            aiMemoryBytes: 0,
            leadingAIApplicationName: nil,
            hasActiveLocalModel: false,
            localBackendStates: backendStates,
            processMetricAvailability: processMetricAvailability,
            processMetricsSampledAt: Date(timeIntervalSince1970: 1_000)
        )
    }
}
