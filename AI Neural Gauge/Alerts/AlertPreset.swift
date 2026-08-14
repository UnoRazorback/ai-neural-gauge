import Foundation

enum AlertPreset: String, CaseIterable, Equatable, Sendable {
    case quiet
    case balanced
    case sensitive
    case custom
}

struct AlertPresetValues: Equatable, Sendable {
    let cpuPercent: Double
    let memoryBytes: Int64
    let cpuSustainedSeconds: Int
    let memorySustainedSeconds: Int
    let notifySeriousThermal: Bool
    let notifyCriticalMemoryPressure: Bool
    let cooldownSeconds: Int

    var thresholds: AlertThresholds {
        AlertThresholds(
            aiCPUPercent: cpuPercent,
            aiMemoryBytes: memoryBytes,
            aiCPUSustainedSeconds: TimeInterval(cpuSustainedSeconds),
            aiMemorySustainedSeconds: TimeInterval(memorySustainedSeconds),
            notifySeriousThermal: notifySeriousThermal,
            notifyCriticalMemoryPressure: notifyCriticalMemoryPressure,
            cooldownSeconds: TimeInterval(cooldownSeconds)
        )
    }
}

enum AlertPresetCalculator {
    private static let bytesPerDecimalGigabyte: Int64 = 1_000_000_000

    static func values(for preset: AlertPreset, physicalMemoryBytes: Int64) -> AlertPresetValues {
        let definition: (cpuPercent: Double, memoryFraction: Double, minimumGigabytes: Int64, sustainedSeconds: Int, cooldownSeconds: Int)
        switch preset {
        case .sensitive:
            definition = (60, 0.20, 2, 30, 5 * 60)
        case .balanced:
            definition = (80, 0.25, 4, 60, 15 * 60)
        case .quiet:
            definition = (90, 0.40, 6, 5 * 60, 30 * 60)
        case .custom:
            preconditionFailure("Custom presets do not have calculated values")
        }

        return AlertPresetValues(
            cpuPercent: definition.cpuPercent,
            memoryBytes: memoryThresholdBytes(
                physicalMemoryBytes: physicalMemoryBytes,
                fraction: definition.memoryFraction,
                minimumGigabytes: definition.minimumGigabytes
            ),
            cpuSustainedSeconds: definition.sustainedSeconds,
            memorySustainedSeconds: definition.sustainedSeconds,
            notifySeriousThermal: true,
            notifyCriticalMemoryPressure: true,
            cooldownSeconds: definition.cooldownSeconds
        )
    }

    static func matching(thresholds: AlertThresholds, physicalMemoryBytes: Int64) -> AlertPreset {
        for preset in [AlertPreset.sensitive, .balanced, .quiet] {
            if thresholds == values(for: preset, physicalMemoryBytes: physicalMemoryBytes).thresholds {
                return preset
            }
        }
        return .custom
    }

    private static func memoryThresholdBytes(
        physicalMemoryBytes: Int64,
        fraction: Double,
        minimumGigabytes: Int64
    ) -> Int64 {
        let installedBytes = max(physicalMemoryBytes, 0)
        let physicalGigabytes = Double(installedBytes) / Double(bytesPerDecimalGigabyte)
        let scaledGigabytes = Int64(ceil(physicalGigabytes * fraction))
        let thresholdBytes = max(scaledGigabytes, minimumGigabytes) * bytesPerDecimalGigabyte
        return min(thresholdBytes, installedBytes)
    }
}
