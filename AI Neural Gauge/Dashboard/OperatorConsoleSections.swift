import SwiftUI

struct ResponsiveOperatorLayout<Primary: View, Secondary: View>: View {
    let primary: Primary
    let secondary: Secondary

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 24) {
                primary.frame(minWidth: 430, maxWidth: .infinity, alignment: .topLeading)
                secondary.frame(width: 290, alignment: .topLeading)
            }
            VStack(alignment: .leading, spacing: 20) {
                primary
                secondary
            }
        }
    }
}

struct OperatorConsoleView: View {
    let presentation: DashboardPresentation
    let snapshot: DashboardSnapshot
    let lastRefresh: Date?
    let processSampleDetail: String
    @State private var appMemoryExpanded = false
    @State private var inactiveBackendsExpanded = false
    @State private var hardwareExpanded = false
    @State private var trendsExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            ResponsiveOperatorLayout(
                primary: ActiveWorkloadInstrument(
                    workload: presentation.primaryWorkload,
                    allocation: presentation.allocation
                ),
                secondary: allocationSection
            )
            recentActivitySection
            Divider()
            DisclosureGroup(isExpanded: $appMemoryExpanded) {
                ProcessGroupsView(
                    groups: presentation.appGroups,
                    processMetricAvailability: snapshot.processMetricAvailability
                )
                .padding(.top, 12)
            } label: {
                Label("App memory and processes", systemImage: "square.stack.3d.up")
            }
            .accessibilityIdentifier("dashboard.disclosure.appMemory")

            DisclosureGroup(isExpanded: $inactiveBackendsExpanded) {
                VStack(alignment: .leading, spacing: 12) {
                    if presentation.inactiveBackends.isEmpty {
                        Text("No inactive backend observations.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(Array(presentation.inactiveBackends.enumerated()), id: \.offset) { _, backend in
                        backendRow(backend)
                    }
                }
                .padding(.top, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .contain)
            } label: {
                Label("Inactive backends (\(presentation.inactiveBackends.count))", systemImage: "server.rack")
            }
            .accessibilityIdentifier("dashboard.disclosure.inactiveBackends")

            DisclosureGroup(isExpanded: $hardwareExpanded) {
                hardwareSection.padding(.top, 12)
            } label: {
                Label("Hardware detail", systemImage: "cpu")
            }
            .accessibilityIdentifier("dashboard.disclosure.hardware")

            DisclosureGroup(isExpanded: $trendsExpanded) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 270), spacing: 12)], spacing: 12) {
                    TrendChartView(title: "AI CPU — whole Mac", metric: .cpu, samples: snapshot.history, tint: .blue, provenance: .macOSSampled)
                    TrendChartView(title: "AI memory (GB)", metric: .memory, samples: snapshot.history, tint: .purple, provenance: .macOSSampled)
                }
                .padding(.top, 12)
            } label: {
                Label("Resource history", systemImage: "chart.xyaxis.line")
            }
            .accessibilityIdentifier("dashboard.disclosure.history")

            AdvancedDiagnosticsView(
                sourceAvailability: snapshot.sourceAvailability,
                diagnostics: snapshot.diagnostics,
                backendStates: snapshot.localBackendStates,
                activities: snapshot.activities,
                localAIActivityState: snapshot.localAIActivityState,
                aiActivityState: snapshot.aiActivityState,
                now: snapshot.timestamp
            )
        }
        .monospacedDigit()
    }

    private var allocationSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Headroom and allocation", systemImage: "gauge.with.dots.needle.33percent")
                .dashboardSemanticFont(.headline, fallbackPointSize: 13)
                .fixedSize(horizontal: false, vertical: true)
            allocationMetric(
                title: presentation.allocation.wholeMacCPULabel,
                value: processValue(GaugeFormatter.percent(presentation.allocation.wholeMacCPUPercent)),
                identifier: "dashboard.metric.AI CPU"
            )
            allocationMetric(
                title: presentation.allocation.aiMemoryLabel,
                value: processValue(GaugeFormatter.memory(presentation.allocation.aiMemoryBytes)),
                identifier: "dashboard.metric.AI memory"
            )
            Text(presentation.allocation.scopeDisclosure)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("dashboard.allocation.scope")
            Divider()
            allocationMetric(
                title: "Memory available",
                value: snapshot.isAvailable ? snapshot.health.availableMemoryBytes.map(GaugeFormatter.memory) ?? "Unavailable" : "Unavailable",
                identifier: "dashboard.metric.Memory available"
            )
            allocationMetric(
                title: "Swap used",
                value: snapshot.isAvailable ? snapshot.health.swapUsedBytes.map(GaugeFormatter.memory) ?? "Unavailable" : "Unavailable",
                identifier: "dashboard.metric.Swap"
            )
            Label(powerTitle, systemImage: snapshot.health.powerSource == .battery ? "battery.75percent" : "powerplug")
                .font(.callout)
            if snapshot.health.isLowPowerModeEnabled {
                Label("Low Power Mode enabled", systemImage: "leaf")
                    .font(.caption)
            }
            Text(processSampleDetail)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            ProvenanceBadge(provenance: .macOSSampled)
            if lastRefresh == nil {
                Label("Waiting for a sample", systemImage: "clock")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dashboard.allocation")
    }

    private func allocationMetric(title: String, value: String, identifier: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title).foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Text(value).font(.system(.body, design: .monospaced, weight: .medium))
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title), \(value), \(MetricProvenance.macOSSampled.accessibilityDescription)")
        .accessibilityIdentifier(identifier)
    }

    private func processValue(_ value: String) -> String {
        switch snapshot.processMetricAvailability {
        case .available: value
        case .stale: "\(value) · stale"
        case .unavailable: "Unavailable"
        }
    }

    private var powerTitle: String {
        guard snapshot.isAvailable else { return "Power unavailable" }
        return switch snapshot.health.powerSource {
        case .ac: "AC power"
        case .battery: snapshot.health.batteryChargePercent.map { "Battery \($0)%" } ?? "Battery"
        case .unknown: "Power unavailable"
        }
    }

    private var recentActivitySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Recent activity", systemImage: "clock.arrow.circlepath")
                .dashboardSemanticFont(.headline, fallbackPointSize: 13)
            if presentation.recentActivity.isEmpty {
                Label(LocalAIActivityUI.emptyTitle(snapshot.localAIActivityState), systemImage: "info.circle")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(Array(presentation.recentActivity.prefix(5).enumerated()), id: \.offset) { _, activity in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(activity.title).dashboardSemanticFont(.callout.weight(.medium), fallbackPointSize: 12)
                        if let detail = activity.detail {
                            Text(detail).dashboardSemanticFont(.callout, fallbackPointSize: 12).foregroundStyle(.secondary)
                        }
                        if let completionDisclosure = activity.completionDisclosure {
                            Text(completionDisclosure).dashboardSemanticFont(.caption, fallbackPointSize: 10).foregroundStyle(.secondary)
                        }
                        ProvenanceBadge(provenance: activity.provenance)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dashboard.recentActivity")
    }

    private func backendRow(_ backend: LocalBackendState) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Label(backend.backend.rawValue, systemImage: "server.rack")
                .font(.callout.weight(.medium))
            Text(OperationalStatusPresentation.backendDetail(backend))
                .foregroundStyle(.secondary)
            if backend.isStale {
                Label("Stale observation", systemImage: "clock.badge.exclamationmark")
            }
            if backend.failureMessage != nil {
                Label("Latest backend check failed", systemImage: "exclamationmark.triangle")
            }
            ProvenanceBadge(provenance: backend.provenance)
        }
        .font(.callout)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("dashboard.backend.\(backend.backend.rawValue)")
    }

    private var hardwareSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("CPU cores", systemImage: "cpu").font(.headline)
            Text("\(presentation.allocation.summedProcessCPULabel): \(processValue(GaugeFormatter.percent(presentation.allocation.summedProcessCPUPercent)))")
                .font(.callout)
            Text("100% equals one fully used CPU core.")
                .font(.caption).foregroundStyle(.secondary)
            if snapshot.coreUsage.isEmpty {
                Label("Per-core usage is unavailable.", systemImage: "questionmark.circle")
                    .foregroundStyle(.secondary)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 90), spacing: 8)], spacing: 8) {
                    ForEach(snapshot.coreUsage) { core in
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Core \(core.coreID + 1)").font(.caption)
                            Text(GaugeFormatter.percent(core.usagePercent))
                                .font(.system(.callout, design: .monospaced))
                            ProgressView(value: min(max(core.usagePercent, 0), 100), total: 100)
                        }
                    }
                }
            }
            Divider()
            Label("GPU telemetry", systemImage: "square.stack.3d.up").font(.headline)
            if snapshot.gpuTelemetry.status == .available {
                Text(GaugeFormatter.percent(snapshot.gpuTelemetry.deviceUtilizationPercent))
                    .font(.system(.body, design: .monospaced))
                Text(snapshot.gpuTelemetry.modelName ?? snapshot.gpuTelemetry.statusDetail)
                    .font(.caption).foregroundStyle(.secondary)
                if let memory = snapshot.gpuTelemetry.inUseMemoryBytes {
                    Text("\(GaugeFormatter.memory(memory)) in-use system memory").font(.caption)
                }
            } else {
                Label("Unavailable", systemImage: "questionmark.circle")
                Text(OperationalStatusPresentation.diagnosticDetail(.gpu))
                    .font(.caption).foregroundStyle(.secondary)
            }
            ProvenanceBadge(provenance: .macOSSampled)
        }
    }
}

struct ActiveWorkloadInstrument: View {
    let workload: PrimaryWorkloadPresentation
    // Aggregate allocation is intentionally not attributed to this individual workload.
    // Its measurements are rendered once in the adjacent allocation section.
    let allocation: AllocationPresentation

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 14) {
                Label(workload.sectionTitle, systemImage: symbol).dashboardSemanticFont(.headline, fallbackPointSize: 13)
                Text(workload.title)
                    .dashboardSemanticFont(.title2.weight(.semibold), fallbackPointSize: 17)
                    .fixedSize(horizontal: false, vertical: true)
                Label(stateTitle, systemImage: symbol)
                    .dashboardSemanticFont(.body.weight(.medium), fallbackPointSize: 13)
                    .foregroundStyle(workload.state == .running ? Color.accentColor : Color.secondary)
                if let statusDetail = workload.statusDetail {
                    Text(statusDetail).dashboardSemanticFont(.callout, fallbackPointSize: 12).foregroundStyle(.secondary)
                }
                if let operation = workload.operation, operation != stateTitle {
                    Text(operation).dashboardSemanticFont(.callout, fallbackPointSize: 12)
                }
                if let role = workload.role {
                    Text(role).dashboardSemanticFont(.callout, fallbackPointSize: 12).foregroundStyle(.secondary)
                }
                if let route = workload.route {
                    Label(route, systemImage: "arrow.triangle.branch").dashboardSemanticFont(.callout, fallbackPointSize: 12)
                }
                if let completionDisclosure = workload.completionDisclosure {
                    Text(completionDisclosure).dashboardSemanticFont(.caption, fallbackPointSize: 10).foregroundStyle(.secondary)
                }
                Divider()
                Text(workload.model ?? workload.modelQualification)
                    .dashboardSemanticFont(.callout, fallbackPointSize: 12)
                if workload.model != nil {
                    Text(workload.modelQualification).dashboardSemanticFont(.caption, fallbackPointSize: 10).foregroundStyle(.secondary)
                }
                ProvenanceBadge(provenance: workload.provenance)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
            .overlay(alignment: .leading) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(workload.state == .running ? Color.accentColor : Color.secondary)
                    .frame(width: 3)
                    .padding(.vertical, 16)
                    .accessibilityHidden(true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(summary)
            .accessibilityIdentifier(workload.state == .loadedIdle ? "dashboard.backend.\(workload.title)" : "dashboard.workloadSummary")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dashboard.activeWorkload")
    }

    private var stateTitle: String {
        workload.stateTitle
    }

    private var symbol: String {
        switch workload.state {
        case .running: "waveform"
        case .completed: "checkmark.circle"
        case .failed: "exclamationmark.triangle"
        case .interrupted: "pause.circle"
        case .reportingExpired: "clock.badge.exclamationmark"
        case .unknown: "questionmark.circle"
        case .loadedIdle: "pause.circle"
        case .unavailable, .unverified: "questionmark.circle"
        }
    }

    private var summary: String {
        [workload.sectionTitle, workload.title, stateTitle, workload.statusDetail,
         workload.operation == stateTitle ? nil : workload.operation,
         workload.role, workload.route, workload.completionDisclosure, workload.model, workload.modelQualification,
         workload.provenance.accessibilityDescription]
            .compactMap { $0 }.joined(separator: ", ")
    }
}
