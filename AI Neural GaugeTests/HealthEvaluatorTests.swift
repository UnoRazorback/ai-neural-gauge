import XCTest
@testable import AI_Neural_Gauge

final class HealthEvaluatorTests: XCTestCase {
    func testUnavailableSnapshotIsUnavailable() {
        let assessment = HealthEvaluator.evaluate(
            snapshot: .unavailable,
            thresholds: .defaults
        )

        XCTAssertEqual(assessment.severity, .unavailable)
        XCTAssertEqual(assessment.primaryExplanationCategory, .unavailableSnapshot)
    }

    func testHealthySnapshotIsNormal() {
        let assessment = HealthEvaluator.evaluate(
            snapshot: .fixture(),
            thresholds: .defaults
        )

        XCTAssertEqual(assessment.severity, .normal)
        XCTAssertEqual(assessment.primaryExplanationCategory, .normal)
    }

    func testUnavailableProcessMetricsCannotReportNormalHealth() {
        let assessment = HealthEvaluator.evaluate(
            snapshot: .fixture(
                processMetricAvailability: .unavailable(message: "ps exited 1")
            ),
            thresholds: .defaults
        )

        XCTAssertEqual(assessment.severity, .unavailable)
        XCTAssertEqual(assessment.primaryExplanationCategory, .processMetricsUnavailable)
        XCTAssertTrue(assessment.primaryExplanation.contains("ps exited 1"))
    }

    func testStaleProcessMetricsCannotReportNormalHealth() {
        let assessment = HealthEvaluator.evaluate(
            snapshot: .fixture(
                processMetricAvailability: .stale(message: "ps timed out")
            ),
            thresholds: .defaults
        )

        XCTAssertEqual(assessment.severity, .unavailable)
        XCTAssertEqual(assessment.primaryExplanationCategory, .processMetricsStale)
        XCTAssertTrue(assessment.primaryExplanation.contains("stale"))
    }

    func testLocalModelOnBatteryIsElevated() {
        let assessment = HealthEvaluator.evaluate(
            snapshot: .fixture(
                health: .fixture(powerSource: .battery),
                leadingAIApplicationName: "Ollama",
                hasActiveLocalModel: true
            ),
            thresholds: .defaults
        )

        XCTAssertEqual(assessment.severity, .elevated)
        XCTAssertEqual(assessment.primaryExplanationCategory, .localModelOnBattery)
    }

    func testWarningMemoryPressureIsElevated() {
        let assessment = HealthEvaluator.evaluate(
            snapshot: .fixture(health: .fixture(memoryPressure: .warning)),
            thresholds: .defaults
        )

        XCTAssertEqual(assessment.severity, .elevated)
        XCTAssertEqual(assessment.primaryExplanationCategory, .memoryPressureWarning)
    }

    func testCriticalMemoryPressureTakesPriorityOverAIThreshold() {
        let assessment = HealthEvaluator.evaluate(
            snapshot: .fixture(
                health: .fixture(memoryPressure: .critical),
                aiCPUPercent: 100
            ),
            thresholds: AlertThresholds(aiCPUPercent: 80, aiMemoryBytes: 4_000_000_000)
        )

        XCTAssertEqual(assessment.severity, .heavy)
        XCTAssertEqual(assessment.primaryExplanationCategory, .memoryPressureCritical)
        XCTAssertTrue(assessment.primaryExplanation.contains("does not establish which task caused it"))
    }

    func testSeriousThermalStateIsHeavy() {
        let assessment = HealthEvaluator.evaluate(
            snapshot: .fixture(health: .fixture(thermalState: .serious)),
            thresholds: .defaults
        )

        XCTAssertEqual(assessment.severity, .heavy)
        XCTAssertEqual(assessment.primaryExplanationCategory, .thermalSeriousOrCritical)
    }

    func testFairThermalStateExplainsElevatedThermalPressure() {
        let assessment = HealthEvaluator.evaluate(
            snapshot: .fixture(health: .fixture(thermalState: .fair)),
            thresholds: .defaults
        )

        XCTAssertEqual(assessment.severity, .elevated)
        XCTAssertEqual(assessment.primaryExplanationCategory, .thermalFair)
        XCTAssertEqual(
            assessment.primaryExplanation,
            "macOS reports slightly elevated thermal pressure."
        )
    }
}

private extension DashboardSnapshot {
    static func fixture(
        health: SystemHealthSnapshot = .fixture(),
        aiCPUPercent: Double = 0,
        aiMemoryBytes: Int64 = 0,
        leadingAIApplicationName: String? = nil,
        hasActiveLocalModel: Bool = false,
        processMetricAvailability: ProcessMetricAvailability = .available
    ) -> DashboardSnapshot {
        DashboardSnapshot(
            isAvailable: true,
            health: health,
            aiCPUPercent: aiCPUPercent,
            aiMemoryBytes: aiMemoryBytes,
            leadingAIApplicationName: leadingAIApplicationName,
            hasActiveLocalModel: hasActiveLocalModel,
            processMetricAvailability: processMetricAvailability
        )
    }
}

private extension SystemHealthSnapshot {
    static func fixture(
        powerSource: PowerSource = .ac,
        memoryPressure: MemoryPressureLevel = .normal,
        thermalState: ThermalState = .nominal
    ) -> SystemHealthSnapshot {
        SystemHealthSnapshot(
            timestamp: .now,
            systemCPUPercent: nil,
            perCoreCPUPercent: [],
            availableMemoryBytes: nil,
            memoryPressure: memoryPressure,
            swapUsedBytes: nil,
            thermalState: thermalState,
            powerSource: powerSource,
            isLowPowerModeEnabled: false,
            batteryChargePercent: nil
        )
    }
}
