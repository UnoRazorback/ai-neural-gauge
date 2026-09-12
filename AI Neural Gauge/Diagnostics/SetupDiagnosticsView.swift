import SwiftUI

enum SetupDiagnosticSeverity: Equatable, Sendable {
    case ready
    case neutral
    case attention

    var tint: Color {
        switch self {
        case .ready, .neutral: .secondary
        case .attention: .orange
        }
    }
}

struct SetupDiagnosticItem: Equatable, Sendable {
    let name: String
    let status: String
    let detail: String
    let severity: SetupDiagnosticSeverity
    let symbolName: String

    var accessibilityValue: String {
        "\(status). \(detail)"
    }

    static func core(_ diagnostic: CoreMonitoringDiagnostic) -> SetupDiagnosticItem {
        switch diagnostic {
        case .available:
            SetupDiagnosticItem(
                name: "Core monitoring",
                status: "Available",
                detail: "Core monitoring has a current local macOS sample.",
                severity: .ready,
                symbolName: "checkmark.circle"
            )
        case .stale:
            SetupDiagnosticItem(
                name: "Core monitoring",
                status: "Stale",
                detail: "Core monitoring is showing the last available local sample.",
                severity: .attention,
                symbolName: "clock.badge.exclamationmark"
            )
        case .paused:
            SetupDiagnosticItem(
                name: "Core monitoring",
                status: "Paused",
                detail: OperationalStatusPresentation.pausedMonitoring,
                severity: .attention,
                symbolName: "pause.circle"
            )
        case .unavailable:
            SetupDiagnosticItem(
                name: "Core monitoring",
                status: "Unavailable",
                detail: OperationalStatusPresentation.unavailableProcessMetrics,
                severity: .attention,
                symbolName: "xmark.circle"
            )
        }
    }

    static func backend(
        _ backend: LocalBackendKind,
        diagnostic: BackendDiagnostic
    ) -> SetupDiagnosticItem {
        let detail: String
        switch diagnostic.state {
        case .active:
            detail = "\(backend.rawValue) reports current inference activity."
        case .loaded:
            detail = OperationalStatusPresentation.loadedModelActivity
        case .idle:
            detail = "\(backend.rawValue) is available and reports no active work."
        case .activityUnavailable:
            detail = "\(backend.rawValue) is available; activity cannot be confirmed."
        case .disconnected:
            detail = backendFailureDetail(backend, failure: diagnostic.failure)
        }

        let isReachable = diagnostic.state != .disconnected
        return SetupDiagnosticItem(
            name: backend.rawValue,
            status: diagnostic.title,
            detail: detail,
            severity: isReachable ? .ready : .neutral,
            symbolName: isReachable ? "checkmark.circle" : "circle.dashed"
        )
    }

    static func backend(
        _ backend: LocalBackendKind,
        diagnostic failure: BackendFailureCategory
    ) -> SetupDiagnosticItem {
        SetupDiagnosticItem(
            name: backend.rawValue,
            status: failureTitle(failure),
            detail: backendFailureDetail(backend, failure: failure),
            severity: .neutral,
            symbolName: "circle.dashed"
        )
    }

    static func notifications(
        _ diagnostic: SetupNotificationDiagnostic
    ) -> SetupDiagnosticItem {
        switch diagnostic {
        case .notRequested:
            SetupDiagnosticItem(
                name: "Notifications",
                status: "Not requested",
                detail: "Notifications have not been requested. They are optional.",
                severity: .neutral,
                symbolName: "circle.dashed"
            )
        case .blocked:
            SetupDiagnosticItem(
                name: "Notifications",
                status: "Blocked",
                detail: "Notifications are blocked in System Settings. Core monitoring still works.",
                severity: .neutral,
                symbolName: "bell.slash"
            )
        case .availableDisabled:
            SetupDiagnosticItem(
                name: "Notifications",
                status: "Off",
                detail: "Notifications are available and turned off.",
                severity: .neutral,
                symbolName: "bell.slash"
            )
        case .enabled:
            SetupDiagnosticItem(
                name: "Notifications",
                status: "Enabled",
                detail: "Notifications are enabled.",
                severity: .ready,
                symbolName: "checkmark.circle"
            )
        case .unavailable:
            SetupDiagnosticItem(
                name: "Notifications",
                status: "Unavailable",
                detail: "Notification authorization is unavailable. Core monitoring still works.",
                severity: .neutral,
                symbolName: "circle.dashed"
            )
        }
    }

    static func launchAtLogin(
        _ diagnostic: SetupLaunchAtLoginDiagnostic
    ) -> SetupDiagnosticItem {
        switch diagnostic {
        case .enabled:
            SetupDiagnosticItem(
                name: "Launch at login",
                status: "Enabled",
                detail: "AI Neural Gauge will launch silently when you sign in.",
                severity: .ready,
                symbolName: "checkmark.circle"
            )
        case .disabled:
            SetupDiagnosticItem(
                name: "Launch at login",
                status: "Off",
                detail: "Launch at login is turned off. It is optional.",
                severity: .neutral,
                symbolName: "circle.dashed"
            )
        case .requiresApproval:
            SetupDiagnosticItem(
                name: "Launch at login",
                status: "Approval required",
                detail: "Approval is required in System Settings. Core monitoring still works.",
                severity: .neutral,
                symbolName: "circle.dashed"
            )
        case .unavailable:
            SetupDiagnosticItem(
                name: "Launch at login",
                status: "Unavailable",
                detail: "Launch at login is unavailable. Core monitoring still works.",
                severity: .neutral,
                symbolName: "circle.dashed"
            )
        }
    }

    private static func failureTitle(_ failure: BackendFailureCategory) -> String {
        switch failure {
        case .notRunning: "Not running"
        case .connectionFailed: "Connection failed"
        case .responseInvalid: "Response invalid"
        case .timedOut: "Timed out"
        case .activityUnavailable: "Activity unavailable"
        }
    }

    private static func backendFailureDetail(
        _ backend: LocalBackendKind,
        failure: BackendFailureCategory?
    ) -> String {
        switch failure {
        case .notRunning, nil:
            "\(backend.rawValue) is not running. Core monitoring still works."
        case .connectionFailed:
            "\(backend.rawValue) could not be reached. Core monitoring still works."
        case .responseInvalid:
            "\(backend.rawValue) returned an unsupported response. Core monitoring still works."
        case .timedOut:
            "\(backend.rawValue) did not respond in time. Core monitoring still works."
        case .activityUnavailable:
            "\(backend.rawValue) is available; activity cannot be confirmed."
        }
    }
}

enum OperationalStatusPresentation {
    static let noSupportedLocalBackend =
        "No supported local backend detected. Core AI process and system-health monitoring remain available."
    static let loadedModelActivity = "A model is loaded; active inference is not proven."
    static let unavailableProcessMetrics = "macOS process metrics are unavailable for this sample."
    static let pausedMonitoring = "Monitoring is paused. Values are from the last completed sample."

    static func hasNoSupportedLocalBackend(_ states: [LocalBackendState]) -> Bool {
        states.allSatisfy { $0.status == .disconnected }
    }

    static func processMetricsDetail(_ availability: ProcessMetricAvailability) -> String {
        switch availability {
        case .available: "Live process sample"
        case .stale: "Values are from the last completed process sample."
        case .unavailable: unavailableProcessMetrics
        }
    }

    static func backendDetail(_ state: LocalBackendState) -> String {
        let current: String = switch state.status {
        case .active: "The backend reports current inference activity."
        case .loaded: loadedModelActivity
        case .idle: "The backend reports no active work."
        case .disconnected: "\(state.backend.rawValue) is unavailable. Core monitoring still works."
        case .activityUnavailable: "The backend is reachable; activity is unavailable."
        }
        return state.isStale
            ? "\(current) Status is from the last completed backend check."
            : current
    }

    static func backendAccessibilityDescription(_ state: LocalBackendState) -> String {
        "\(state.backend.rawValue), \(state.displayTitle), \(backendDetail(state)), \(state.provenance.accessibilityDescription)"
    }

    static func sourceDetail(_ source: String, availability: SourceAvailability) -> String {
        switch availability {
        case .available:
            "Available"
        case .permissionDenied:
            "Permission is required for this local source."
        case .unsupported:
            "This local source is unsupported."
        case .failed where source == "ollama":
            "Ollama is unavailable. Core monitoring still works."
        case .failed where source == "lmStudio":
            "LM Studio is unavailable. Core monitoring still works."
        case .failed where source == SamplingSource.processList.rawValue:
            unavailableProcessMetrics
        case .failed:
            "This local source is unavailable for the current sample."
        }
    }

    static func diagnosticDetail(_ source: SamplingSource) -> String {
        switch source {
        case .processList:
            unavailableProcessMetrics
        case .coreUsage:
            "Per-core CPU metrics are unavailable for this sample."
        case .gpu:
            "GPU telemetry is unavailable for this sample."
        case .systemHealth:
            "macOS system-health metrics are unavailable for this sample."
        case .workloads:
            "AI workload details are unavailable for this sample."
        }
    }
}

struct SetupDiagnosticsView: View {
    @ObservedObject var model: AppModel
    @State private var isRefreshingAll = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Setup status")
                        .font(.title2.weight(.semibold))
                    Text("Review local monitoring and optional integrations. Tests only check existing local services; they do not start or configure them.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                SetupStatusRow(
                    item: .core(model.setupDiagnostics.core),
                    identifier: "setup.core",
                    provenance: .macOSSampled
                )

                backendRow(.ollama)
                backendRow(.lmStudio)
                backendRow(.llamaCpp)

                SetupStatusRow(
                    item: .notifications(model.setupDiagnostics.notifications),
                    identifier: "setup.notifications",
                    provenance: nil
                )
                SetupStatusRow(
                    item: .launchAtLogin(model.setupDiagnostics.launchAtLogin),
                    identifier: "setup.launchAtLogin",
                    provenance: nil
                )

                Divider()

                HStack {
                    if isRefreshingAll {
                        ProgressView()
                            .controlSize(.small)
                            .accessibilityLabel("Refreshing setup diagnostics")
                    }
                    Button("Refresh All") {
                        isRefreshingAll = true
                        Task {
                            await model.refreshSetupDiagnostics()
                            isRefreshingAll = false
                        }
                    }
                    .disabled(isRefreshingAll)
                    .accessibilityIdentifier("setup.refreshAll")
                    Spacer()
                }
            }
            .padding(24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func backendRow(_ backend: LocalBackendKind) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SetupStatusRow(
                item: .backend(backend, diagnostic: model.setupDiagnostics.backend(backend)),
                identifier: "setup.backend.\(backend.rawValue)",
                provenance: .backendReported
            )

            HStack(spacing: 10) {
                Button(model.isTestingBackend(backend) ? "Testing…" : "Test Connection") {
                    Task { await model.testBackend(backend) }
                }
                .disabled(model.isTestingBackend(backend))
                .accessibilityIdentifier("setup.test.\(backend.rawValue)")

                BackendTroubleshootingButton(backend: backend)
            }
            .padding(.leading, 30)
        }
    }
}

private struct SetupStatusRow: View {
    let item: SetupDiagnosticItem
    let identifier: String
    let provenance: MetricProvenance?

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: item.symbolName)
                .foregroundStyle(item.severity.tint)
                .frame(width: 18)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text(item.name)
                        .font(.headline)
                    if let provenance {
                        ProvenanceBadge(provenance: provenance)
                    }
                    Spacer()
                    Text(item.status)
                        .font(.callout.weight(.medium))
                        .foregroundStyle(item.severity.tint)
                }
                Text(item.detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "\(item.name), " +
                [item.accessibilityValue, provenance?.accessibilityDescription]
                .compactMap { $0 }
                .joined(separator: " ")
        )
        .accessibilityIdentifier(identifier)
    }
}

private struct BackendTroubleshootingButton: View {
    let backend: LocalBackendKind
    @State private var isShowingHelp = false

    var body: some View {
        Button("Troubleshooting Help") {
            isShowingHelp = true
        }
        .accessibilityIdentifier("setup.help.\(backend.rawValue)")
        .popover(isPresented: $isShowingHelp, arrowEdge: .bottom) {
            Text(helpText)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
                .padding(16)
                .frame(width: 340, alignment: .leading)
        }
    }

    private var helpText: String {
        switch backend {
        case .ollama:
            "Ollama: Start Ollama, then confirm its local service is available on 127.0.0.1. AI Neural Gauge never searches the network."
        case .llamaCpp:
            "llama.cpp: Observes health and model metadata on this Mac at port 8080. Loaded does not mean inference is active; process identity and Metal use are not verified."
        case .lmStudio:
            "LM Studio: Start LM Studio's local server. A loaded model may still report activity unavailable."
        }
    }
}
