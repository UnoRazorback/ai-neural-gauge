import Foundation

enum CoreMonitoringDiagnostic: Equatable, Sendable {
    case available
    case stale
    case paused
    case unavailable

    init(snapshot: DashboardSnapshot, isPaused: Bool) {
        if isPaused {
            self = .paused
            return
        }
        guard snapshot.isAvailable else {
            self = .unavailable
            return
        }
        switch snapshot.processMetricAvailability {
        case .available: self = .available
        case .stale: self = .stale
        case .unavailable: self = .unavailable
        }
    }

    var title: String {
        switch self {
        case .available: "Available"
        case .stale: "Stale"
        case .paused: "Paused"
        case .unavailable: "Unavailable"
        }
    }

    var detail: String {
        switch self {
        case .available: "Core monitoring has a current local macOS sample."
        case .stale: "Core monitoring is showing the last available local sample."
        case .paused: "Core monitoring is paused."
        case .unavailable: "Core monitoring does not have a usable local sample."
        }
    }
}

struct BackendDiagnostic: Equatable, Sendable, Identifiable {
    let backend: LocalBackendKind
    let state: LocalBackendStatus
    let sampledAt: Date?
    let failure: BackendFailureCategory?

    var id: LocalBackendKind { backend }

    init(
        backend: LocalBackendKind = .ollama,
        state: LocalBackendStatus,
        sampledAt: Date?,
        failure: BackendFailureCategory?
    ) {
        self.backend = backend
        self.state = state
        self.sampledAt = sampledAt
        self.failure = failure
    }

    init(state: LocalBackendState) {
        self.init(
            backend: state.backend,
            state: state.status,
            sampledAt: state.sampledAt,
            failure: Self.safeFailure(for: state)
        )
    }

    init(sample: LocalModelSourceSample, backend: LocalBackendKind? = nil) {
        let state = sample.backendState
        self.init(
            backend: backend ?? state.backend,
            state: state.status,
            sampledAt: state.sampledAt,
            failure: Self.safeFailure(for: state)
        )
    }

    static func notDetected(_ backend: LocalBackendKind) -> BackendDiagnostic {
        BackendDiagnostic(backend: backend, state: .disconnected, sampledAt: nil, failure: nil)
    }

    var title: String {
        switch state {
        case .active: "Active"
        case .loaded: "Loaded"
        case .idle: "Idle"
        case .activityUnavailable: "Activity unavailable"
        case .disconnected:
            switch failure {
            case .notRunning: "Not running"
            case .connectionFailed: "Connection failed"
            case .responseInvalid: "Response invalid"
            case .timedOut: "Timed out"
            case .activityUnavailable: "Activity unavailable"
            case nil: "Not detected"
            }
        }
    }

    var detail: String {
        switch state {
        case .active:
            "The backend reports current inference activity."
        case .loaded:
            "A model is resident; active inference is not proven."
        case .idle:
            "The backend reports no active work."
        case .activityUnavailable:
            "The backend is reachable; activity cannot be confirmed."
        case .disconnected:
            switch failure {
            case .notRunning: "The local backend is not running."
            case .connectionFailed: "The local backend connection failed."
            case .responseInvalid: "The local backend returned an invalid response."
            case .timedOut: "The local backend connection timed out."
            case .activityUnavailable: "The backend is reachable; activity cannot be confirmed."
            case nil: "This optional backend has not been detected."
            }
        }
    }

    private static func safeFailure(for state: LocalBackendState) -> BackendFailureCategory? {
        if state.status == .activityUnavailable {
            return .activityUnavailable
        }
        guard let message = state.failureMessage, !message.isEmpty else {
            return state.status == .disconnected ? .notRunning : nil
        }
        return switch message {
        case "Local endpoint did not provide a response.":
            .notRunning
        case "Local endpoint timed out.":
            .timedOut
        case "Local endpoint returned an unsuccessful response.",
             "Local endpoint returned malformed data.",
             "Local endpoint response exceeded the safety limit.":
            .responseInvalid
        default:
            .connectionFailed
        }
    }
}

enum SetupNotificationDiagnostic: Equatable, Sendable {
    case notRequested
    case blocked
    case availableDisabled
    case enabled
    case unavailable

    init(presentation: NotificationAuthorizationPresentation, notificationsEnabled: Bool) {
        switch presentation {
        case .notRequested: self = .notRequested
        case .blocked: self = .blocked
        case .authorized: self = notificationsEnabled ? .enabled : .availableDisabled
        case .unavailable: self = .unavailable
        }
    }
}

enum SetupLaunchAtLoginDiagnostic: Equatable, Sendable {
    case enabled
    case disabled
    case requiresApproval
    case unavailable

    init(status: LaunchAtLoginStatus) {
        switch status {
        case .enabled: self = .enabled
        case .disabled: self = .disabled
        case .requiresApproval: self = .requiresApproval
        case .failed: self = .unavailable
        }
    }
}

struct SetupDiagnosticState: Equatable, Sendable {
    let core: CoreMonitoringDiagnostic
    let ollama: BackendDiagnostic
    let llamaCpp: BackendDiagnostic
    let lmStudio: BackendDiagnostic
    let notifications: SetupNotificationDiagnostic
    let launchAtLogin: SetupLaunchAtLoginDiagnostic

    init(
        core: CoreMonitoringDiagnostic,
        ollama: BackendDiagnostic,
        lmStudio: BackendDiagnostic,
        llamaCpp: BackendDiagnostic = .notDetected(.llamaCpp),
        notifications: SetupNotificationDiagnostic,
        launchAtLogin: SetupLaunchAtLoginDiagnostic
    ) {
        self.core = core
        self.ollama = ollama
        self.lmStudio = lmStudio
        self.llamaCpp = llamaCpp
        self.notifications = notifications
        self.launchAtLogin = launchAtLogin
    }

    init(
        snapshot: DashboardSnapshot,
        isPaused: Bool,
        notificationPresentation: NotificationAuthorizationPresentation,
        notificationsEnabled: Bool,
        launchAtLoginStatus: LaunchAtLoginStatus,
        explicitOllama: BackendDiagnostic? = nil,
        explicitLMStudio: BackendDiagnostic? = nil,
        explicitLlamaCpp: BackendDiagnostic? = nil
    ) {
        core = CoreMonitoringDiagnostic(snapshot: snapshot, isPaused: isPaused)
        ollama = explicitOllama
            ?? snapshot.localBackendStates.first { $0.backend == .ollama }.map(BackendDiagnostic.init(state:))
            ?? .notDetected(.ollama)
        lmStudio = explicitLMStudio
            ?? snapshot.localBackendStates.first { $0.backend == .lmStudio }.map(BackendDiagnostic.init(state:))
            ?? .notDetected(.lmStudio)
        llamaCpp = explicitLlamaCpp
            ?? snapshot.localBackendStates.first { $0.backend == .llamaCpp }.map(BackendDiagnostic.init(state:))
            ?? .notDetected(.llamaCpp)
        notifications = SetupNotificationDiagnostic(
            presentation: notificationPresentation,
            notificationsEnabled: notificationsEnabled
        )
        launchAtLogin = SetupLaunchAtLoginDiagnostic(status: launchAtLoginStatus)
    }

    func backend(_ backend: LocalBackendKind) -> BackendDiagnostic {
        switch backend {
        case .ollama: ollama
        case .lmStudio: lmStudio
        case .llamaCpp: llamaCpp
        }
    }
}
