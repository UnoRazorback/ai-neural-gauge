import Foundation

// Task 4 owns collection and will expand this canonical shape with its retained
// process, workload, GPU, trend, and diagnostic data rather than duplicating it.
public struct DashboardSnapshot: Equatable, Sendable {
    public let isAvailable: Bool
    public let health: SystemHealthSnapshot
    public let aiCPUPercent: Double
    public let aiMemoryBytes: Int64
    public let leadingAIApplicationName: String?
    public let hasActiveLocalModel: Bool

    public init(
        isAvailable: Bool,
        health: SystemHealthSnapshot,
        aiCPUPercent: Double,
        aiMemoryBytes: Int64,
        leadingAIApplicationName: String?,
        hasActiveLocalModel: Bool
    ) {
        self.isAvailable = isAvailable
        self.health = health
        self.aiCPUPercent = aiCPUPercent
        self.aiMemoryBytes = aiMemoryBytes
        self.leadingAIApplicationName = leadingAIApplicationName
        self.hasActiveLocalModel = hasActiveLocalModel
    }

    public static let unavailable = DashboardSnapshot(
        isAvailable: false,
        health: SystemHealthSnapshot(
            timestamp: .distantPast,
            systemCPUPercent: nil,
            perCoreCPUPercent: nil,
            availableMemoryBytes: nil,
            memoryPressure: .unavailable,
            swapUsedBytes: nil,
            thermalState: .unavailable,
            powerSource: .unknown,
            isLowPowerModeEnabled: false,
            batteryChargePercent: nil
        ),
        aiCPUPercent: 0,
        aiMemoryBytes: 0,
        leadingAIApplicationName: nil,
        hasActiveLocalModel: false
    )
}

// Task 6 owns persisted alert configuration and will extend this canonical
// policy input with sustained-duration and notification settings.
public struct AlertThresholds: Equatable, Sendable {
    public let aiCPUPercent: Double
    public let aiMemoryBytes: Int64

    public init(aiCPUPercent: Double, aiMemoryBytes: Int64) {
        self.aiCPUPercent = aiCPUPercent
        self.aiMemoryBytes = aiMemoryBytes
    }

    public static let defaults = AlertThresholds(aiCPUPercent: 80, aiMemoryBytes: 4_000_000_000)
}

public enum HealthSeverity: String, Equatable, Sendable {
    case unavailable
    case normal
    case elevated
    case heavy
}

public enum HealthExplanationCategory: String, Equatable, Sendable {
    case unavailableSnapshot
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

        switch snapshot.health.memoryPressure {
        case .critical:
            return assessment(
                .heavy,
                .memoryPressureCritical,
                "macOS memory pressure is critical; AI activity is correlated with this condition."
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
            return assessment(.elevated, .memoryPressureWarning, "macOS memory pressure is elevated.")
        case .normal, .critical, .unavailable:
            break
        }

        if snapshot.health.thermalState == .fair {
            return assessment(.elevated, .thermalFair, "This Mac is warmer than usual.")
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
