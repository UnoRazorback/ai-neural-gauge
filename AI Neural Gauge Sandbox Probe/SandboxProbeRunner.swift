import Foundation
import ServiceManagement
import UserNotifications

struct SandboxProbeRun: Sendable {
    let report: SandboxProbeReport
    let outputURL: URL
}

struct SandboxProbeRunner: Sendable {
    private let collector: any SnapshotCollecting

    init(collector: any SnapshotCollecting = SnapshotCollector()) {
        self.collector = collector
    }

    func run() async throws -> SandboxProbeRun {
        let snapshot = await collectSnapshot()
        let notificationSettings = await UNUserNotificationCenter.current().notificationSettings()
        let launchAtLoginStatus = SMAppService.mainApp.status
        let report = SandboxProbeReport(
            generatedAt: .now,
            results: Self.results(
                from: snapshot,
                notificationStatus: notificationSettings.authorizationStatus,
                launchAtLoginStatus: launchAtLoginStatus
            )
        )
        let directory = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let output = directory.appendingPathComponent("sandbox-probe.json")
        try JSONEncoder.probeEncoder.encode(report).write(
            to: output,
            options: .atomic
        )
        return SandboxProbeRun(report: report, outputURL: output)
    }

    func collectSnapshot() async -> DashboardSnapshot {
        await collector.warmSystemCPU()
        return await collector.collect(forceWorkloads: true)
    }

    static func results(
        from snapshot: DashboardSnapshot,
        notificationStatus: UNAuthorizationStatus,
        launchAtLoginStatus: SMAppService.Status
    ) -> [CollectorProbeResult] {
        [
            processListResult(from: snapshot),
            availabilityResult(
                collector: "system-cpu",
                isAvailable: snapshot.health.systemCPUPercent != nil
            ),
            coreUsageResult(from: snapshot),
            availabilityResult(
                collector: "memory-pressure",
                isAvailable: snapshot.health.memoryPressure != .unavailable
            ),
            availabilityResult(
                collector: "swap",
                isAvailable: snapshot.health.swapUsedBytes != nil
            ),
            gpuResult(from: snapshot),
            availabilityResult(
                collector: "power",
                isAvailable: snapshot.health.powerSource != .unknown
            ),
            availabilityResult(
                collector: "thermal",
                isAvailable: snapshot.health.thermalState != .unavailable
            ),
            workloadResult(
                collector: "ollama",
                key: "ollama",
                snapshot: snapshot,
                supportedDetail: "Loopback collector completed without exporting model details."
            ),
            workloadResult(
                collector: "lm-studio",
                key: "lmStudio",
                snapshot: snapshot,
                supportedDetail: "Loopback collector completed without exporting model details."
            ),
            CollectorProbeResult(
                collector: "claude-code-sessions",
                status: .restricted,
                detail: "App Sandbox does not grant access to session directories."
            ),
            CollectorProbeResult(
                collector: "codex-sessions",
                status: .restricted,
                detail: "App Sandbox does not grant access to session directories."
            ),
            workloadResult(
                collector: "browser-automation",
                key: "browser",
                snapshot: snapshot,
                supportedDetail: "Collector completed without exporting browser content."
            ),
            notificationResult(status: notificationStatus),
            launchAtLoginResult(status: launchAtLoginStatus)
        ]
    }

    private static func processListResult(from snapshot: DashboardSnapshot) -> CollectorProbeResult {
        switch snapshot.processMetricAvailability {
        case .available:
            CollectorProbeResult(
                collector: "process-list",
                status: .supported,
                detail: "Collector completed without exporting process details."
            )
        case .stale, .unavailable:
            CollectorProbeResult(
                collector: "process-list",
                status: .restricted,
                detail: "Collector could not obtain fresh process metrics in App Sandbox."
            )
        }
    }

    private static func coreUsageResult(from snapshot: DashboardSnapshot) -> CollectorProbeResult {
        if !snapshot.coreUsage.isEmpty {
            return availabilityResult(collector: "per-core-cpu", isAvailable: true)
        }
        let wasRestricted = snapshot.diagnostics.contains { $0.source == .coreUsage }
        return CollectorProbeResult(
            collector: "per-core-cpu",
            status: wasRestricted ? .restricted : .unavailable,
            detail: wasRestricted
                ? "Collector failed while running in App Sandbox."
                : "Metric is unavailable on this system."
        )
    }

    private static func gpuResult(from snapshot: DashboardSnapshot) -> CollectorProbeResult {
        if snapshot.gpuTelemetry.status == .available {
            return CollectorProbeResult(
                collector: "gpu",
                status: .supported,
                detail: "Collector completed without exporting device details."
            )
        }
        let wasRestricted = snapshot.diagnostics.contains { $0.source == .gpu }
        return CollectorProbeResult(
            collector: "gpu",
            status: wasRestricted ? .restricted : .unavailable,
            detail: wasRestricted
                ? "Collector failed while running in App Sandbox."
                : "Metric is unavailable on this system."
        )
    }

    private static func workloadResult(
        collector: String,
        key: String,
        snapshot: DashboardSnapshot,
        supportedDetail: String
    ) -> CollectorProbeResult {
        guard let availability = snapshot.sourceAvailability[key] else {
            return CollectorProbeResult(
                collector: collector,
                status: .unavailable,
                detail: "Collector did not report an availability state."
            )
        }
        let status = SandboxProbeClassification.status(for: availability)
        return CollectorProbeResult(
            collector: collector,
            status: status,
            detail: detail(for: status, supportedDetail: supportedDetail)
        )
    }

    private static func availabilityResult(
        collector: String,
        isAvailable: Bool
    ) -> CollectorProbeResult {
        CollectorProbeResult(
            collector: collector,
            status: isAvailable ? .supported : .unavailable,
            detail: isAvailable
                ? "Metric is available."
                : "Metric is unavailable on this system."
        )
    }

    private static func notificationResult(status: UNAuthorizationStatus) -> CollectorProbeResult {
        switch status {
        case .authorized, .provisional, .ephemeral:
            CollectorProbeResult(
                collector: "notifications",
                status: .supported,
                detail: "Notification authorization is available."
            )
        case .denied, .notDetermined:
            CollectorProbeResult(
                collector: "notifications",
                status: .permissionRequired,
                detail: "User authorization is required."
            )
        @unknown default:
            CollectorProbeResult(
                collector: "notifications",
                status: .unavailable,
                detail: "Notification authorization state is unavailable."
            )
        }
    }

    private static func launchAtLoginResult(status: SMAppService.Status) -> CollectorProbeResult {
        switch status {
        case .enabled, .notRegistered:
            CollectorProbeResult(
                collector: "launch-at-login",
                status: .supported,
                detail: "Launch-at-login status is available."
            )
        case .requiresApproval:
            CollectorProbeResult(
                collector: "launch-at-login",
                status: .permissionRequired,
                detail: "User approval is required."
            )
        case .notFound:
            CollectorProbeResult(
                collector: "launch-at-login",
                status: .unavailable,
                detail: "Launch-at-login service is unavailable for the probe."
            )
        @unknown default:
            CollectorProbeResult(
                collector: "launch-at-login",
                status: .unavailable,
                detail: "Launch-at-login status is unavailable."
            )
        }
    }

    private static func detail(for status: ProbeStatus, supportedDetail: String) -> String {
        switch status {
        case .supported:
            supportedDetail
        case .permissionRequired:
            "User permission is required."
        case .restricted:
            "Collector failed while running in App Sandbox."
        case .unavailable:
            "Collector is unavailable on this system."
        }
    }
}
