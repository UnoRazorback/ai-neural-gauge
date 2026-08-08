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

    func testMinimalModeUsesNoText() {
        XCTAssertEqual(GaugeFormatter.menuBarTitle(mode: .minimal, metric: .aiMemory,
            aiCPUPercent: 18, aiMemoryBytes: 3_200_000_000,
            processMetricAvailability: .available, isPaused: false), "")
    }

    func testCompactMemoryIsTheApprovedDefaultPresentation() {
        XCTAssertEqual(GaugeFormatter.menuBarTitle(mode: .compact, metric: .aiMemory,
            aiCPUPercent: 18, aiMemoryBytes: 3_200_000_000,
            processMetricAvailability: .available, isPaused: false), "3.2 GB")
    }

    func testDiagnosticShowsBothMetrics() {
        XCTAssertEqual(GaugeFormatter.menuBarTitle(mode: .diagnostic, metric: .aiMemory,
            aiCPUPercent: 18, aiMemoryBytes: 3_200_000_000,
            processMetricAvailability: .available, isPaused: false), "18% · 3.2 GB")
    }

    func testStaleAndUnavailableAreExplicit() {
        XCTAssertEqual(GaugeFormatter.menuBarTitle(mode: .compact, metric: .aiMemory,
            aiCPUPercent: 18, aiMemoryBytes: 3_200_000_000,
            processMetricAvailability: .stale(message: "timeout"), isPaused: false), "3.2 GB stale")
        XCTAssertEqual(GaugeFormatter.menuBarTitle(mode: .diagnostic, metric: .aiMemory,
            aiCPUPercent: nil, aiMemoryBytes: nil,
            processMetricAvailability: .unavailable(message: "ps failed"), isPaused: false), "--")
    }

    func testPausedModeKeepsValueButCallsOutPause() {
        XCTAssertEqual(GaugeFormatter.menuBarTitle(mode: .compact, metric: .aiMemory,
            aiCPUPercent: 18, aiMemoryBytes: 3_200_000_000,
            processMetricAvailability: .available, isPaused: true), "3.2 GB paused")
    }

    func testAccessibilityIncludesStaleAgeAndProvenance() {
        XCTAssertEqual(
            GaugeFormatter.menuBarAccessibilityDescription(
                title: "3.2 GB stale", stateTitle: "Normal",
                metricAgeSeconds: 28, provenance: .macOSSampled
            ),
            "AI Neural Gauge, Normal, 3.2 GB stale, last sampled 28 seconds ago, Sampled locally from macOS"
        )
    }

    func testAccessibilityExplicitlyCallsOutUnavailableStaleAge() {
        XCTAssertEqual(
            GaugeFormatter.menuBarAccessibilityDescription(
                title: "3.2 GB stale", stateTitle: "Normal",
                metricAgeSeconds: nil, provenance: .macOSSampled
            ),
            "AI Neural Gauge, Normal, 3.2 GB stale, sample age is unavailable, Sampled locally from macOS"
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
