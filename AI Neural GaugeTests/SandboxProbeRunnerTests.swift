import Foundation
import ServiceManagement
import UserNotifications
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

    func testProbeWarmsOnlySystemCPUBeforeCollectingSnapshot() async {
        let collector = WarmingSnapshotCollector()
        let runner = SandboxProbeRunner(collector: collector)

        let snapshot = await runner.collectSnapshot()

        XCTAssertEqual(snapshot.health.systemCPUPercent, 42)
        let events = await collector.recordedEvents()
        XCTAssertEqual(events, [.warmSystemCPU, .collect])
    }

    func testSystemCPUResultIsSupportedWhenWarmSnapshotContainsUsage() {
        let results = SandboxProbeRunner.results(
            from: .probe(systemCPUPercent: 42),
            notificationStatus: .denied,
            launchAtLoginStatus: .notFound
        )

        XCTAssertEqual(results.first { $0.collector == "system-cpu" }?.status, .supported)
    }

    func testProbeResultsUseRequiredCollectorOrder() {
        let results = SandboxProbeRunner.results(
            from: .probe(systemCPUPercent: 42),
            notificationStatus: .denied,
            launchAtLoginStatus: .notFound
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
}

private actor WarmingSnapshotCollector: SnapshotCollecting {
    enum Event: Equatable {
        case warmSystemCPU
        case collect
    }

    private var isWarm = false
    private var events: [Event] = []

    func warmSystemCPU() {
        isWarm = true
        events.append(.warmSystemCPU)
    }

    func collect(forceWorkloads: Bool) -> DashboardSnapshot {
        events.append(.collect)
        return .probe(systemCPUPercent: isWarm ? 42 : nil)
    }

    func recordedEvents() -> [Event] {
        events
    }
}

private extension DashboardSnapshot {
    static func probe(systemCPUPercent: Double?) -> DashboardSnapshot {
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
            sourceAvailability: [
                "ollama": .available,
                "lmStudio": .available,
                "browser": .available
            ]
        )
    }
}
