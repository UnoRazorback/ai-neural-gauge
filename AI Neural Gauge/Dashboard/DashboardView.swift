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

                if let alert = model.lastAlert {
                    alertActions(for: alert)
                }

                metricGrid
                attributionSection
                backendStatesSection
                trendSection
                ProcessGroupsView(
                    groups: snapshot.groups,
                    processMetricAvailability: snapshot.processMetricAvailability
                )
                hardwareSection
                AdvancedDiagnosticsView(
                    sourceAvailability: snapshot.sourceAvailability,
                    diagnostics: snapshot.diagnostics,
                    backendStates: snapshot.localBackendStates,
                    activities: snapshot.activities,
                    localAIActivityState: snapshot.localAIActivityState,
                    now: snapshot.timestamp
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

    @ViewBuilder
    private func alertActions(for alert: GaugeAlert) -> some View {
        if #available(macOS 14.0, *) {
            ModernAlertActionsView(
                alert: alert,
                mute: { model.muteAlert(alert.kind, until: Date().addingTimeInterval(3_600)) }
            )
        } else {
            AlertActionsView(
                alert: alert,
                mute: { model.muteAlert(alert.kind, until: Date().addingTimeInterval(3_600)) },
                adjustSettings: { SettingsWindowController.open() }
            )
        }
    }

    private var metricGrid: some View {
        VStack(alignment: .leading, spacing: 12) {
            DashboardSectionHeading(title: "Current impact", detail: processSampleDetail)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 145), spacing: 12)], spacing: 12) {
                MetricCard(
                    "AI CPU",
                    value: processMetricValue(GaugeFormatter.percent(snapshot.aiCPUPercent)),
                    detail: processMetricDetail("of the whole Mac"),
                    systemImage: "cpu",
                    tint: .blue,
                    provenance: .macOSSampled
                )
                MetricCard(
                    "AI memory",
                    value: processMetricValue(GaugeFormatter.memory(snapshot.aiMemoryBytes)),
                    detail: processMetricDetail("\(snapshot.summary.processCount) classified processes"),
                    systemImage: "memorychip",
                    tint: .purple,
                    provenance: .macOSSampled
                )
                MetricCard(
                    "Memory pressure",
                    value: memoryPressureTitle,
                    detail: memoryDetail,
                    systemImage: "gauge.with.dots.needle.33percent",
                    tint: memoryPressureTint,
                    provenance: .macOSSampled
                )
                MetricCard(
                    "Power",
                    value: powerTitle,
                    detail: snapshot.health.isLowPowerModeEnabled ? "Low Power Mode enabled" : nil,
                    systemImage: snapshot.health.powerSource == .battery ? "battery.75percent" : "powerplug",
                    tint: snapshot.health.powerSource == .battery ? .orange : .green,
                    provenance: .macOSSampled
                )
                MetricCard(
                    "Thermal",
                    value: snapshot.isAvailable ? snapshot.health.thermalState.displayTitle : "--",
                    detail: thermalDetail,
                    systemImage: "thermometer.medium",
                    tint: thermalTint,
                    provenance: .macOSSampled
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
                    value: leadingApplication,
                    detail: leadingApplicationDetail,
                    symbol: "app.badge.fill",
                    provenance: .estimated
                )
                attributionPanel(
                    title: "Active workload",
                    value: activeWorkload?.nameDisplay ?? (snapshot.isAvailable ? "No active workload detected" : "Unavailable"),
                    detail: activeWorkload.map { $0.detailDisplay(now: snapshot.timestamp) },
                    symbol: activeWorkload?.route == .local ? "desktopcomputer" : "cloud",
                    provenance: activeWorkloadProvenance
                )
            }
        }
    }

    private var backendStatesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            DashboardSectionHeading(
                title: "Local AI backends",
                detail: "Loopback status reported by each backend"
            )
            if hasNoSupportedLocalBackend {
                HStack(alignment: .top, spacing: 8) {
                    Text(OperationalStatusPresentation.noSupportedLocalBackend)
                        .foregroundStyle(.secondary)
                    Spacer()
                    ProvenanceBadge(provenance: .backendReported)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .instrumentPanel()
                .accessibilityElement(children: .combine)
            } else {
                ForEach(Array(snapshot.localBackendStates.enumerated()), id: \.offset) { _, backendState in
                    VStack(alignment: .leading, spacing: 7) {
                        HStack(spacing: 6) {
                            Label(backendState.backend.rawValue, systemImage: "desktopcomputer")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                            ProvenanceBadge(provenance: backendState.provenance)
                        }
                        Text(OperationalStatusPresentation.backendDetail(backendState))
                            .font(.system(.title3, design: .rounded, weight: .semibold))
                            .lineLimit(2)
                    }
                    .frame(maxWidth: .infinity, minHeight: 72, alignment: .topLeading)
                    .instrumentPanel()
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(OperationalStatusPresentation.backendAccessibilityDescription(backendState))
                    .accessibilityIdentifier("dashboard.backend.\(backendState.backend.rawValue)")
                }
            }
        }
    }

    private var trendSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            DashboardSectionHeading(title: "Resource pulse", detail: "Timestamp-based session history")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 270), spacing: 12)], spacing: 12) {
                TrendChartView(
                    title: "AI CPU",
                    metric: .cpu,
                    samples: snapshot.history,
                    tint: .blue,
                    provenance: .macOSSampled
                )
                TrendChartView(
                    title: "AI memory (GB)",
                    metric: .memory,
                    samples: snapshot.history,
                    tint: .purple,
                    provenance: .macOSSampled
                )
            }
        }
    }

    private var hardwareSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            DashboardSectionHeading(title: "Hardware detail")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 280), spacing: 12)], spacing: 12) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Label("CPU cores", systemImage: "cpu")
                            .font(.headline)
                        ProvenanceBadge(provenance: .macOSSampled)
                    }
                    Text("AI process CPU sum: \(processMetricValue(GaugeFormatter.percent(snapshot.aiSummedCPUPercent)))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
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
            HStack {
                Label("GPU telemetry", systemImage: "square.stack.3d.up")
                    .font(.headline)
                ProvenanceBadge(provenance: .macOSSampled)
            }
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
                Text(OperationalStatusPresentation.diagnosticDetail(.gpu))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 90, alignment: .topLeading)
        .instrumentPanel()
    }

    private func attributionPanel(
        title: String,
        value: String,
        detail: String?,
        symbol: String,
        provenance: MetricProvenance
    ) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 6) {
                Label(title, systemImage: symbol)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                ProvenanceBadge(provenance: provenance)
            }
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
        .accessibilityLabel("\(title), \(value), \(provenance.accessibilityDescription)\(detail.map { ", \($0)" } ?? "")")
    }

    private var activeWorkload: WorkloadActivity? {
        DashboardActiveWorkloadSelection.select(from: snapshot.activities)
    }

    private var activeWorkloadProvenance: MetricProvenance {
        activeWorkload?.kind.provenance ?? .estimated
    }

    private var processSampleDetail: String {
        switch snapshot.processMetricAvailability {
        case .available, .stale, .unavailable:
            OperationalStatusPresentation.processMetricsDetail(snapshot.processMetricAvailability)
        }
    }

    private func processMetricValue(_ value: String) -> String {
        snapshot.processMetricAvailability.hasDisplayableMetrics ? value : "--"
    }

    private func processMetricDetail(_ detail: String) -> String {
        switch snapshot.processMetricAvailability {
        case .available: detail
        case .stale: "\(detail) · stale"
        case .unavailable: OperationalStatusPresentation.unavailableProcessMetrics
        }
    }

    private var leadingApplication: String {
        switch snapshot.processMetricAvailability {
        case .available:
            snapshot.leadingAIApplicationName ?? "No AI application detected"
        case .stale:
            snapshot.leadingAIApplicationName ?? "No AI application in last sample"
        case .unavailable:
            OperationalStatusPresentation.unavailableProcessMetrics
        }
    }

    private var leadingApplicationDetail: String? {
        let metrics = snapshot.groups.first.map {
            "\(GaugeFormatter.percent($0.totalCPUPercent)) summed CPU · \(GaugeFormatter.memory($0.totalMemoryBytes)) memory"
        }
        if case .stale = snapshot.processMetricAvailability {
            return ["Last usable sample", metrics].compactMap { $0 }.joined(separator: " · ")
        }
        return metrics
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

    private var hasNoSupportedLocalBackend: Bool {
        OperationalStatusPresentation.hasNoSupportedLocalBackend(snapshot.localBackendStates)
    }
}

enum DashboardActiveWorkloadSelection {
    static func select(from activities: [WorkloadActivity]) -> WorkloadActivity? {
        activities.first { activity in
            switch activity.kind {
            case .ollama, .lmStudio, .llamaCpp:
                false
            case .localAIActivity:
                LocalAIActivityUI.isActive(activity)
            default:
                true
            }
        }
    }
}
