import Combine
import Foundation

enum GaugePresentationState: Equatable, Sendable {
    case unavailable
    case normal(String)
    case elevated(String)
    case heavy(String)
    case paused
}

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var presentationState: GaugePresentationState = .unavailable
    @Published private(set) var isDashboardRequested = false
    @Published private(set) var launchAtLoginStatus: LaunchAtLoginStatus
    @Published private(set) var launchAtLoginError: String?
    @Published private(set) var lastAlert: GaugeAlert?
    @Published private(set) var explicitOllamaDiagnostic: BackendDiagnostic?
    @Published private(set) var explicitLMStudioDiagnostic: BackendDiagnostic?
    @Published private(set) var explicitLlamaCppDiagnostic: BackendDiagnostic?
    @Published private(set) var isTestingLlamaCpp = false
    @Published private(set) var isTestingOllama = false
    @Published private(set) var isTestingLMStudio = false
    let monitoringService: MonitoringService
    let settings: AppSettings
    let localAIActivityController: LocalAIActivitySourceController
    let launchAtLoginController: any LaunchAtLoginControlling
    let notificationController: NotificationController
    let backendConnectionController: BackendConnectionController
    let metadata: AppMetadata
    let localAIActivityWakeObserver: (any LocalAIActivityWakeObserving)?
    private let localAIActivityConfigurationEnabled: Bool
    private var subscriptions = Set<AnyCancellable>()
    private var alertState = AlertState()

    init(
        monitoringService: MonitoringService = MonitoringService(),
        settings: AppSettings = AppSettings(),
        localAIActivityController: LocalAIActivitySourceController = LocalAIActivitySourceController(
            reader: nil,
            enabled: true
        ),
        localAIActivityWakeObserver: (any LocalAIActivityWakeObserving)? = nil,
        localAIActivityConfigurationEnabled: Bool = true,
        launchAtLoginController: any LaunchAtLoginControlling = LaunchAtLoginController(),
        notificationController: NotificationController = NotificationController(),
        backendConnectionController: BackendConnectionController = BackendConnectionController(),
        metadataProvider: any AppMetadataProviding = SystemAppMetadataProvider()
    ) {
        self.monitoringService = monitoringService
        self.settings = settings
        self.localAIActivityController = localAIActivityController
        self.localAIActivityWakeObserver = localAIActivityWakeObserver
        self.localAIActivityConfigurationEnabled = localAIActivityConfigurationEnabled
        self.launchAtLoginController = launchAtLoginController
        self.notificationController = notificationController
        self.backendConnectionController = backendConnectionController
        self.metadata = metadataProvider.metadata
        self.launchAtLoginStatus = launchAtLoginController.status
        monitoringService.updateSettings(settings.refreshSettings)
        monitoringService.updateThresholds(settings.alertThresholds)
        Task { [notificationController] in
            await notificationController.refreshAuthorizationStatus()
        }

        monitoringService.$assessment
            .combineLatest(monitoringService.$isPaused)
            .receive(on: RunLoop.main)
            .sink { [weak self] assessment, isPaused in
                self?.presentationState = isPaused ? .paused : Self.presentation(for: assessment)
            }
            .store(in: &subscriptions)

        monitoringService.$latestSnapshot
            .sink { [weak self] snapshot in
                self?.evaluateAlert(after: snapshot)
            }
            .store(in: &subscriptions)

        notificationController.objectWillChange
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &subscriptions)

        settings.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.objectWillChange.send()
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.monitoringService.updateSettings(self.settings.refreshSettings)
                    self.monitoringService.updateThresholds(self.settings.alertThresholds)
                }
            }
            .store(in: &subscriptions)

        settings.$localAIActivityEnabled
            .removeDuplicates()
            .sink { [weak self] enabled in
                Task { @MainActor [weak self] in
                    await self?.synchronizeLocalAIActivitySharing(preferenceEnabled: enabled)
                }
            }
            .store(in: &subscriptions)
    }

    func requestDashboard() {
        isDashboardRequested = true
    }

    func pause() { monitoringService.pause() }
    func resume() { monitoringService.resume() }
    func refreshNow() async { await monitoringService.refreshNow() }

    var setupDiagnostics: SetupDiagnosticState {
        SetupDiagnosticState(
            snapshot: monitoringService.latestSnapshot,
            isPaused: monitoringService.isPaused,
            notificationPresentation: notificationController.presentation,
            notificationsEnabled: settings.notificationsEnabled,
            launchAtLoginStatus: launchAtLoginStatus,
            explicitOllama: explicitOllamaDiagnostic,
            explicitLMStudio: explicitLMStudioDiagnostic,
            explicitLlamaCpp: explicitLlamaCppDiagnostic
        )
    }

    func refreshSetupDiagnostics() async {
        await monitoringService.refreshNow()
        await notificationController.refreshAuthorizationStatus()
    }

    func testBackend(_ backend: LocalBackendKind) async {
        switch backend {
        case .ollama:
            isTestingOllama = true
            defer { isTestingOllama = false }
            explicitOllamaDiagnostic = await backendConnectionController.test(.ollama)
        case .lmStudio:
            isTestingLMStudio = true
            defer { isTestingLMStudio = false }
            explicitLMStudioDiagnostic = await backendConnectionController.test(.lmStudio)
        case .llamaCpp:
            isTestingLlamaCpp = true
            defer { isTestingLlamaCpp = false }
            explicitLlamaCppDiagnostic = await backendConnectionController.test(.llamaCpp)
        }
    }

    func isTestingBackend(_ backend: LocalBackendKind) -> Bool {
        switch backend {
        case .ollama: isTestingOllama
        case .lmStudio: isTestingLMStudio
        case .llamaCpp: isTestingLlamaCpp
        }
    }

    func muteAlert(_ kind: GaugeAlertKind, until expiration: Date) {
        settings.muteAlert(kind, until: expiration)
        if lastAlert?.kind == kind {
            lastAlert = nil
        }
    }

    func setLaunchAtLogin(enabled: Bool) {
        do {
            try launchAtLoginController.setEnabled(enabled)
            launchAtLoginStatus = launchAtLoginController.status
            launchAtLoginError = nil
        } catch {
            launchAtLoginStatus = launchAtLoginController.status
            launchAtLoginError = error.localizedDescription
        }
    }

    func setNotificationsEnabled(_ enabled: Bool) async {
        if enabled {
            await requestNotificationAuthorization()
        } else {
            setNotificationDeliveryEnabled(false)
        }
    }

    var effectiveNotificationDelivery: Bool {
        settings.notificationsEnabled && notificationController.isSystemAuthorized
    }

    func requestNotificationAuthorization() async {
        let allowed = await notificationController.requestAuthorization()
        if allowed {
            settings.notificationsEnabled = true
        }
    }

    func setNotificationDeliveryEnabled(_ enabled: Bool) {
        settings.notificationsEnabled = enabled
    }

    func refreshNotificationAuthorization() async {
        await notificationController.refreshAuthorizationStatus()
    }

    func setLocalAIActivityEnabled(_ enabled: Bool) async {
        settings.localAIActivityEnabled = enabled
        await synchronizeLocalAIActivitySharing(preferenceEnabled: enabled)
        await monitoringService.refreshNow()
    }

    func clearRecentLocalAIActivity() async -> LocalAIActivityClearResult {
        let result = await localAIActivityController.clearRecent(now: Date())
        await monitoringService.refreshNow()
        return result
    }

    private func synchronizeLocalAIActivitySharing(preferenceEnabled: Bool) async {
        let enabled = localAIActivityConfigurationEnabled && preferenceEnabled
        await localAIActivityController.setEnabled(enabled)
        guard enabled,
              await localAIActivityController.isWakeObservationEnabled(),
              let localAIActivityWakeObserver
        else {
            localAIActivityWakeObserver?.stop()
            return
        }
        let monitoringService = monitoringService
        localAIActivityWakeObserver.start {
            Task { @MainActor in
                await monitoringService.localAIActivityWakeHintReceived()
            }
        }
    }

    func diagnosticsReport(at now: Date = Date()) -> String {
        let snapshot = monitoringService.latestSnapshot
        let monitoringState: DiagnosticsMonitoringState = if monitoringService.isPaused {
            .paused
        } else if snapshot.isAvailable {
            .active
        } else {
            .unavailable
        }
        let processSample: DiagnosticsProcessSample
        switch snapshot.processMetricAvailability {
        case .available, .stale:
            if let sampledAt = snapshot.processMetricsSampledAt {
                processSample = .available(age: .seconds(max(0, Int(now.timeIntervalSince(sampledAt)))))
            } else {
                processSample = .unavailable
            }
        case .unavailable:
            processSample = .unavailable
        }

        return DiagnosticsReport.render(context: DiagnosticsContext(
            metadata: metadata,
            displayMode: settings.menuBarDisplayMode,
            compactMetric: settings.menuBarMetric,
            monitoringState: monitoringState,
            processSample: processSample,
            notificationAuthorization: diagnosticsNotificationAuthorization,
            notificationPreferenceEnabled: settings.notificationsEnabled,
            backendStates: DiagnosticsBackendStates(
                ollama: diagnosticsBackend(.ollama, in: snapshot),
                lmStudio: diagnosticsBackend(.lmStudio, in: snapshot),
                llamaCpp: diagnosticsBackend(.llamaCpp, in: snapshot)
            ),
            localAIActivity: diagnosticsLocalAIActivity(snapshot.localAIActivityState),
            aiActivity: diagnosticsAIActivity(snapshot.aiActivityState)
        ))
    }

    func evaluateAlert(after snapshot: DashboardSnapshot) {
        let suppressedKinds = Set(
            settings.activeAlertSuppressions(at: snapshot.timestamp).map(\.kind)
        )
        let evaluation = AlertEvaluator.evaluateSnapshot(
            snapshot: snapshot,
            now: snapshot.timestamp,
            thresholds: settings.alertThresholds,
            notificationsEnabled: effectiveNotificationDelivery,
            suppressedKinds: suppressedKinds,
            state: &alertState
        )
        lastAlert = evaluation.inlineAlert
        guard let alert = evaluation.notificationAlert else { return }
        Task { [notificationController] in
            await notificationController.send(alert)
        }
    }

    private static func presentation(for assessment: HealthAssessment) -> GaugePresentationState {
        switch assessment.severity {
        case .unavailable: .unavailable
        case .normal: .normal(assessment.primaryExplanation)
        case .elevated: .elevated(assessment.primaryExplanation)
        case .heavy: .heavy(assessment.primaryExplanation)
        }
    }

    private var diagnosticsNotificationAuthorization: DiagnosticsNotificationAuthorization {
        switch notificationController.authorizationStatus {
        case .authorized, .ephemeral: .authorized
        case .provisional: .provisional
        case .denied: .blocked
        case .notDetermined: .notRequested
        @unknown default: .unavailable
        }
    }

    private func diagnosticsBackend(
        _ backend: LocalBackendKind,
        in snapshot: DashboardSnapshot
    ) -> DiagnosticsBackendAvailability {
        guard let state = snapshot.localBackendStates.first(where: { $0.backend == backend }) else {
            return .unavailable
        }
        return DiagnosticsBackendAvailability(status: state.status)
    }

    private func diagnosticsLocalAIActivity(
        _ state: LocalAIActivitySourceState
    ) -> DiagnosticsLocalAIActivityState {
        switch state {
        case .notConfigured:
            .notConfigured
        case .disabled:
            .disabled
        case .unavailable:
            .unavailable
        case let .available(activeCount, recentCount, rejectedCount):
            .available(active: activeCount, recent: recentCount, rejected: rejectedCount)
        }
    }

    private func diagnosticsAIActivity(_ state: AIActivitySourceState) -> DiagnosticsAIActivityState {
        switch state {
        case .notConfigured: .notConfigured
        case .disabled: .disabled
        case .unavailable: .unavailable
        case let .available(active, recent, rejected):
            .available(active: active, recent: recent, rejected: rejected)
        }
    }

    deinit {
        localAIActivityWakeObserver?.stop()
    }
}
