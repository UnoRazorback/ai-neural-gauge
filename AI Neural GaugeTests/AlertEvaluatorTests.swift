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

        XCTAssertEqual(alert?.severity, .warning)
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
        XCTAssertTrue(alert?.correlationNote?.contains("correlated") == true)
    }
}

private extension DashboardSnapshot {
    static func alertFixture(
        aiCPUPercent: Double = 0,
        aiMemoryBytes: Int64 = 0,
        leadingAIApplicationName: String? = nil,
        memoryPressure: MemoryPressureLevel = .normal,
        thermalState: ThermalState = .nominal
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
            hasActiveLocalModel: false
        )
    }
}
