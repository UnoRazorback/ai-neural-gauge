import XCTest
@testable import AI_Neural_Gauge

final class AlertEvaluatorTests: XCTestCase {
    func testSustainedMemoryAlertExplainsConditionAndAction() {
        var state = AlertState()
        let thresholds = AlertThresholds(
            aiMemoryBytes: 4_000_000_000,
            aiMemorySustainedSeconds: 60
        )
        let start = Date(timeIntervalSince1970: 100)

        _ = AlertEvaluator.evaluate(
            snapshot: .alertFixture(aiMemoryBytes: 5_000_000_000),
            now: start,
            thresholds: thresholds,
            state: &state
        )
        let alert = AlertEvaluator.evaluate(
            snapshot: .alertFixture(aiMemoryBytes: 5_000_000_000),
            now: start.addingTimeInterval(60),
            thresholds: thresholds,
            state: &state
        )

        XCTAssertEqual(alert?.kind, .aiMemory)
        XCTAssertEqual(alert?.severity, .warning)
        XCTAssertEqual(alert?.title, "Sustained AI memory use")
        XCTAssertEqual(alert?.condition, "AI memory remained above 4.0 GB for 1 minute.")
        XCTAssertEqual(
            alert?.suggestedAction,
            "Close an unused model or reduce workload size if memory pressure or swap is rising."
        )
        XCTAssertNotNil(alert?.correlationNote)
    }

    func testCPUThresholdSustainsThenRespectsCooldownAndCanAlertAfterRecurrence() {
        let start = Date(timeIntervalSinceReferenceDate: 1_000)
        let thresholds = AlertThresholds(
            aiCPUPercent: 80,
            aiMemoryBytes: 4_000_000_000,
            aiCPUSustainedSeconds: 60,
            aiMemorySustainedSeconds: 60,
            notifySeriousThermal: false,
            notifyCriticalMemoryPressure: false,
            cooldownSeconds: 15 * 60
        )
        var state = AlertState()
        let highCPU = DashboardSnapshot.alertFixture(aiCPUPercent: 90, leadingAIApplicationName: "Ollama")
        let clear = DashboardSnapshot.alertFixture(aiCPUPercent: 10)

        XCTAssertNil(AlertEvaluator.evaluate(snapshot: highCPU, now: start, thresholds: thresholds, state: &state))
        XCTAssertNil(AlertEvaluator.evaluate(snapshot: highCPU, now: start.addingTimeInterval(59), thresholds: thresholds, state: &state))

        let alert = AlertEvaluator.evaluate(snapshot: highCPU, now: start.addingTimeInterval(60), thresholds: thresholds, state: &state)
        XCTAssertEqual(alert?.kind, .aiCPU)
        XCTAssertEqual(alert?.severity, .warning)
        XCTAssertEqual(alert?.title, "Sustained AI CPU use")
        XCTAssertEqual(alert?.condition, "AI CPU remained above 80% for 1 minute.")
        XCTAssertEqual(
            alert?.suggestedAction,
            "Pause or reduce an AI workload if the Mac feels less responsive or battery drain is unexpected."
        )
        XCTAssertTrue(alert?.correlationNote?.contains("Ollama") == true)

        XCTAssertNil(AlertEvaluator.evaluate(snapshot: highCPU, now: start.addingTimeInterval(61), thresholds: thresholds, state: &state))
        XCTAssertNil(AlertEvaluator.evaluate(snapshot: clear, now: start.addingTimeInterval(62), thresholds: thresholds, state: &state))
        XCTAssertNil(AlertEvaluator.evaluate(snapshot: highCPU, now: start.addingTimeInterval(63), thresholds: thresholds, state: &state))

        XCTAssertEqual(
            AlertEvaluator.evaluate(snapshot: highCPU, now: start.addingTimeInterval(123), thresholds: thresholds, state: &state)?.kind,
            .aiCPU
        )
    }

    func testCriticalMemoryPressureAlertsImmediatelyWithoutClaimingAIActivityCausedIt() {
        let thresholds = AlertThresholds(
            aiCPUPercent: 80,
            aiMemoryBytes: 4_000_000_000,
            aiCPUSustainedSeconds: 60,
            aiMemorySustainedSeconds: 60,
            notifySeriousThermal: false,
            notifyCriticalMemoryPressure: true,
            cooldownSeconds: 15 * 60
        )
        var state = AlertState()

        let alert = AlertEvaluator.evaluate(
            snapshot: .alertFixture(memoryPressure: .critical),
            now: Date(timeIntervalSinceReferenceDate: 1_000),
            thresholds: thresholds,
            state: &state
        )

        XCTAssertEqual(alert?.kind, .criticalMemoryPressure)
        XCTAssertEqual(alert?.severity, .critical)
        XCTAssertEqual(alert?.title, "Critical memory pressure")
        XCTAssertEqual(alert?.condition, "Estimated memory pressure is critical (less than 5% RAM available).")
        XCTAssertEqual(
            alert?.suggestedAction,
            "Close an unused model or memory-heavy app to reduce pressure and avoid further slowdown."
        )
        XCTAssertNil(alert?.correlationNote)
        XCTAssertFalse(alert?.notificationBody.contains("correlation") == true)
    }

    func testSystemAlertKeepsNonCausalCorrelationWhenFreshAIEvidenceExists() {
        var state = AlertState()
        let alert = AlertEvaluator.evaluate(
            snapshot: .alertFixture(
                aiCPUPercent: 12,
                leadingAIApplicationName: "Ollama",
                thermalState: .serious
            ),
            now: Date(timeIntervalSinceReferenceDate: 1_000),
            thresholds: AlertThresholds(notifyCriticalMemoryPressure: false),
            state: &state
        )

        XCTAssertEqual(alert?.kind, .seriousThermal)
        XCTAssertEqual(alert?.severity, .warning)
        XCTAssertEqual(alert?.title, "Serious thermal condition")
        XCTAssertEqual(alert?.condition, "macOS reported a serious thermal state.")
        XCTAssertEqual(
            alert?.correlationNote,
            "Ollama was the leading detected AI application during this condition. This correlation does not establish cause."
        )
        XCTAssertEqual(
            alert?.suggestedAction,
            "Pause sustained workloads and let the Mac cool on a well-ventilated surface."
        )
    }

    func testStaleBackendEvidenceDoesNotCreateCurrentCorrelation() {
        var state = AlertState()
        let sampledAt = Date(timeIntervalSinceReferenceDate: 900)
        let alert = AlertEvaluator.evaluate(
            snapshot: .alertFixture(
                memoryPressure: .critical,
                processMetricAvailability: .unavailable(message: "ps exited 1"),
                hasActiveLocalModel: true,
                localBackendStates: [
                    LocalBackendState(
                        backend: .ollama,
                        status: .active,
                        model: "qwen",
                        provenance: .backendReported,
                        sampledAt: sampledAt,
                        isStale: true,
                        failureMessage: "backend disconnected"
                    )
                ]
            ),
            now: Date(timeIntervalSinceReferenceDate: 1_000),
            thresholds: .defaults,
            state: &state
        )

        XCTAssertNil(alert?.correlationNote)
    }

    func testCriticalSystemConditionsRemainEligibleWhenProcessMetricsAreUnavailable() {
        var state = AlertState()
        let result = AlertEvaluator.evaluateSnapshot(
            snapshot: .alertFixture(
                memoryPressure: .critical,
                processMetricAvailability: .unavailable(message: "ps exited 1")
            ),
            now: Date(timeIntervalSinceReferenceDate: 1_000),
            thresholds: .defaults,
            notificationsEnabled: true,
            state: &state
        )

        XCTAssertEqual(result.inlineAlert?.kind, .criticalMemoryPressure)
        XCTAssertEqual(result.notificationAlert?.kind, .criticalMemoryPressure)
    }

    func testStaleProcessMetricsResetOnlyAISustainedRules() {
        let thresholds = AlertThresholds(
            aiCPUPercent: 80,
            aiCPUSustainedSeconds: 60,
            notifySeriousThermal: true,
            notifyCriticalMemoryPressure: false
        )
        let start = Date(timeIntervalSinceReferenceDate: 1_000)
        var state = AlertState()

        _ = AlertEvaluator.evaluateSnapshot(
            snapshot: .alertFixture(aiCPUPercent: 90),
            now: start,
            thresholds: thresholds,
            notificationsEnabled: false,
            state: &state
        )
        let stale = AlertEvaluator.evaluateSnapshot(
            snapshot: .alertFixture(
                aiCPUPercent: 90,
                thermalState: .serious,
                processMetricAvailability: .stale(message: "ps timed out")
            ),
            now: start.addingTimeInterval(60),
            thresholds: thresholds,
            notificationsEnabled: false,
            state: &state
        )
        let freshAgain = AlertEvaluator.evaluateSnapshot(
            snapshot: .alertFixture(aiCPUPercent: 90),
            now: start.addingTimeInterval(61),
            thresholds: thresholds,
            notificationsEnabled: false,
            state: &state
        )

        XCTAssertEqual(stale.inlineAlert?.kind, .seriousThermal)
        XCTAssertNil(freshAgain.inlineAlert, "Stale process data must restart only the AI sustained timer.")
    }

    func testInlineAlertRemainsCurrentWhileNotificationIsOnCooldown() {
        let thresholds = AlertThresholds(
            aiCPUPercent: 80,
            aiCPUSustainedSeconds: 1,
            notifySeriousThermal: false,
            notifyCriticalMemoryPressure: false,
            cooldownSeconds: 900
        )
        let start = Date(timeIntervalSinceReferenceDate: 1_000)
        var state = AlertState()
        _ = AlertEvaluator.evaluateSnapshot(
            snapshot: .alertFixture(aiCPUPercent: 90),
            now: start,
            thresholds: thresholds,
            notificationsEnabled: true,
            state: &state
        )
        let first = AlertEvaluator.evaluateSnapshot(
            snapshot: .alertFixture(aiCPUPercent: 90),
            now: start.addingTimeInterval(1),
            thresholds: thresholds,
            notificationsEnabled: true,
            state: &state
        )
        let cooldown = AlertEvaluator.evaluateSnapshot(
            snapshot: .alertFixture(aiCPUPercent: 90),
            now: start.addingTimeInterval(2),
            thresholds: thresholds,
            notificationsEnabled: true,
            state: &state
        )

        XCTAssertEqual(first.inlineAlert?.kind, .aiCPU)
        XCTAssertEqual(first.notificationAlert?.kind, .aiCPU)
        XCTAssertEqual(cooldown.inlineAlert?.kind, .aiCPU)
        XCTAssertNil(cooldown.notificationAlert)
    }
}

private extension DashboardSnapshot {
    static func alertFixture(
        aiCPUPercent: Double = 0,
        aiMemoryBytes: Int64 = 0,
        leadingAIApplicationName: String? = nil,
        memoryPressure: MemoryPressureLevel = .normal,
        thermalState: ThermalState = .nominal,
        processMetricAvailability: ProcessMetricAvailability = .available,
        hasActiveLocalModel: Bool = false,
        localBackendStates: [LocalBackendState] = []
    ) -> DashboardSnapshot {
        DashboardSnapshot(
            isAvailable: true,
            health: SystemHealthSnapshot(
                timestamp: .now,
                systemCPUPercent: nil,
                perCoreCPUPercent: [],
                availableMemoryBytes: nil,
                memoryPressure: memoryPressure,
                swapUsedBytes: nil,
                thermalState: thermalState,
                powerSource: .ac,
                isLowPowerModeEnabled: false,
                batteryChargePercent: nil
            ),
            aiCPUPercent: aiCPUPercent,
            aiMemoryBytes: aiMemoryBytes,
            leadingAIApplicationName: leadingAIApplicationName,
            hasActiveLocalModel: hasActiveLocalModel,
            localBackendStates: localBackendStates,
            processMetricAvailability: processMetricAvailability
        )
    }
}
