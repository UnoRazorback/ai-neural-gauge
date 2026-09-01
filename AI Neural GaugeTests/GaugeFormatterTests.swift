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
        XCTAssertEqual(MetricProvenance.appReported.title, "App reported")
        XCTAssertEqual(
            MetricProvenance.appReported.accessibilityDescription,
            "Reported by a participating app"
        )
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
        XCTAssertEqual(DiagnosticSource.provenance(forRawValue: "localAIActivity"), .appReported)
        XCTAssertEqual(DiagnosticSource.provenance(forRawValue: "future-source"), .estimated)
    }

    func testWorkloadKindsExposeBackendProvenanceOnlyForLocalModelResponses() {
        XCTAssertEqual(WorkloadActivity.Kind.ollama.provenance, .backendReported)
        XCTAssertEqual(WorkloadActivity.Kind.lmStudio.provenance, .backendReported)
        XCTAssertEqual(WorkloadActivity.Kind.localAIActivity.provenance, .appReported)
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

    func testMenuBarModeAcceptanceMatrixAcrossFreshStaleUnavailableAndPausedStates() {
        let scenarios: [(
            name: String,
            mode: MenuBarDisplayMode,
            metric: MenuBarMetric,
            availability: ProcessMetricAvailability,
            paused: Bool,
            expected: String
        )] = [
            ("minimal fresh", .minimal, .aiMemory, .available, false, ""),
            ("minimal stale", .minimal, .aiMemory, .stale(message: "fixture stale"), false, ""),
            ("minimal unavailable", .minimal, .aiMemory, .unavailable(message: "fixture unavailable"), false, ""),
            ("minimal paused", .minimal, .aiMemory, .available, true, ""),
            ("compact CPU fresh", .compact, .aiCPU, .available, false, "18%"),
            ("compact CPU stale", .compact, .aiCPU, .stale(message: "fixture stale"), false, "18% stale"),
            ("compact CPU unavailable", .compact, .aiCPU, .unavailable(message: "fixture unavailable"), false, "--"),
            ("compact CPU paused", .compact, .aiCPU, .available, true, "18% paused"),
            ("compact memory fresh", .compact, .aiMemory, .available, false, "3.2 GB"),
            ("compact memory stale", .compact, .aiMemory, .stale(message: "fixture stale"), false, "3.2 GB stale"),
            ("compact memory unavailable", .compact, .aiMemory, .unavailable(message: "fixture unavailable"), false, "--"),
            ("compact memory paused", .compact, .aiMemory, .available, true, "3.2 GB paused"),
            ("diagnostic fresh", .diagnostic, .aiMemory, .available, false, "18% · 3.2 GB"),
            ("diagnostic stale", .diagnostic, .aiMemory, .stale(message: "fixture stale"), false, "18% · 3.2 GB stale"),
            ("diagnostic unavailable", .diagnostic, .aiMemory, .unavailable(message: "fixture unavailable"), false, "--"),
            ("diagnostic paused", .diagnostic, .aiMemory, .available, true, "18% · 3.2 GB paused")
        ]

        for scenario in scenarios {
            XCTAssertEqual(
                GaugeFormatter.menuBarTitle(
                    mode: scenario.mode,
                    metric: scenario.metric,
                    aiCPUPercent: 18,
                    aiMemoryBytes: 3_200_000_000,
                    processMetricAvailability: scenario.availability,
                    isPaused: scenario.paused
                ),
                scenario.expected,
                scenario.name
            )
        }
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
