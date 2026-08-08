import SwiftUI

struct AdvancedDiagnosticsView: View {
    let sourceAvailability: [String: SourceAvailability]
    let diagnostics: [SamplingDiagnostic]
    let backendStates: [LocalBackendState]
    let now: Date
    @State private var isExpanded = false

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            VStack(alignment: .leading, spacing: 12) {
                if sourceAvailability.isEmpty && diagnostics.isEmpty && backendStates.isEmpty {
                    Label("No source diagnostics are available yet.", systemImage: "ellipsis.circle")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(sourceAvailability.keys.sorted(), id: \.self) { source in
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
    }

    private var issueCount: Int {
        sourceAvailability.values.reduce(uniqueDiagnostics.count) { count, availability in
            if case .available = availability { return count }
            return count + 1
        }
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
            Image(systemName: sourceSymbol(availability))
                .foregroundStyle(sourceTint(availability))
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
                        Text(backendState.displayText(now: now))
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    if let message = availability.diagnosticMessage,
                       message != backendState.failureMessage {
                        Text(message)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } else if let message = availability.diagnosticMessage {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text("Available")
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
                Text(backendState.displayText(now: now))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(backendState.accessibilityDescription(now: now))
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
                Text(diagnostic.message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func sourceSymbol(_ availability: SourceAvailability) -> String {
        switch availability {
        case .available: "checkmark.circle.fill"
        case .permissionDenied: "lock.trianglebadge.exclamationmark"
        case .unsupported: "nosign"
        case .failed: "exclamationmark.triangle.fill"
        }
    }

    private func sourceTint(_ availability: SourceAvailability) -> Color {
        switch availability {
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
        case "browser": "Browser activity"
        case SamplingSource.processList.rawValue: "Process list"
        case SamplingSource.coreUsage.rawValue: "CPU cores"
        case SamplingSource.gpu.rawValue: "GPU telemetry"
        case SamplingSource.systemHealth.rawValue: "System health"
        case SamplingSource.workloads.rawValue: "AI workloads"
        default: source
        }
    }
}
