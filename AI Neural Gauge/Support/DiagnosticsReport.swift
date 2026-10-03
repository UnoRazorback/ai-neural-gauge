import Foundation

enum DiagnosticsMonitoringState: Equatable, Sendable {
    case active
    case paused
    case unavailable

    fileprivate var renderedValue: String {
        switch self {
        case .active: "active"
        case .paused: "paused"
        case .unavailable: "unavailable"
        }
    }
}

enum DiagnosticsProcessSample: Equatable, Sendable {
    case available(age: DiagnosticsSampleAge)
    case unavailable

    fileprivate var renderedValue: String {
        switch self {
        case let .available(age): "available (\(age.renderedValue))"
        case .unavailable: "unavailable"
        }
    }
}

enum DiagnosticsSampleAge: Equatable, Sendable {
    case current
    case seconds(Int)

    fileprivate var renderedValue: String {
        switch self {
        case .current: "now"
        case let .seconds(seconds) where seconds <= 0: "now"
        case let .seconds(seconds): "\(seconds)s ago"
        }
    }
}

enum DiagnosticsNotificationAuthorization: Equatable, Sendable {
    case authorized
    case provisional
    case blocked
    case notRequested
    case unavailable

    fileprivate var renderedValue: String {
        switch self {
        case .authorized: "authorized"
        case .provisional: "provisional"
        case .blocked: "blocked"
        case .notRequested: "not requested"
        case .unavailable: "unavailable"
        }
    }
}

enum DiagnosticsBackendAvailability: Equatable, Sendable {
    case active
    case loaded
    case idle
    case disconnected
    case activityUnavailable
    case unavailable

    init(status: LocalBackendStatus) {
        switch status {
        case .active: self = .active
        case .loaded: self = .loaded
        case .idle: self = .idle
        case .disconnected: self = .disconnected
        case .activityUnavailable: self = .activityUnavailable
        }
    }

    fileprivate var renderedValue: String {
        switch self {
        case .active: "active"
        case .loaded: "loaded"
        case .idle: "idle"
        case .disconnected: "disconnected"
        case .activityUnavailable: "activity unavailable"
        case .unavailable: "unavailable"
        }
    }
}

struct DiagnosticsBackendStates: Equatable, Sendable {
    let ollama: DiagnosticsBackendAvailability
    let llamaCpp: DiagnosticsBackendAvailability
    let lmStudio: DiagnosticsBackendAvailability

    init(
        ollama: DiagnosticsBackendAvailability = .unavailable,
        lmStudio: DiagnosticsBackendAvailability = .unavailable,
        llamaCpp: DiagnosticsBackendAvailability = .unavailable
    ) {
        self.ollama = ollama
        self.lmStudio = lmStudio
        self.llamaCpp = llamaCpp
    }

    func availability(for backend: LocalBackendKind) -> DiagnosticsBackendAvailability {
        switch backend {
        case .ollama: ollama
        case .lmStudio: lmStudio
        case .llamaCpp: llamaCpp
        }
    }
}

enum DiagnosticsLocalAIActivityState: Equatable, Sendable {
    case notConfigured
    case disabled
    case unavailable
    case available(active: Int, recent: Int, rejected: Int)

    fileprivate var renderedValue: String {
        switch self {
        case .notConfigured:
            "not configured"
        case .disabled:
            "disabled"
        case .unavailable:
            "unavailable"
        case let .available(active, recent, rejected):
            "available; active \(active); recent \(recent); rejected \(rejected)"
        }
    }
}

typealias DiagnosticsAIActivityState = DiagnosticsLocalAIActivityState

struct DiagnosticsContext: Equatable, Sendable {
    let metadata: AppMetadata
    let displayMode: MenuBarDisplayMode
    let compactMetric: MenuBarMetric
    let monitoringState: DiagnosticsMonitoringState
    let processSample: DiagnosticsProcessSample
    let notificationAuthorization: DiagnosticsNotificationAuthorization
    let notificationPreferenceEnabled: Bool
    let backendStates: DiagnosticsBackendStates
    let localAIActivity: DiagnosticsLocalAIActivityState
    let aiActivity: DiagnosticsAIActivityState
}

enum DiagnosticsReport {
    static func render(context: DiagnosticsContext) -> String {
        [
            "AI Neural Gauge: \(context.metadata.version ?? "unavailable") (\(context.metadata.build ?? "unavailable"))",
            "macOS: \(context.metadata.macOSVersion) (\(context.metadata.macOSBuild))",
            "Mac model: \(context.metadata.modelIdentifier)",
            "Architecture: \(context.metadata.architecture)",
            "Menu-bar mode: \(context.displayMode.title)",
            "Compact metric: \(context.compactMetric.title)",
            "Monitoring: \(context.monitoringState.renderedValue)",
            "Process sample: \(context.processSample.renderedValue)",
            "Notification authorization: \(context.notificationAuthorization.renderedValue)",
            "App notifications: \(context.notificationPreferenceEnabled ? "enabled" : "disabled")",
            "Ollama: \(context.backendStates.availability(for: .ollama).renderedValue)",
            "LM Studio: \(context.backendStates.availability(for: .lmStudio).renderedValue)",
            "llama.cpp: \(context.backendStates.availability(for: .llamaCpp).renderedValue)",
            "Local AI Activity: \(context.localAIActivity.renderedValue)",
            "AI Roundtable Activity: \(context.aiActivity.renderedValue)",
            "Review this text before sharing it."
        ].joined(separator: "\n")
    }
}
