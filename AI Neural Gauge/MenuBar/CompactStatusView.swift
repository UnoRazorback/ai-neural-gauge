import SwiftUI

struct CompactStatusView: View {
    let state: GaugePresentationState
    let assessment: HealthAssessment
    let snapshot: DashboardSnapshot
    let lastRefresh: Date?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Label(state.displayTitle, systemImage: state.systemImage)
                    .font(.system(.title3, design: .rounded, weight: .semibold))
                    .foregroundStyle(state.tint)
                Spacer()
                if let lastRefresh {
                    Text(lastRefresh, style: .relative)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Last refreshed")
                }
            }

            Text(explanation)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 12) {
                compactMetric("AI CPU", value: processMetricValue(GaugeFormatter.percent(snapshot.aiCPUPercent)))
                compactMetric("AI memory", value: processMetricValue(GaugeFormatter.memory(snapshot.aiMemoryBytes)))
            }

            if case .stale = snapshot.processMetricAvailability {
                Label("Metrics are from the last usable process sample.", systemImage: "clock.badge.exclamationmark")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }

            Divider()

            HStack(alignment: .top, spacing: 12) {
                compactDetail(
                    "Leading",
                    value: leadingApplication,
                    symbol: "app.badge"
                )
                compactDetail("Mac", value: systemCondition, symbol: systemSymbol)
            }


            localAIActivitySummary
            roundtableActivitySummary

            backendStateRow
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("menu.status")
    }

    private var explanation: String {
        if case .paused = state {
            return OperationalStatusPresentation.pausedMonitoring
        }
        if case .unavailable = snapshot.processMetricAvailability {
            return OperationalStatusPresentation.unavailableProcessMetrics
        }
        return assessment.primaryExplanation
    }

    private func processMetricValue(_ value: String) -> String {
        snapshot.processMetricAvailability.hasDisplayableMetrics ? value : "--"
    }

    private var leadingApplication: String {
        switch snapshot.processMetricAvailability {
        case .available:
            snapshot.leadingAIApplicationName ?? "No AI app"
        case .stale:
            snapshot.leadingAIApplicationName ?? "No AI app in last sample"
        case .unavailable:
            "Unavailable"
        }
    }

    private var systemCondition: String {
        guard snapshot.isAvailable else { return "Unavailable" }
        var parts = [powerText, snapshot.health.thermalState.displayTitle]
        if snapshot.health.isLowPowerModeEnabled { parts.append("Low Power") }
        return parts.joined(separator: " · ")
    }

    private var powerText: String {
        switch snapshot.health.powerSource {
        case .ac: "AC power"
        case .battery:
            if let charge = snapshot.health.batteryChargePercent { "Battery \(charge)%" } else { "Battery" }
        case .unknown: "Power unknown"
        }
    }

    private var systemSymbol: String {
        switch snapshot.health.thermalState {
        case .serious, .critical: "thermometer.high"
        case .fair: "thermometer.medium"
        case .nominal: snapshot.health.powerSource == .battery ? "battery.75percent" : "powerplug"
        case .unavailable: "questionmark.circle"
        }
    }

    @ViewBuilder
    private var backendStateRow: some View {
        if let backendState = snapshot.localBackendStates.first(where: { $0.status != .disconnected }) {
            HStack(alignment: .top, spacing: 7) {
                Image(systemName: "desktopcomputer")
                    .foregroundStyle(.secondary)
                    .frame(width: 14)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(backendState.backend.rawValue)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        ProvenanceBadge(provenance: backendState.provenance)
                    }
                    Text(OperationalStatusPresentation.backendDetail(backendState))
                        .font(.callout.weight(.medium))
                        .lineLimit(2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(OperationalStatusPresentation.backendAccessibilityDescription(backendState))
            .accessibilityIdentifier("menu.backendState")
        } else if !snapshot.localBackendStates.isEmpty,
                  snapshot.localBackendStates.allSatisfy({ $0.status == .disconnected }) {
            backendEmptyState
        } else if snapshot.localBackendStates.isEmpty {
            backendEmptyState
        }
    }

    private var backendEmptyState: some View {
        HStack(alignment: .top, spacing: 6) {
            Label(OperationalStatusPresentation.noSupportedLocalBackend, systemImage: "desktopcomputer")
                .font(.callout)
                .foregroundStyle(.secondary)
            ProvenanceBadge(provenance: .backendReported)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("menu.backendState")
    }

    private var appReportedActivities: [WorkloadActivity] {
        snapshot.activities.filter { $0.kind == .localAIActivity && $0.provenance == .appReported }
    }

    private var boundedRoundtableActivities: [WorkloadActivity] {
        let records = snapshot.activities.filter { $0.kind == .aiActivity && $0.provenance == .appReported }
        let active = records.first(where: LocalAIActivityUI.isActive)
        let recent = records.first { !LocalAIActivityUI.isActive($0) }
        return [active, recent].compactMap { $0 }
    }

    private var roundtableActivitySummary: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text("AI Roundtable").font(.caption).foregroundStyle(.secondary)
                    .accessibilityIdentifier("menu.aiActivity")
                ProvenanceBadge(provenance: .appReported)
            }
            Text(AIActivityUI.sourceTitle(snapshot.aiActivityState)).font(.caption).foregroundStyle(.secondary)
            ForEach(boundedRoundtableActivities) { activity in LocalAIActivityRow(activity: activity) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }

    private var boundedLocalAIActivity: WorkloadActivity? {
        appReportedActivities.first(where: LocalAIActivityUI.isActive) ?? appReportedActivities.first
    }

    private var localAIActivitySummary: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text("Local AI Activity")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("menu.localAIActivity")
                ProvenanceBadge(provenance: .appReported)
            }
            Text(LocalAIActivityUI.sourceTitle(snapshot.localAIActivityState))
                .font(.caption)
                .foregroundStyle(.secondary)
            if let activity = boundedLocalAIActivity {
                LocalAIActivityRow(activity: activity)
            } else if case .available = snapshot.localAIActivityState {
                Text(LocalAIActivityUI.emptyTitle(snapshot.localAIActivityState))
                    .font(.callout.weight(.medium))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }

    private func compactMetric(_ title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title.uppercased())
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(.title3, design: .monospaced, weight: .medium))
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func compactDetail(_ title: String, value: String, symbol: String) -> some View {
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: symbol)
                .foregroundStyle(.secondary)
                .frame(width: 14)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(.callout.weight(.medium))
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct AlertActionsView: View {
    let alert: GaugeAlert
    let mute: () -> Void
    let adjustSettings: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Label(alert.title, systemImage: alert.severity == .critical ? "exclamationmark.octagon.fill" : "exclamationmark.triangle.fill")
                .font(.headline)
                .foregroundStyle(alert.severity == .critical ? Color.red : Color.orange)

            Text(alert.condition)
                .font(.callout.weight(.medium))
            if let correlationNote = alert.correlationNote {
                Text(correlationNote)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(alert.suggestedAction)
                .font(.callout)

            HStack {
                Button("Adjust Settings", action: adjustSettings)
                    .accessibilityIdentifier("alert.adjustSettings")
                Button("Mute for 1 hour", action: mute)
                    .accessibilityIdentifier("alert.muteOneHour")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .instrumentPanel()
        .accessibilityElement(children: .contain)
    }
}

@available(macOS 14.0, *)
struct ModernAlertActionsView: View {
    let alert: GaugeAlert
    let mute: () -> Void
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        AlertActionsView(
            alert: alert,
            mute: mute,
            adjustSettings: { SettingsWindowController.open(using: openSettings) }
        )
    }
}
