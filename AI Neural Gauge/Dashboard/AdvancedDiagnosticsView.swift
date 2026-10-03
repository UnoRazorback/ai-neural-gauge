import SwiftUI

enum AdvancedDiagnosticsIssueSummary {
    static func localAIActivityIsIssue(_ state: LocalAIActivitySourceState) -> Bool {
        switch state {
        case .unavailable:
            true
        case let .available(_, _, rejectedCount):
            rejectedCount > 0
        case .notConfigured, .disabled:
            false
        }
    }
}

struct AdvancedDiagnosticsView: View {
    let sourceAvailability: [String: SourceAvailability]
    let diagnostics: [SamplingDiagnostic]
    let backendStates: [LocalBackendState]
    let activities: [WorkloadActivity]
    let localAIActivityState: LocalAIActivitySourceState
    let aiActivityState: AIActivitySourceState
    let now: Date
    @State private var isExpanded: Bool

    init(
        sourceAvailability: [String: SourceAvailability],
        diagnostics: [SamplingDiagnostic],
        backendStates: [LocalBackendState],
        activities: [WorkloadActivity],
        localAIActivityState: LocalAIActivitySourceState,
        aiActivityState: AIActivitySourceState = .notConfigured,
        now: Date,
        expandedByDefault: Bool = false
    ) {
        self.sourceAvailability = sourceAvailability
        self.diagnostics = diagnostics
        self.backendStates = backendStates
        self.activities = activities
        self.localAIActivityState = localAIActivityState
        self.aiActivityState = aiActivityState
        self.now = now
        _isExpanded = State(initialValue: expandedByDefault)
    }

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            VStack(alignment: .leading, spacing: 12) {
                localAIActivitySection
                aiActivitySection
                if sourceAvailability.isEmpty && diagnostics.isEmpty && backendStates.isEmpty {
                    HStack(spacing: 6) {
                        Label(
                            OperationalStatusPresentation.noSupportedLocalBackend,
                            systemImage: "desktopcomputer"
                        )
                        ProvenanceBadge(provenance: .backendReported)
                    }
                    .foregroundStyle(.secondary)
                } else {
                    ForEach(sourceAvailability.keys.filter { $0 != "localAIActivity" && $0 != "aiActivity" }.sorted(), id: \.self) { source in
                        if let availability = sourceAvailability[source] {
                            sourceRow(
                                source,
                                availability: availability,
                                backendState: backendState(for: source)
                            )
                        }
                    }
                    ForEach(Array(unmatchedBackendStates.enumerated()), id: \.offset) { _, backendState in
                        backendStateRow(backendState)
                    }
                    ForEach(Array(uniqueDiagnostics.enumerated()), id: \.offset) { _, diagnostic in
                        diagnosticRow(diagnostic)
                    }
                }
            }
            .padding(.top, 12)
        } label: {
            HStack {
                Label("Advanced diagnostics", systemImage: "stethoscope")
                    .font(.headline)
                Spacer()
                Text(issueCount == 0 ? "No reported issues" : "\(issueCount) \(issueCount == 1 ? "issue" : "issues")")
                    .font(.caption)
                    .foregroundStyle(issueCount == 0 ? Color.secondary : Color.orange)
            }
        }
        .instrumentPanel()
        .accessibilityLabel("Advanced source and permission diagnostics, \(issueCount) reported issues")
        .accessibilityIdentifier("dashboard.advancedDiagnostics")
    }

    private var issueCount: Int {
        let sourceIssues = sourceAvailability.filter { $0.key != "localAIActivity" && $0.key != "aiActivity" }.reduce(uniqueDiagnostics.count) { count, entry in
            let (source, availability) = entry
            if isOptionalBackendSource(source) { return count }
            if case .available = availability { return count }
            return count + 1
        }
        let aiIssue: Bool = switch aiActivityState {
        case .unavailable: true
        case let .available(_, _, rejected): rejected > 0
        case .notConfigured, .disabled: false
        }
        return sourceIssues + (AdvancedDiagnosticsIssueSummary.localAIActivityIsIssue(localAIActivityState) ? 1 : 0) + (aiIssue ? 1 : 0)
    }

    private var appReportedActivities: [WorkloadActivity] {
        activities.filter { $0.kind == .localAIActivity && $0.provenance == .appReported }
    }

    private var aiActivitySection: some View {
        let roundtable = activities.filter { $0.kind == .aiActivity && $0.provenance == .appReported }
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text("AI Roundtable Activity").font(.callout.weight(.medium))
                    .accessibilityIdentifier("dashboard.aiActivity")
                ProvenanceBadge(provenance: .appReported)
            }
            Text(AIActivityUI.sourceTitle(aiActivityState)).font(.caption).foregroundStyle(.secondary)
            ForEach(roundtable.prefix(6)) { activity in LocalAIActivityRow(activity: activity) }
            Text("Per-app GPU and Neural Engine utilization is unavailable")
                .font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var displayedLocalAIActivities: [WorkloadActivity] {
        let active = appReportedActivities.filter(LocalAIActivityUI.isActive)
        let recent = appReportedActivities.filter { !LocalAIActivityUI.isActive($0) }
        return active + Array(recent.prefix(5))
    }

    private var localAIActivitySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text("Local AI Activity")
                        .font(.callout.weight(.medium))
                        .accessibilityIdentifier("dashboard.localAIActivity")
                    ProvenanceBadge(provenance: .appReported)
                }
                Text(LocalAIActivityUI.sourceTitle(localAIActivityState))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("diagnostics.localAIActivitySource")
            }

            if displayedLocalAIActivities.isEmpty, case .available = localAIActivityState {
                Text(LocalAIActivityUI.emptyTitle(localAIActivityState))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(displayedLocalAIActivities) { activity in
                    LocalAIActivityRow(activity: activity)
                }
            }

            Text("Neural Engine utilization is unavailable")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }

    private var uniqueDiagnostics: [SamplingDiagnostic] {
        let sourceMessages = Set(sourceAvailability.compactMap { source, availability in
            availability.diagnosticMessage.map { "\(source)|\($0)" }
        })
        var seen = Set<String>()
        return diagnostics.filter { diagnostic in
            let key = "\(diagnostic.source.rawValue)|\(diagnostic.message)"
            return !sourceMessages.contains(key) && seen.insert(key).inserted
        }
    }

    @ViewBuilder
    private func sourceRow(
        _ source: String,
        availability: SourceAvailability,
        backendState: LocalBackendState?
    ) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: sourceSymbol(source, availability: availability))
                .foregroundStyle(sourceTint(source, availability: availability))
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(sourceDisplayName(source))
                        .font(.callout.weight(.medium))
                    ProvenanceBadge(provenance: DiagnosticSource.provenance(forRawValue: source))
                }
                if let backendState {
                    HStack(spacing: 4) {
                        Text(availabilityTitle(availability))
                        Text("·")
                        Text(OperationalStatusPresentation.backendDetail(backendState))
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                } else {
                    Text(OperationalStatusPresentation.sourceDetail(source, availability: availability))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            if case .permissionDenied = availability {
                Button("Open Privacy & Security") {
                    PermissionSettingsLink.openPrivacyAndSecurity()
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func backendStateRow(_ backendState: LocalBackendState) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "desktopcomputer")
                .foregroundStyle(.secondary)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(backendState.backend.rawValue)
                        .font(.callout.weight(.medium))
                    ProvenanceBadge(provenance: backendState.provenance)
                }
                Text(OperationalStatusPresentation.backendDetail(backendState))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(OperationalStatusPresentation.backendAccessibilityDescription(backendState))
    }

    private func diagnosticRow(_ diagnostic: SamplingDiagnostic) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle")
                .foregroundStyle(.orange)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(sourceDisplayName(diagnostic.source.rawValue))
                        .font(.callout.weight(.medium))
                    ProvenanceBadge(provenance: DiagnosticSource.provenance(forRawValue: diagnostic.source.rawValue))
                }
                Text(OperationalStatusPresentation.diagnosticDetail(diagnostic.source))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func sourceSymbol(_ source: String, availability: SourceAvailability) -> String {
        if isOptionalBackendSource(source), availability != .available {
            return "circle.dashed"
        }
        return switch availability {
        case .available: "checkmark.circle.fill"
        case .permissionDenied: "lock.trianglebadge.exclamationmark"
        case .unsupported: "nosign"
        case .failed: "exclamationmark.triangle.fill"
        }
    }

    private func sourceTint(_ source: String, availability: SourceAvailability) -> Color {
        if isOptionalBackendSource(source) { return .secondary }
        return switch availability {
        case .available: .green
        case .permissionDenied, .failed: .orange
        case .unsupported: .secondary
        }
    }

    private func availabilityTitle(_ availability: SourceAvailability) -> String {
        switch availability {
        case .available: "Available"
        case .permissionDenied: "Permission denied"
        case .unsupported: "Unsupported"
        case .failed: "Unavailable"
        }
    }

    private func backendState(for source: String) -> LocalBackendState? {
        let backend: LocalBackendKind? = switch source {
        case "ollama": .ollama
        case "lmStudio": .lmStudio
        case "llamaCpp": .llamaCpp
        default: nil
        }
        return backend.flatMap { backend in
            backendStates.first { $0.backend == backend }
        }
    }

    private var unmatchedBackendStates: [LocalBackendState] {
        backendStates.filter { backendState in
            let source = switch backendState.backend {
            case .ollama: "ollama"
            case .lmStudio: "lmStudio"
            case .llamaCpp: "llamaCpp"
            }
            return sourceAvailability[source] == nil
        }
    }

    private func sourceDisplayName(_ source: String) -> String {
        switch source {
        case "claudeCode": "Claude Code sessions"
        case "codex": "Codex sessions"
        case "ollama": "Ollama"
        case "lmStudio": "LM Studio"
        case "llamaCpp": "llama.cpp"
        case "browser": "Browser activity"
        case SamplingSource.processList.rawValue: "Process list"
        case SamplingSource.coreUsage.rawValue: "CPU cores"
        case SamplingSource.gpu.rawValue: "GPU telemetry"
        case SamplingSource.systemHealth.rawValue: "System health"
        case SamplingSource.workloads.rawValue: "AI workloads"
        default: source
        }
    }

    private func isOptionalBackendSource(_ source: String) -> Bool {
        source == "ollama" || source == "lmStudio" || source == "llamaCpp"
    }
}

enum LocalAIActivityUI {
    static func sourceTitle(_ state: LocalAIActivitySourceState) -> String {
        switch state {
        case .notConfigured:
            "Activity source not configured"
        case .disabled:
            "Activity sharing disabled"
        case .unavailable:
            "Activity sharing unavailable"
        case let .available(activeCount, recentCount, _):
            "Available · \(activeCount) active · \(recentCount) recent"
        }
    }

    static func emptyTitle(_ state: LocalAIActivitySourceState) -> String {
        switch state {
        case .notConfigured:
            "Activity source not configured"
        case .disabled:
            "Activity sharing disabled"
        case .unavailable:
            "Activity sharing unavailable"
        case .available:
            "No recent app report"
        }
    }

    static func isActive(_ activity: WorkloadActivity) -> Bool {
        activity.detailNote?.split(separator: "·").map { $0.trimmingCharacters(in: .whitespaces) }
            .contains("Active") == true
    }

    static func accessibilityLabel(_ activity: WorkloadActivity) -> String {
        [activity.title, activity.detailNote, activity.provenance.title]
            .compactMap { $0 }
            .flatMap { $0.components(separatedBy: " · ") }
            .joined(separator: ", ")
    }
}

enum AIActivityUI {
    static func sourceTitle(_ state: AIActivitySourceState) -> String {
        switch state {
        case .notConfigured: "Roundtable activity source not configured"
        case .disabled: "Roundtable activity sharing disabled"
        case .unavailable: "Roundtable activity sharing unavailable"
        case let .available(active, recent, rejected):
            "Available · \(active) active · \(recent) recent · \(rejected) rejected"
        }
    }
}

struct LocalAIActivityRow: View {
    let activity: WorkloadActivity

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(activity.title)
                .font(.callout.weight(.medium))
            if let detail = activity.detailNote {
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(LocalAIActivityUI.accessibilityLabel(activity))
    }
}
