import Foundation

enum GaugeFormatter {
    static func menuBarTitle(
        mode: MenuBarDisplayMode,
        metric: MenuBarMetric,
        aiCPUPercent: Double?,
        aiMemoryBytes: Int64?,
        processMetricAvailability: ProcessMetricAvailability,
        isPaused: Bool
    ) -> String {
        guard mode != .minimal else { return "" }

        let value: String
        if case .unavailable = processMetricAvailability {
            value = "--"
        } else {
            switch mode {
            case .minimal:
                value = ""
            case .compact:
                value = compactMetric(metric, aiCPUPercent: aiCPUPercent, aiMemoryBytes: aiMemoryBytes)
            case .diagnostic:
                value = "\(cpu(aiCPUPercent)) · \(memory(aiMemoryBytes))"
            }
        }

        var annotations = [String]()
        if case .stale = processMetricAvailability {
            annotations.append("stale")
        }
        if isPaused {
            annotations.append("paused")
        }
        return ([value] + annotations).joined(separator: " ")
    }

    static func menuBarAccessibilityDescription(
        title: String,
        stateTitle: String,
        metricAgeSeconds: TimeInterval?,
        provenance: MetricProvenance
    ) -> String {
        var parts = ["AI Neural Gauge", stateTitle]
        if !title.isEmpty {
            parts.append(title)
        }
        if let metricAgeSeconds {
            let seconds = max(0, Int(metricAgeSeconds.rounded()))
            let unit = seconds == 1 ? "second" : "seconds"
            parts.append("last sampled \(seconds) \(unit) ago")
        } else {
            parts.append("sample age is unavailable")
        }
        parts.append(provenance.accessibilityDescription)
        return parts.joined(separator: ", ")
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

    private static func compactMetric(
        _ metric: MenuBarMetric,
        aiCPUPercent: Double?,
        aiMemoryBytes: Int64?
    ) -> String {
        switch metric {
        case .aiCPU:
            return cpu(aiCPUPercent)
        case .aiMemory:
            return memory(aiMemoryBytes)
        }
    }

    private static func cpu(_ value: Double?) -> String {
        guard let value, value.isFinite else { return "--" }
        return "\(Int(value.rounded()))%"
    }
}
