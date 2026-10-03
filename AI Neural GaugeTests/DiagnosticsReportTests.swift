import XCTest
@testable import AI_Neural_Gauge

final class DiagnosticsReportTests: XCTestCase {
    func testDiagnosticsContainOnlyApprovedFields() {
        let report = DiagnosticsReport.render(context: .fixture)

        XCTAssertTrue(report.contains("AI Neural Gauge: 0.3.2 (5)"))
        XCTAssertTrue(report.contains("Notification authorization: blocked"))
        XCTAssertFalse(report.contains("qwen-secret-model"))
        XCTAssertFalse(report.contains("/Users/scott"))
        XCTAssertFalse(report.contains("https://"))
        XCTAssertTrue(report.hasSuffix("Review this text before sharing it."))
    }

    func testUnavailableProcessSampleDoesNotRenderNumericZero() {
        let context = DiagnosticsContext.fixture(
            processSample: .unavailable
        )

        XCTAssertTrue(DiagnosticsReport.render(context: context).contains("Process sample: unavailable"))
        XCTAssertFalse(DiagnosticsReport.render(context: context).contains("Process sample: 0"))
    }

    func testLoadedBackendRemainsLoadedRatherThanActive() {
        let context = DiagnosticsContext.fixture(ollama: .loaded)

        let report = DiagnosticsReport.render(context: context)

        XCTAssertTrue(report.contains("Ollama: loaded"))
        XCTAssertFalse(report.contains("Ollama: active"))
    }

    func testDiagnosticsIncludeOnlySafeLocalAIActivityAggregates() {
        let context = DiagnosticsContext.fixture(
            localAIActivity: .available(active: 1, recent: 2, rejected: 1)
        )

        let report = DiagnosticsReport.render(context: context)

        XCTAssertTrue(report.contains("Local AI Activity: available; active 1; recent 2; rejected 1"))
        XCTAssertEqual(
            report.components(separatedBy: "\n").filter { $0.hasPrefix("Local AI Activity:") },
            ["Local AI Activity: available; active 1; recent 2; rejected 1"]
        )
        XCTAssertFalse(report.contains("SystemLanguageModel.default"))
        XCTAssertFalse(report.contains("11111111-1111"))
        XCTAssertFalse(report.contains("com.rayconsulting.localocr"))
        XCTAssertFalse(report.localizedCaseInsensitiveContains("prompt"))
        XCTAssertFalse(report.localizedCaseInsensitiveContains("response"))
    }

    func testDiagnosticsIncludeOnlySafeRoundtableActivityAggregates() {
        let context = DiagnosticsContext.fixture(
            aiActivity: .available(active: 2, recent: 1, rejected: 3)
        )

        let report = DiagnosticsReport.render(context: context)

        XCTAssertTrue(report.contains("AI Roundtable Activity: available; active 2; recent 1; rejected 3"))
        XCTAssertFalse(report.contains("22222222-2222"))
        XCTAssertFalse(report.contains("54321"))
        XCTAssertFalse(report.localizedCaseInsensitiveContains("prompt"))
        XCTAssertFalse(report.localizedCaseInsensitiveContains("response"))
    }

    func testDiagnosticsRenderEveryUnavailableLocalAIActivityStateWithoutClaimingZeroActivity() {
        let cases: [(DiagnosticsLocalAIActivityState, String)] = [
            (.notConfigured, "Local AI Activity: not configured"),
            (.disabled, "Local AI Activity: disabled"),
            (.unavailable, "Local AI Activity: unavailable")
        ]

        for (state, expectedLine) in cases {
            let report = DiagnosticsReport.render(
                context: .fixture(localAIActivity: state)
            )

            XCTAssertTrue(report.contains(expectedLine))
            XCTAssertFalse(report.contains("Local AI Activity: 0"))
        }
    }
}

private extension DiagnosticsContext {
    static var fixture: DiagnosticsContext {
        fixture()
    }

    static func fixture(
        processSample: DiagnosticsProcessSample = .available(age: .seconds(42)),
        ollama: DiagnosticsBackendAvailability = .loaded,
        lmStudio: DiagnosticsBackendAvailability = .unavailable,
        localAIActivity: DiagnosticsLocalAIActivityState = .notConfigured,
        aiActivity: DiagnosticsAIActivityState = .notConfigured
    ) -> DiagnosticsContext {
        DiagnosticsContext(
            metadata: AppMetadata(
                version: "0.3.2",
                build: "5",
                macOSVersion: "27.0",
                macOSBuild: "26A000",
                modelIdentifier: "Mac17,3",
                architecture: "arm64"
            ),
            displayMode: .compact,
            compactMetric: .aiCPU,
            monitoringState: .active,
            processSample: processSample,
            notificationAuthorization: .blocked,
            notificationPreferenceEnabled: true,
            backendStates: DiagnosticsBackendStates(ollama: ollama, lmStudio: lmStudio),
            localAIActivity: localAIActivity,
            aiActivity: aiActivity
        )
    }
}
