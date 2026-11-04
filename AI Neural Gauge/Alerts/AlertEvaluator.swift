import Foundation

public enum AlertEvaluator {
    public static func evaluate(
        snapshot: DashboardSnapshot,
        now: Date,
        thresholds: AlertThresholds,
        suppressedKinds: Set<GaugeAlertKind> = [],
        state: inout AlertState
    ) -> GaugeAlert? {
        evaluateSnapshot(
            snapshot: snapshot,
            now: now,
            thresholds: thresholds,
            notificationsEnabled: true,
            suppressedKinds: suppressedKinds,
            state: &state
        ).notificationAlert
    }

    public static func evaluateSnapshot(
        snapshot: DashboardSnapshot,
        now: Date,
        thresholds: AlertThresholds,
        notificationsEnabled: Bool,
        suppressedKinds: Set<GaugeAlertKind> = [],
        state: inout AlertState
    ) -> AlertEvaluation {
        guard snapshot.isAvailable else {
            state = AlertState()
            return .none
        }

        let conditions = conditions(for: snapshot, thresholds: thresholds)
        for condition in conditions {
            updateState(condition, now: now, state: &state)
        }

        let maturedConditions = conditions.filter { condition in
            guard condition.isActive,
                  let beganAt = state.beganAt[condition.kind]
            else {
                return false
            }
            return now.timeIntervalSince(beganAt) >= condition.sustainedSeconds
        }
        let inlineAlert = maturedConditions
            .first { !suppressedKinds.contains($0.kind) }?
            .alert

        guard notificationsEnabled else {
            return AlertEvaluation(inlineAlert: inlineAlert, notificationAlert: nil)
        }

        for condition in maturedConditions where !suppressedKinds.contains(condition.kind) {
            if let lastNotificationAt = state.lastNotificationAt[condition.kind],
               now.timeIntervalSince(lastNotificationAt) < thresholds.cooldownSeconds {
                continue
            }

            state.lastNotificationAt[condition.kind] = now
            return AlertEvaluation(inlineAlert: inlineAlert, notificationAlert: condition.alert)
        }
        return AlertEvaluation(inlineAlert: inlineAlert, notificationAlert: nil)
    }

    private static func conditions(
        for snapshot: DashboardSnapshot,
        thresholds: AlertThresholds
    ) -> [Condition] {
        let processMetricsAreFresh = snapshot.processMetricAvailability.isFresh
        return [
            Condition(
                kind: .criticalMemoryPressure,
                isActive: thresholds.notifyCriticalMemoryPressure && snapshot.health.memoryPressure == .critical,
                sustainedSeconds: 0,
                alert: GaugeAlert(
                    kind: .criticalMemoryPressure,
                    severity: .critical,
                    title: "Critical memory pressure",
                    condition: "Estimated memory pressure is critical (less than 5% RAM available).",
                    correlationNote: correlationNote(for: snapshot, alertKind: .criticalMemoryPressure),
                    suggestedAction: "Close an unused model or memory-heavy app to reduce pressure and avoid further slowdown."
                )
            ),
            Condition(
                kind: .seriousThermal,
                isActive: thresholds.notifySeriousThermal && (snapshot.health.thermalState == .serious || snapshot.health.thermalState == .critical),
                sustainedSeconds: 0,
                alert: GaugeAlert(
                    kind: .seriousThermal,
                    severity: snapshot.health.thermalState == .critical ? .critical : .warning,
                    title: snapshot.health.thermalState == .critical ? "Critical thermal condition" : "Serious thermal condition",
                    condition: thermalCondition(for: snapshot.health.thermalState),
                    correlationNote: correlationNote(for: snapshot, alertKind: .seriousThermal),
                    suggestedAction: "Pause sustained workloads and let the Mac cool on a well-ventilated surface."
                )
            ),
            Condition(
                kind: .aiCPU,
                isActive: processMetricsAreFresh && snapshot.aiCPUPercent >= thresholds.aiCPUPercent,
                sustainedSeconds: thresholds.aiCPUSustainedSeconds,
                alert: GaugeAlert(
                    kind: .aiCPU,
                    severity: .warning,
                    title: "Sustained AI CPU use",
                    condition: cpuCondition(
                        threshold: thresholds.aiCPUPercent,
                        duration: thresholds.aiCPUSustainedSeconds
                    ),
                    correlationNote: correlationNote(for: snapshot, alertKind: .aiCPU),
                    suggestedAction: "Pause or reduce an AI workload if the Mac feels less responsive or battery drain is unexpected."
                )
            ),
            Condition(
                kind: .aiMemory,
                isActive: processMetricsAreFresh && snapshot.aiMemoryBytes >= thresholds.aiMemoryBytes,
                sustainedSeconds: thresholds.aiMemorySustainedSeconds,
                alert: GaugeAlert(
                    kind: .aiMemory,
                    severity: .warning,
                    title: "Sustained AI memory use",
                    condition: memoryCondition(
                        thresholdBytes: thresholds.aiMemoryBytes,
                        duration: thresholds.aiMemorySustainedSeconds
                    ),
                    correlationNote: correlationNote(for: snapshot, alertKind: .aiMemory),
                    suggestedAction: "Close an unused model or reduce workload size if memory pressure or swap is rising."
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

    private static func cpuCondition(threshold: Double, duration: TimeInterval) -> String {
        let roundedThreshold = Int(threshold.rounded())
        return "AI CPU remained above \(roundedThreshold)% for \(durationDescription(duration))."
    }

    private static func memoryCondition(thresholdBytes: Int64, duration: TimeInterval) -> String {
        let gigabytes = Double(thresholdBytes) / 1_000_000_000
        let formattedThreshold = String(format: "%.1f GB", gigabytes)
        return "AI memory remained above \(formattedThreshold) for \(durationDescription(duration))."
    }

    private static func correlationNote(
        for snapshot: DashboardSnapshot,
        alertKind: GaugeAlertKind
    ) -> String? {
        if snapshot.processMetricAvailability.isFresh,
           let application = snapshot.leadingAIApplicationName {
            return "\(application) was the leading detected AI application during this condition. This correlation does not establish cause."
        }
        if snapshot.localBackendStates.contains(where: {
            $0.status == .active && !$0.isStale
        }) {
            return "A local AI backend reported active inference during this condition. This correlation does not establish cause."
        }
        let hasFreshAIProcessEvidence = snapshot.processMetricAvailability.isFresh &&
            (snapshot.aiCPUPercent > 0 || snapshot.aiMemoryBytes > 0)
        guard alertKind == .aiCPU || alertKind == .aiMemory || hasFreshAIProcessEvidence else {
            return nil
        }
        return "Detected AI process activity was associated with this condition. This correlation does not establish cause."
    }

    private static func thermalCondition(for thermalState: ThermalState) -> String {
        thermalState == .critical
            ? "macOS reported a critical thermal state."
            : "macOS reported a serious thermal state."
    }

    private static func durationDescription(_ duration: TimeInterval) -> String {
        let seconds = Int(duration.rounded())
        if seconds.isMultiple(of: 60) {
            let minutes = seconds / 60
            return minutes == 1 ? "1 minute" : "\(minutes) minutes"
        }
        return seconds == 1 ? "1 second" : "\(seconds) seconds"
    }

    private struct Condition {
        let kind: GaugeAlertKind
        let isActive: Bool
        let sustainedSeconds: TimeInterval
        let alert: GaugeAlert
    }
}
