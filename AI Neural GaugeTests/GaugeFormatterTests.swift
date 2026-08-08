import XCTest
@testable import AI_Neural_Gauge

final class GaugeFormatterTests: XCTestCase {
    func testDiagnosticMetricsExposeTruthfulProvenance() {
        XCTAssertEqual(DiagnosticMetric.aiCPU.provenance, .macOSSampled)
        XCTAssertEqual(DiagnosticMetric.memoryPressure.provenance, .macOSSampled)
        XCTAssertEqual(DiagnosticMetric.ollamaModel.provenance, .backendReported)
        XCTAssertEqual(DiagnosticMetric.processClassification.provenance, .estimated)
    }

    func testProvenanceHasConciseAndAccessibleDescriptions() {
        XCTAssertEqual(MetricProvenance.backendReported.title, "Backend reported")
        XCTAssertEqual(
            MetricProvenance.macOSSampled.helpText,
            "Sampled locally from macOS APIs or system tools."
        )
        XCTAssertEqual(
            MetricProvenance.estimated.accessibilityDescription,
            "Estimated from local evidence; not directly reported"
        )
    }

    func testDiagnosticSourceKeysUseTruthfulProvenanceAndUnknownKeysStayEstimated() {
        XCTAssertEqual(DiagnosticSource.provenance(forRawValue: "ollama"), .backendReported)
        XCTAssertEqual(DiagnosticSource.provenance(forRawValue: "lmStudio"), .backendReported)
        XCTAssertEqual(DiagnosticSource.provenance(forRawValue: "browser"), .estimated)
        XCTAssertEqual(DiagnosticSource.provenance(forRawValue: "codex"), .estimated)
        XCTAssertEqual(DiagnosticSource.provenance(forRawValue: "claudeCode"), .estimated)
        XCTAssertEqual(DiagnosticSource.provenance(forRawValue: "processList"), .macOSSampled)
        XCTAssertEqual(DiagnosticSource.provenance(forRawValue: "coreUsage"), .macOSSampled)
        XCTAssertEqual(DiagnosticSource.provenance(forRawValue: "gpu"), .macOSSampled)
        XCTAssertEqual(DiagnosticSource.provenance(forRawValue: "systemHealth"), .macOSSampled)
        XCTAssertEqual(DiagnosticSource.provenance(forRawValue: "workloads"), .estimated)
        XCTAssertEqual(DiagnosticSource.provenance(forRawValue: "future-source"), .estimated)
    }

    func testWorkloadKindsExposeBackendProvenanceOnlyForLocalModelResponses() {
        XCTAssertEqual(WorkloadActivity.Kind.ollama.provenance, .backendReported)
        XCTAssertEqual(WorkloadActivity.Kind.lmStudio.provenance, .backendReported)
        XCTAssertEqual(WorkloadActivity.Kind.codex.provenance, .estimated)
        XCTAssertEqual(WorkloadActivity.Kind.claudeCode.provenance, .estimated)
        XCTAssertEqual(WorkloadActivity.Kind.chatGPTWeb.provenance, .estimated)
    }

    func testUnavailableMetricUsesDashes() {
        XCTAssertEqual(
            GaugeFormatter.menuBarTitle(
                state: .unavailable,
                metric: .aiMemory,
                aiCPUPercent: nil,
                aiMemoryBytes: nil
            ),
            "AI --"
        )
    }

    func testPausedStateOverridesConfiguredMetric() {
        XCTAssertEqual(
            GaugeFormatter.menuBarTitle(
                state: .paused,
                metric: .aiCPU,
                aiCPUPercent: 7.4,
                aiMemoryBytes: 1_200_000_000
            ),
            "AI Paused"
        )
    }

    func testUnavailableProcessMetricOverridesOtherwiseNormalState() {
        XCTAssertEqual(
            GaugeFormatter.menuBarTitle(
                state: .normal(""),
                metric: .aiCPU,
                aiCPUPercent: 0,
                aiMemoryBytes: 0,
                processMetricAvailability: .unavailable(message: "ps exited 1")
            ),
            "AI --"
        )
    }

    func testStaleProcessMetricIsCalledOutInsteadOfShowingCurrentValue() {
        XCTAssertEqual(
            GaugeFormatter.menuBarTitle(
                state: .normal(""),
                metric: .aiMemory,
                aiCPUPercent: 12,
                aiMemoryBytes: 500_000_000,
                processMetricAvailability: .stale(message: "ps timed out")
            ),
            "AI Stale"
        )
    }

    func testStateOnlyNamesCurrentHealth() {
        XCTAssertEqual(
            GaugeFormatter.menuBarTitle(
                state: .elevated("Memory pressure is elevated."),
                metric: .state,
                aiCPUPercent: 7.4,
                aiMemoryBytes: 1_200_000_000
            ),
            "AI Elevated"
        )
    }

    func testMenuBarCPUUsesWholeMacPercentage() {
        XCTAssertEqual(
            GaugeFormatter.menuBarTitle(
                state: .normal(""),
                metric: .aiCPU,
                aiCPUPercent: 7.4,
                aiMemoryBytes: 0
            ),
            "AI 7%"
        )
    }

    func testMenuBarMemoryUsesCompactDecimalUnits() {
        XCTAssertEqual(
            GaugeFormatter.menuBarTitle(
                state: .normal(""),
                metric: .aiMemory,
                aiCPUPercent: 0,
                aiMemoryBytes: 1_200_000_000
            ),
            "AI 1.2 GB"
        )
    }

    func testDetailedPercentPreservesOneDecimalPlace() {
        XCTAssertEqual(GaugeFormatter.percent(7.45), "7.5%")
        XCTAssertEqual(GaugeFormatter.percent(nil), "--")
    }

    func testMemoryUsesMegabytesBelowOneGigabyte() {
        XCTAssertEqual(GaugeFormatter.memory(950_000_000), "950 MB")
        XCTAssertEqual(GaugeFormatter.memory(nil), "--")
    }
}
