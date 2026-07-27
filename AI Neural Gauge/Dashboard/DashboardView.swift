import SwiftUI

struct DashboardView: View {
    @ObservedObject var model: AppModel
    @ObservedObject private var monitoringService: MonitoringService

    init(model: AppModel) {
        self.model = model
        _monitoringService = ObservedObject(wrappedValue: model.monitoringService)
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 24) {
                HealthSummaryView(
                    state: model.presentationState,
                    assessment: monitoringService.assessment,
                    lastRefresh: monitoringService.lastRefresh
                )

                metricGrid
                attributionSection
                trendSection
                ProcessGroupsView(groups: snapshot.groups)
                hardwareSection
                AdvancedDiagnosticsView(
                    sourceAvailability: snapshot.sourceAvailability,
                    diagnostics: snapshot.diagnostics
                )
            }
            .padding(24)
        }
        .background(
            LinearGradient(
                colors: [Color.blue.opacity(0.045), Color.purple.opacity(0.025), Color.clear],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .frame(minWidth: 520, minHeight: 600)
        .navigationTitle("AI Neural Gauge")
    }

    private var snapshot: DashboardSnapshot { monitoringService.latestSnapshot }

    private var metricGrid: some View {
        VStack(alignment: .leading, spacing: 12) {
            DashboardSectionHeading(title: "Current impact", detail: snapshot.isAvailable ? "Live system sample" : "Waiting for a valid sample")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 145), spacing: 12)], spacing: 12) {
                MetricCard(
                    "AI CPU",
                    value: snapshot.isAvailable ? GaugeFormatter.percent(snapshot.aiCPUPercent) : "--",
                    detail: "of the whole Mac",
                    systemImage: "cpu",
                    tint: .blue
                )
                MetricCard(
                    "AI memory",
                    value: snapshot.isAvailable ? GaugeFormatter.memory(snapshot.aiMemoryBytes) : "--",
                    detail: "\(snapshot.summary.processCount) classified processes",
                    systemImage: "memorychip",
                    tint: .purple
                )
                MetricCard(
                    "Memory pressure",
                    value: memoryPressureTitle,
                    detail: memoryDetail,
                    systemImage: "gauge.with.dots.needle.33percent",
                    tint: memoryPressureTint
                )
                MetricCard(
                    "Power",
                    value: powerTitle,
                    detail: snapshot.health.isLowPowerModeEnabled ? "Low Power Mode enabled" : nil,
                    systemImage: snapshot.health.powerSource == .battery ? "battery.75percent" : "powerplug",
                    tint: snapshot.health.powerSource == .battery ? .orange : .green
                )
                MetricCard(
                    "Thermal",
                    value: snapshot.isAvailable ? snapshot.health.thermalState.displayTitle : "--",
                    detail: thermalDetail,
                    systemImage: "thermometer.medium",
                    tint: thermalTint
                )
            }
        }
    }

    private var attributionSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            DashboardSectionHeading(title: "What is active")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), spacing: 12)], spacing: 12) {
                attributionPanel(
                    title: "Leading AI application",
                    value: snapshot.leadingAIApplicationName ?? (snapshot.isAvailable ? "No AI application detected" : "Unavailable"),
                    detail: snapshot.groups.first.map {
                        "\(GaugeFormatter.percent($0.totalCPUPercent)) CPU · \(GaugeFormatter.memory($0.totalMemoryBytes)) memory"
                    },
                    symbol: "app.badge.fill"
                )
                attributionPanel(
                    title: "Active workload",
                    value: snapshot.activities.first?.nameDisplay ?? (snapshot.isAvailable ? "No active workload detected" : "Unavailable"),
                    detail: snapshot.activities.first.map { $0.detailDisplay(now: snapshot.timestamp) },
                    symbol: snapshot.activities.first?.route == .local ? "desktopcomputer" : "cloud"
                )
            }
        }
    }

    private var trendSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            DashboardSectionHeading(title: "Resource pulse", detail: "Timestamp-based session history")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 270), spacing: 12)], spacing: 12) {
                TrendChartView(title: "AI CPU", metric: .cpu, samples: snapshot.history, tint: .blue)
                TrendChartView(title: "AI memory (GB)", metric: .memory, samples: snapshot.history, tint: .purple)
            }
        }
    }

    private var hardwareSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            DashboardSectionHeading(title: "Hardware detail")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 280), spacing: 12)], spacing: 12) {
                VStack(alignment: .leading, spacing: 12) {
                    Label("CPU cores", systemImage: "cpu")
                        .font(.headline)
                    if snapshot.coreUsage.isEmpty {
                        Text("Per-core usage is unavailable.")
                            .foregroundStyle(.secondary)
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), spacing: 8)], spacing: 8) {
                            ForEach(snapshot.coreUsage) { core in
                                VStack(alignment: .leading, spacing: 5) {
                                    Text("Core \(core.coreID + 1)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Text(GaugeFormatter.percent(core.usagePercent))
                                        .font(.system(.callout, design: .monospaced, weight: .medium))
                                        .monospacedDigit()
                                    ProgressView(value: min(max(core.usagePercent, 0), 100), total: 100)
                                        .tint(.blue)
                                }
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .instrumentPanel()

                gpuPanel
            }
        }
    }

    private var gpuPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("GPU telemetry", systemImage: "square.stack.3d.up")
                .font(.headline)
            if snapshot.gpuTelemetry.status == .available {
                Text(GaugeFormatter.percent(snapshot.gpuTelemetry.deviceUtilizationPercent))
                    .font(.system(.title2, design: .monospaced, weight: .semibold))
                    .monospacedDigit()
                Text(snapshot.gpuTelemetry.modelName ?? snapshot.gpuTelemetry.statusDetail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let memory = snapshot.gpuTelemetry.inUseMemoryBytes {
                    Text("\(GaugeFormatter.memory(memory)) in-use system memory")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else {
                Text("Unavailable")
                    .font(.title3.weight(.semibold))
                Text(snapshot.gpuTelemetry.statusDetail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 90, alignment: .topLeading)
        .instrumentPanel()
    }

    private func attributionPanel(title: String, value: String, detail: String?, symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Label(title, systemImage: symbol)
                .font(.callout)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(.title3, design: .rounded, weight: .semibold))
                .lineLimit(2)
            if let detail, !detail.isEmpty {
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 80, alignment: .topLeading)
        .instrumentPanel()
        .accessibilityElement(children: .combine)
    }

    private var memoryPressureTitle: String {
        guard snapshot.isAvailable else { return "--" }
        return switch snapshot.health.memoryPressure {
        case .normal: "Normal"
        case .warning: "Elevated"
        case .critical: "Critical"
        case .unavailable: "Unavailable"
        }
    }

    private var memoryPressureTint: Color {
        switch snapshot.health.memoryPressure {
        case .normal: .green
        case .warning: .orange
        case .critical: .red
        case .unavailable: .secondary
        }
    }

    private var memoryDetail: String? {
        var parts: [String] = []
        if let available = snapshot.health.availableMemoryBytes {
            parts.append("\(GaugeFormatter.memory(available)) available")
        }
        if let swap = snapshot.health.swapUsedBytes {
            parts.append("\(GaugeFormatter.memory(swap)) swap")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private var powerTitle: String {
        guard snapshot.isAvailable else { return "--" }
        return switch snapshot.health.powerSource {
        case .ac: "AC power"
        case .battery:
            if let charge = snapshot.health.batteryChargePercent { "Battery \(charge)%" } else { "Battery" }
        case .unknown: "Unknown"
        }
    }

    private var thermalDetail: String? {
        guard snapshot.health.thermalState != .unavailable else { return nil }
        return switch snapshot.health.thermalState {
        case .nominal: "No thermal warning"
        case .fair: "Mac is warmer than usual"
        case .serious, .critical: "Reduce sustained workload"
        case .unavailable: nil
        }
    }

    private var thermalTint: Color {
        switch snapshot.health.thermalState {
        case .nominal: .green
        case .fair: .orange
        case .serious, .critical: .red
        case .unavailable: .secondary
        }
    }
}
