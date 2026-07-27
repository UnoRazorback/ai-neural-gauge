import Foundation

public struct RefreshSettings: Equatable, Sendable {
    public let acInterval: Duration
    public let batteryInterval: Duration
    public let adaptOnBattery: Bool
    public let adaptForLowPowerMode: Bool

    public init(
        acInterval: Duration,
        batteryInterval: Duration,
        adaptOnBattery: Bool,
        adaptForLowPowerMode: Bool
    ) {
        self.acInterval = acInterval
        self.batteryInterval = batteryInterval
        self.adaptOnBattery = adaptOnBattery
        self.adaptForLowPowerMode = adaptForLowPowerMode
    }

    public static let defaults = RefreshSettings(
        acInterval: .seconds(5),
        batteryInterval: .seconds(15),
        adaptOnBattery: true,
        adaptForLowPowerMode: true
    )
}

public enum RefreshPolicy {
    public static func interval(
        settings: RefreshSettings,
        health: SystemHealthSnapshot,
        paused: Bool
    ) -> Duration? {
        guard !paused else { return nil }
        if settings.adaptForLowPowerMode && health.isLowPowerModeEnabled {
            return settings.batteryInterval
        }
        if settings.adaptOnBattery && health.powerSource == .battery {
            return settings.batteryInterval
        }
        return settings.acInterval
    }
}
