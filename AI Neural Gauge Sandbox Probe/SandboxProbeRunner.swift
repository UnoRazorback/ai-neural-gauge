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
        await collector.warmSystemCPU()
        let snapshot = await collector.collect(forceWorkloads: true)
        let notificationSettings = await UNUserNotificationCenter.current().notificationSettings()
        let launchAtLoginStatus = SMAppService.mainApp.status
        let report = SandboxProbeReport(
            generatedAt: .now,
            results: SandboxProbeResultBuilder.results(
                from: snapshot,
                notificationResult: Self.notificationResult(
                    status: notificationSettings.authorizationStatus
                ),
                launchAtLoginResult: Self.launchAtLoginResult(
                    status: launchAtLoginStatus
                )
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
}
