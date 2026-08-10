import Foundation

public struct AlertThresholds: Equatable, Sendable {
    public let aiCPUPercent: Double
    public let aiMemoryBytes: Int64
    public let aiCPUSustainedSeconds: TimeInterval
    public let aiMemorySustainedSeconds: TimeInterval
    public let notifySeriousThermal: Bool
    public let notifyCriticalMemoryPressure: Bool
    public let cooldownSeconds: TimeInterval

    public init(
        aiCPUPercent: Double = 80,
        aiMemoryBytes: Int64 = 4_000_000_000,
        aiCPUSustainedSeconds: TimeInterval = 60,
        aiMemorySustainedSeconds: TimeInterval = 60,
        notifySeriousThermal: Bool = true,
        notifyCriticalMemoryPressure: Bool = true,
        cooldownSeconds: TimeInterval = 15 * 60
    ) {
        self.aiCPUPercent = aiCPUPercent
        self.aiMemoryBytes = aiMemoryBytes
        self.aiCPUSustainedSeconds = aiCPUSustainedSeconds
        self.aiMemorySustainedSeconds = aiMemorySustainedSeconds
        self.notifySeriousThermal = notifySeriousThermal
        self.notifyCriticalMemoryPressure = notifyCriticalMemoryPressure
        self.cooldownSeconds = cooldownSeconds
    }

    public static let defaults = AlertThresholds()
}

public enum GaugeAlertKind: String, Equatable, Hashable, Sendable {
    case aiCPU
    case aiMemory
    case seriousThermal
    case criticalMemoryPressure

    var displayTitle: String {
        switch self {
        case .aiCPU: "AI CPU"
        case .aiMemory: "AI memory"
        case .seriousThermal: "Thermal condition"
        case .criticalMemoryPressure: "Memory pressure"
        }
    }
}

public enum GaugeAlertSeverity: String, Equatable, Sendable {
    case warning
    case critical
}

public struct GaugeAlert: Equatable, Sendable {
    public let kind: GaugeAlertKind
    public let severity: GaugeAlertSeverity
    public let title: String
    public let condition: String
    public let correlationNote: String?
    public let suggestedAction: String

    public init(
        kind: GaugeAlertKind,
        severity: GaugeAlertSeverity,
        title: String,
        condition: String,
        correlationNote: String?,
        suggestedAction: String
    ) {
        self.kind = kind
        self.severity = severity
        self.title = title
        self.condition = condition
        self.correlationNote = correlationNote
        self.suggestedAction = suggestedAction
    }

    public var notificationBody: String {
        [condition, correlationNote, suggestedAction]
            .compactMap { $0 }
            .joined(separator: " ")
    }
}

public struct AlertState: Equatable, Sendable {
    var beganAt: [GaugeAlertKind: Date] = [:]
    var lastNotificationAt: [GaugeAlertKind: Date] = [:]

    public init() {}
}

public struct AlertEvaluation: Equatable, Sendable {
    public let inlineAlert: GaugeAlert?
    public let notificationAlert: GaugeAlert?

    public init(inlineAlert: GaugeAlert?, notificationAlert: GaugeAlert?) {
        self.inlineAlert = inlineAlert
        self.notificationAlert = notificationAlert
    }

    public static let none = AlertEvaluation(inlineAlert: nil, notificationAlert: nil)
}
