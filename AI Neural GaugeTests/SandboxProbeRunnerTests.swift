import Foundation
import XCTest
@testable import AI_Neural_Gauge

final class SandboxProbeRunnerTests: XCTestCase {
    func testPermissionDeniedMapsToPermissionRequired() {
        XCTAssertEqual(
            SandboxProbeClassification.status(for: .permissionDenied(message: "denied")),
            .permissionRequired
        )
    }

    func testFailedSourceMapsToRestricted() {
        XCTAssertEqual(
            SandboxProbeClassification.status(for: .failed(message: "Operation not permitted")),
            .restricted
        )
    }

    func testProbeEncoderUsesStableDatesAndSortedKeys() throws {
        let report = SandboxProbeReport(
            generatedAt: Date(timeIntervalSince1970: 0),
            results: [
                CollectorProbeResult(
                    collector: "process-list",
                    status: .supported,
                    detail: "Collector completed."
                )
            ]
        )

        let data = try JSONEncoder.probeEncoder.encode(report)
        let json = try XCTUnwrap(String(data: data, encoding: .utf8))
        let generatedAt = try XCTUnwrap(json.range(of: "\"generatedAt\""))
        let results = try XCTUnwrap(json.range(of: "\"results\""))

        XCTAssertTrue(json.contains("\"1970-01-01T00:00:00Z\""))
        XCTAssertLessThan(generatedAt.lowerBound, results.lowerBound)
    }

    func testSystemCPUResultIsSupportedWhenWarmSnapshotContainsUsage() {
        let results = SandboxProbeResultBuilder.results(
            from: .probe(systemCPUPercent: 42),
            notificationResult: .notificationFixture,
            launchAtLoginResult: .launchAtLoginFixture
        )

        XCTAssertEqual(results.first { $0.collector == "system-cpu" }?.status, .supported)
    }

    func testProbeResultsUseRequiredCollectorOrder() {
        let results = SandboxProbeResultBuilder.results(
            from: .probe(systemCPUPercent: 42),
            notificationResult: .notificationFixture,
            launchAtLoginResult: .launchAtLoginFixture
        )

        XCTAssertEqual(
            results.map(\.collector),
            [
                "process-list",
                "system-cpu",
                "per-core-cpu",
                "memory-pressure",
                "swap",
                "gpu",
                "power",
                "thermal",
                "ollama",
                "lm-studio",
                "claude-code-sessions",
                "codex-sessions",
                "browser-automation",
                "notifications",
                "launch-at-login"
            ]
        )
    }

    func testWorkloadAvailabilityDrivesProbeStatuses() {
        let results = SandboxProbeResultBuilder.results(
            from: .probe(
                systemCPUPercent: 42,
                sourceAvailability: [
                    "ollama": .failed(message: "Endpoint refused."),
                    "lmStudio": .available,
                    "browser": .permissionDenied(message: "Automation denied.")
                ]
            ),
            notificationResult: .notificationFixture,
            launchAtLoginResult: .launchAtLoginFixture
        )

        XCTAssertEqual(results.first { $0.collector == "ollama" }?.status, .restricted)
        XCTAssertEqual(results.first { $0.collector == "lm-studio" }?.status, .supported)
        XCTAssertEqual(results.first { $0.collector == "browser-automation" }?.status, .permissionRequired)
    }

    func testBrowserProbeDistinguishesUnexercisedSuccessfulAndFailedAutomation() throws {
        let cases: [(SourceAvailability, ProbeStatus, String)] = [
            (
                .unsupported(message: "No supported browser is running; browser automation was not exercised."),
                .unavailable,
                "No supported browser was running; browser automation was not exercised."
            ),
            (
                .available,
                .supported,
                "Automation was exercised without exporting browser content."
            ),
            (
                .permissionDenied(message: "Browser activity requires Automation access."),
                .permissionRequired,
                "Browser automation requires user permission."
            ),
            (
                .failed(message: "Browser activity could not be read."),
                .restricted,
                "Browser automation failed while running in App Sandbox."
            )
        ]

        for (availability, expectedStatus, expectedDetail) in cases {
            let results = SandboxProbeResultBuilder.results(
                from: .probe(
                    systemCPUPercent: 42,
                    sourceAvailability: [
                        "ollama": .available,
                        "lmStudio": .available,
                        "browser": availability
                    ]
                ),
                notificationResult: .notificationFixture,
                launchAtLoginResult: .launchAtLoginFixture
            )
            let browser = try XCTUnwrap(
                results.first { $0.collector == "browser-automation" }
            )

            XCTAssertEqual(browser.status, expectedStatus)
            XCTAssertEqual(browser.detail, expectedDetail)
        }
    }
}

private extension DashboardSnapshot {
    static func probe(
        systemCPUPercent: Double?,
        sourceAvailability: [String: SourceAvailability] = [
            "ollama": .available,
            "lmStudio": .available,
            "browser": .available
        ]
    ) -> DashboardSnapshot {
        DashboardSnapshot(
            timestamp: Date(timeIntervalSince1970: 1_000),
            isAvailable: true,
            health: SystemHealthSnapshot(
                timestamp: Date(timeIntervalSince1970: 1_000),
                systemCPUPercent: systemCPUPercent,
                perCoreCPUPercent: [systemCPUPercent ?? 0],
                availableMemoryBytes: 1,
                memoryPressure: .normal,
                swapUsedBytes: 0,
                thermalState: .nominal,
                powerSource: .ac,
                isLowPowerModeEnabled: false,
                batteryChargePercent: 100
            ),
            aiCPUPercent: 0,
            aiMemoryBytes: 0,
            leadingAIApplicationName: nil,
            hasActiveLocalModel: false,
            coreUsage: [],
            gpuTelemetry: .unavailable("Unavailable in test."),
            sourceAvailability: sourceAvailability
        )
    }
}

private extension CollectorProbeResult {
    static let notificationFixture = CollectorProbeResult(
        collector: "notifications",
        status: .permissionRequired,
        detail: "User authorization is required."
    )

    static let launchAtLoginFixture = CollectorProbeResult(
        collector: "launch-at-login",
        status: .unavailable,
        detail: "Launch-at-login service is unavailable for the probe."
    )
}
