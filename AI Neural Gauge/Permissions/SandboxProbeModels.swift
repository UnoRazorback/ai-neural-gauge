import Foundation

public enum ProbeStatus: String, Codable, Sendable {
    case supported
    case permissionRequired
    case restricted
    case unavailable
}

public struct CollectorProbeResult: Codable, Equatable, Sendable {
    public let collector: String
    public let status: ProbeStatus
    public let detail: String

    public init(collector: String, status: ProbeStatus, detail: String) {
        self.collector = collector
        self.status = status
        self.detail = detail
    }
}

public struct SandboxProbeReport: Codable, Equatable, Sendable {
    public let generatedAt: Date
    public let results: [CollectorProbeResult]

    public init(generatedAt: Date, results: [CollectorProbeResult]) {
        self.generatedAt = generatedAt
        self.results = results
    }
}

public enum SandboxProbeClassification {
    public static func status(for availability: SourceAvailability) -> ProbeStatus {
        switch availability {
        case .available:
            .supported
        case .permissionDenied:
            .permissionRequired
        case .unsupported:
            .unavailable
        case .failed:
            .restricted
        }
    }
}

enum SandboxProbeResultBuilder {
    static func results(
        from snapshot: DashboardSnapshot,
        notificationResult: CollectorProbeResult,
        launchAtLoginResult: CollectorProbeResult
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
            browserResult(from: snapshot),
            notificationResult,
            launchAtLoginResult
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

    private static func browserResult(from snapshot: DashboardSnapshot) -> CollectorProbeResult {
        guard let availability = snapshot.sourceAvailability["browser"] else {
            return CollectorProbeResult(
                collector: "browser-automation",
                status: .unavailable,
                detail: "Browser collector did not report an availability state."
            )
        }
        return switch availability {
        case .available:
            CollectorProbeResult(
                collector: "browser-automation",
                status: .supported,
                detail: "Automation was exercised without exporting browser content."
            )
        case .permissionDenied:
            CollectorProbeResult(
                collector: "browser-automation",
                status: .permissionRequired,
                detail: "Browser automation requires user permission."
            )
        case .failed:
            CollectorProbeResult(
                collector: "browser-automation",
                status: .restricted,
                detail: "Browser automation failed while running in App Sandbox."
            )
        case .unsupported:
            CollectorProbeResult(
                collector: "browser-automation",
                status: .unavailable,
                detail: "No supported browser was running; browser automation was not exercised."
            )
        }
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

public extension JSONEncoder {
    static var probeEncoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return encoder
    }
}
