import Foundation

public enum AlertEvaluator {
    public static func evaluate(
        snapshot: DashboardSnapshot,
        now: Date,
        thresholds: AlertThresholds,
        state: inout AlertState
    ) -> GaugeAlert? {
        guard snapshot.isAvailable else {
            state = AlertState()
            return nil
        }

        let conditions = conditions(for: snapshot, thresholds: thresholds)
        for condition in conditions {
            updateState(condition, now: now, state: &state)
        }
        for condition in conditions {
            guard condition.isActive,
                  let beganAt = state.beganAt[condition.kind],
                  now.timeIntervalSince(beganAt) >= condition.sustainedSeconds
            else { continue }

            if let lastNotificationAt = state.lastNotificationAt[condition.kind],
               now.timeIntervalSince(lastNotificationAt) < thresholds.cooldownSeconds {
                continue
            }

            state.lastNotificationAt[condition.kind] = now
            return condition.alert
        }
        return nil
    }

    private static func conditions(
        for snapshot: DashboardSnapshot,
        thresholds: AlertThresholds
    ) -> [Condition] {
        [
            Condition(
                kind: .criticalMemoryPressure,
                isActive: thresholds.notifyCriticalMemoryPressure && snapshot.health.memoryPressure == .critical,
                sustainedSeconds: 0,
                alert: GaugeAlert(
                    kind: .criticalMemoryPressure,
                    title: "Critical memory pressure",
                    message: "macOS reports critical memory pressure. AI activity may be correlated with this condition."
                )
            ),
            Condition(
                kind: .seriousThermal,
                isActive: thresholds.notifySeriousThermal && (snapshot.health.thermalState == .serious || snapshot.health.thermalState == .critical),
                sustainedSeconds: 0,
                alert: GaugeAlert(
                    kind: .seriousThermal,
                    title: "Serious thermal condition",
                    message: "This Mac has a serious thermal condition. AI activity may be correlated with this condition."
                )
            ),
            Condition(
                kind: .aiCPU,
                isActive: snapshot.aiCPUPercent >= thresholds.aiCPUPercent,
                sustainedSeconds: thresholds.aiCPUSustainedSeconds,
                alert: GaugeAlert(
                    kind: .aiCPU,
                    title: "Sustained AI CPU use",
                    message: cpuMessage(snapshot: snapshot, threshold: thresholds.aiCPUPercent)
                )
            ),
            Condition(
                kind: .aiMemory,
                isActive: snapshot.aiMemoryBytes >= thresholds.aiMemoryBytes,
                sustainedSeconds: thresholds.aiMemorySustainedSeconds,
                alert: GaugeAlert(
                    kind: .aiMemory,
                    title: "Sustained AI memory use",
                    message: memoryMessage(snapshot: snapshot, thresholdBytes: thresholds.aiMemoryBytes)
                )
            )
        ]
    }

    private static func updateState(
        _ condition: Condition,
        now: Date,
        state: inout AlertState
    ) {
        guard condition.isActive else {
            state.beganAt.removeValue(forKey: condition.kind)
            state.lastNotificationAt.removeValue(forKey: condition.kind)
            return
        }

        let beganAt = state.beganAt[condition.kind] ?? now
        state.beganAt[condition.kind] = beganAt
    }

    private static func cpuMessage(snapshot: DashboardSnapshot, threshold: Double) -> String {
        let roundedThreshold = Int(threshold.rounded())
        if let application = snapshot.leadingAIApplicationName {
            return "\(application) is the leading detected AI application while AI CPU use has remained at or above \(roundedThreshold)%."
        }
        return "Detected AI CPU use has remained at or above \(roundedThreshold)%."
    }

    private static func memoryMessage(snapshot: DashboardSnapshot, thresholdBytes: Int64) -> String {
        let gigabytes = Double(thresholdBytes) / 1_000_000_000
        let formattedThreshold = String(format: "%.1f GB", gigabytes)
        if let application = snapshot.leadingAIApplicationName {
            return "\(application) is the leading detected AI application while AI memory use has remained at or above \(formattedThreshold)."
        }
        return "Detected AI memory use has remained at or above \(formattedThreshold)."
    }

    private struct Condition {
        let kind: GaugeAlertKind
        let isActive: Bool
        let sustainedSeconds: TimeInterval
        let alert: GaugeAlert
    }
}
