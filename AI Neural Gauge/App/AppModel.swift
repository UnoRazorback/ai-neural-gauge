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
    let monitoringService: MonitoringService
    let settings: AppSettings
    let launchAtLoginController: any LaunchAtLoginControlling
    let notificationController: NotificationController
    private var subscriptions = Set<AnyCancellable>()
    private var alertState = AlertState()

    init(
        monitoringService: MonitoringService = MonitoringService(),
        settings: AppSettings = AppSettings(),
        launchAtLoginController: any LaunchAtLoginControlling = LaunchAtLoginController(),
        notificationController: NotificationController = NotificationController()
    ) {
        self.monitoringService = monitoringService
        self.settings = settings
        self.launchAtLoginController = launchAtLoginController
        self.notificationController = notificationController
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

        settings.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.monitoringService.updateSettings(self.settings.refreshSettings)
                    self.monitoringService.updateThresholds(self.settings.alertThresholds)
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
}
