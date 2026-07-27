import Foundation

enum GaugeFormatter {
    static func menuBarTitle(
        state: GaugePresentationState,
        metric: MenuBarMetric,
        aiCPUPercent: Double?,
        aiMemoryBytes: Int64?,
        processMetricAvailability: ProcessMetricAvailability = .available
    ) -> String {
        if case .paused = state {
            return "AI Paused"
        }

        switch processMetricAvailability {
        case .unavailable:
            return "AI --"
        case .stale:
            return "AI Stale"
        case .available:
            if case .unavailable = state { return "AI --" }
        }

        switch state {
        case .unavailable, .paused:
            return "AI --"
        case .normal, .elevated, .heavy:
            break
        }

        switch metric {
        case .state:
            return "AI \(stateTitle(state))"
        case .aiCPU:
            guard let aiCPUPercent else { return "AI --" }
            return "AI \(Int(aiCPUPercent.rounded()))%"
        case .aiMemory:
            return "AI \(memory(aiMemoryBytes))"
        }
    }

    static func percent(_ value: Double?) -> String {
        guard let value, value.isFinite else { return "--" }
        return String(format: "%.1f%%", value)
    }

    static func memory(_ bytes: Int64?) -> String {
        guard let bytes else { return "--" }
        if bytes >= 1_000_000_000 {
            return String(format: "%.1f GB", Double(bytes) / 1_000_000_000)
        }
        return "\(max(0, bytes) / 1_000_000) MB"
    }

    private static func stateTitle(_ state: GaugePresentationState) -> String {
        switch state {
        case .unavailable: "Unavailable"
        case .normal: "Normal"
        case .elevated: "Elevated"
        case .heavy: "Heavy"
        case .paused: "Paused"
        }
    }
}
