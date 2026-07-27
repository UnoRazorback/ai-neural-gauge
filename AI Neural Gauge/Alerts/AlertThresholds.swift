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
}

public struct GaugeAlert: Equatable, Sendable {
    public let kind: GaugeAlertKind
    public let title: String
    public let message: String

    public init(kind: GaugeAlertKind, title: String, message: String) {
        self.kind = kind
        self.title = title
        self.message = message
    }
}

public struct AlertState: Equatable, Sendable {
    var beganAt: [GaugeAlertKind: Date] = [:]
    var lastNotificationAt: [GaugeAlertKind: Date] = [:]

    public init() {}
}
