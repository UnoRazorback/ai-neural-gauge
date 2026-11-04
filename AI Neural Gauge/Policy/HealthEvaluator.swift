import Foundation

public enum HealthSeverity: String, Equatable, Sendable {
    case unavailable
    case normal
    case elevated
    case heavy
}

public enum HealthExplanationCategory: String, Equatable, Sendable {
    case unavailableSnapshot
    case processMetricsUnavailable
    case processMetricsStale
    case normal
    case memoryPressureWarning
    case memoryPressureCritical
    case thermalFair
    case thermalSeriousOrCritical
    case localModelOnBattery
    case aiCPUThreshold
    case aiMemoryThreshold
}

public struct HealthAssessment: Equatable, Sendable {
    public let severity: HealthSeverity
    public let primaryExplanationCategory: HealthExplanationCategory
    public let primaryExplanation: String

    public init(
        severity: HealthSeverity,
        primaryExplanationCategory: HealthExplanationCategory,
        primaryExplanation: String
    ) {
        self.severity = severity
        self.primaryExplanationCategory = primaryExplanationCategory
        self.primaryExplanation = primaryExplanation
    }
}

public enum HealthEvaluator {
    public static func evaluate(
        snapshot: DashboardSnapshot,
        thresholds: AlertThresholds
    ) -> HealthAssessment {
        guard snapshot.isAvailable else {
            return assessment(.unavailable, .unavailableSnapshot, "System health data is unavailable.")
        }

        switch snapshot.processMetricAvailability {
        case .available:
            break
        case .unavailable(let message):
            return assessment(
                .unavailable,
                .processMetricsUnavailable,
                "AI process metrics are unavailable: \(message)"
            )
        case .stale(let message):
            return assessment(
                .unavailable,
                .processMetricsStale,
                "AI process metrics are stale; showing the last usable sample: \(message)"
            )
        }

        switch snapshot.health.memoryPressure {
        case .critical:
            return assessment(
                .heavy,
                .memoryPressureCritical,
                "Estimated memory pressure is critical (less than 5% RAM available); this does not establish which task caused it."
            )
        case .normal, .warning, .unavailable:
            break
        }

        switch snapshot.health.thermalState {
        case .serious, .critical:
            return assessment(.heavy, .thermalSeriousOrCritical, "This Mac has a serious thermal condition.")
        case .nominal, .fair, .unavailable:
            break
        }

        if snapshot.aiCPUPercent >= thresholds.aiCPUPercent {
            return assessment(.heavy, .aiCPUThreshold, "AI CPU use exceeds its configured threshold.")
        }
        if snapshot.aiMemoryBytes >= thresholds.aiMemoryBytes {
            return assessment(.heavy, .aiMemoryThreshold, "AI memory use exceeds its configured threshold.")
        }

        switch snapshot.health.memoryPressure {
        case .warning:
            return assessment(.elevated, .memoryPressureWarning, "Estimated memory pressure is elevated (less than 10% RAM available).")
        case .normal, .critical, .unavailable:
            break
        }

        if snapshot.health.thermalState == .fair {
            return assessment(.elevated, .thermalFair, "macOS reports slightly elevated thermal pressure.")
        }
        if snapshot.hasActiveLocalModel && snapshot.health.powerSource == .battery {
            let name = snapshot.leadingAIApplicationName ?? "A local model"
            return assessment(.elevated, .localModelOnBattery, "\(name) has active local-model activity while this Mac is on battery.")
        }

        return assessment(.normal, .normal, "No material health thresholds are crossed.")
    }

    private static func assessment(
        _ severity: HealthSeverity,
        _ category: HealthExplanationCategory,
        _ explanation: String
    ) -> HealthAssessment {
        HealthAssessment(
            severity: severity,
            primaryExplanationCategory: category,
            primaryExplanation: explanation
        )
    }
}
