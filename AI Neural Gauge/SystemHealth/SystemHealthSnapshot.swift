import Foundation

public enum MemoryPressureLevel: String, Equatable, Sendable {
    case normal
    case warning
    case critical
    case unavailable
}

public enum PowerSource: String, Equatable, Sendable {
    case ac
    case battery
    case unknown
}

public enum ThermalState: String, Equatable, Sendable {
    case nominal
    case fair
    case serious
    case critical
    case unavailable
}

public struct SystemHealthSnapshot: Equatable, Sendable {
    public let timestamp: Date
    public let systemCPUPercent: Double?
    public let perCoreCPUPercent: [Double]?
    public let availableMemoryBytes: Int64?
    public let memoryPressure: MemoryPressureLevel
    public let swapUsedBytes: Int64?
    public let thermalState: ThermalState
    public let powerSource: PowerSource
    public let isLowPowerModeEnabled: Bool
    public let batteryChargePercent: Int?

    public init(
        timestamp: Date,
        systemCPUPercent: Double?,
        perCoreCPUPercent: [Double]?,
        availableMemoryBytes: Int64?,
        memoryPressure: MemoryPressureLevel,
        swapUsedBytes: Int64?,
        thermalState: ThermalState,
        powerSource: PowerSource,
        isLowPowerModeEnabled: Bool,
        batteryChargePercent: Int?
    ) {
        self.timestamp = timestamp
        self.systemCPUPercent = systemCPUPercent
        self.perCoreCPUPercent = perCoreCPUPercent
        self.availableMemoryBytes = availableMemoryBytes
        self.memoryPressure = memoryPressure
        self.swapUsedBytes = swapUsedBytes
        self.thermalState = thermalState
        self.powerSource = powerSource
        self.isLowPowerModeEnabled = isLowPowerModeEnabled
        self.batteryChargePercent = batteryChargePercent
    }
}
