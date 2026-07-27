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
                compactMetric("AI CPU", value: snapshot.isAvailable ? GaugeFormatter.percent(snapshot.aiCPUPercent) : "--")
                compactMetric("AI memory", value: snapshot.isAvailable ? GaugeFormatter.memory(snapshot.aiMemoryBytes) : "--")
            }

            Divider()

            HStack(alignment: .top, spacing: 12) {
                compactDetail(
                    "Leading",
                    value: snapshot.leadingAIApplicationName ?? (snapshot.isAvailable ? "No AI app" : "--"),
                    symbol: "app.badge"
                )
                compactDetail("Mac", value: systemCondition, symbol: systemSymbol)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("menu.status")
    }

    private var explanation: String {
        if case .paused = state {
            return "Monitoring is paused. Showing the last collected sample."
        }
        return assessment.primaryExplanation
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
