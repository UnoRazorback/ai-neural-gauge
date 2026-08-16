import Foundation
import UserNotifications

@MainActor
protocol NotificationServicing: AnyObject {
    func authorizationStatus() async -> UNAuthorizationStatus
    func requestAuthorization() async throws -> Bool
    func send(_ alert: GaugeAlert) async throws
    func sendTestNotification() async throws
}

enum NotificationAuthorizationPresentation: Equatable, Sendable {
    case notRequested
    case blocked
    case authorized
    case unavailable
}

struct NotificationFixtureMessages: Equatable, Sendable {
    let openedSettings: String
    let sentTestNotification: String
}

@MainActor
final class UITestNotificationService: NotificationServicing {
    private(set) var status: UNAuthorizationStatus
    private(set) var sentAlertCount = 0
    private(set) var testNotificationCount = 0

    init(status: UNAuthorizationStatus) {
        self.status = status
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        status
    }

    func requestAuthorization() async throws -> Bool {
        guard status == .notDetermined else { return status == .authorized }
        status = .authorized
        return true
    }

    func send(_ alert: GaugeAlert) async throws {
        sentAlertCount += 1
    }

    func sendTestNotification() async throws {
        testNotificationCount += 1
    }
}

@MainActor
private final class SystemNotificationService: NotificationServicing {
    private let center: UNUserNotificationCenter

    init(center: UNUserNotificationCenter = .current()) {
        self.center = center
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    func requestAuthorization() async throws -> Bool {
        try await center.requestAuthorization(options: [.alert, .sound])
    }

    func send(_ alert: GaugeAlert) async throws {
        let content = UNMutableNotificationContent()
        content.title = alert.title
        content.body = alert.notificationBody
        content.sound = .default
        try await center.add(UNNotificationRequest(identifier: "gauge-alert-\(alert.kind.rawValue)-\(UUID().uuidString)", content: content, trigger: nil))
    }

    func sendTestNotification() async throws {
        let content = UNMutableNotificationContent()
        content.title = "AI Neural Gauge"
        content.body = "Notifications are working."
        content.sound = .default
        try await center.add(UNNotificationRequest(identifier: "gauge-test-\(UUID().uuidString)", content: content, trigger: nil))
    }
}

@MainActor
final class NotificationController: ObservableObject {
    @Published private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined
    @Published private(set) var errorMessage: String?
    @Published private(set) var actionConfirmationMessage: String?

    private let service: any NotificationServicing
    private let openNotificationSettingsAction: () -> Bool
    private let fixtureMessages: NotificationFixtureMessages?

    init(
        service: any NotificationServicing = SystemNotificationService(),
        openNotificationSettings: @escaping () -> Bool = {
            PermissionSettingsLink.openNotifications()
        },
        fixtureMessages: NotificationFixtureMessages? = nil
    ) {
        self.service = service
        openNotificationSettingsAction = openNotificationSettings
        self.fixtureMessages = fixtureMessages
    }

    static func uiTestAuthorizationStatus(arguments: [String]) -> UNAuthorizationStatus? {
        let argument = "--ui-test-notification-status"
        guard let argumentIndex = arguments.firstIndex(of: argument) else { return nil }
        let valueIndex = arguments.index(after: argumentIndex)
        guard arguments.indices.contains(valueIndex) else { return .notDetermined }
        return switch arguments[valueIndex] {
        case "notDetermined": .notDetermined
        case "denied": .denied
        case "authorized": .authorized
        default: .notDetermined
        }
    }

    var presentation: NotificationAuthorizationPresentation {
        switch authorizationStatus {
        case .notDetermined:
            .notRequested
        case .denied:
            .blocked
        case .authorized, .provisional, .ephemeral:
            .authorized
        @unknown default:
            .unavailable
        }
    }

    var isSystemAuthorized: Bool {
        presentation == .authorized
    }

    var authorizationMessage: String {
        switch presentation {
        case .authorized:
            "Authorized"
        case .blocked:
            "Notifications are denied in System Settings."
        case .notRequested:
            "Not requested"
        case .unavailable:
            "Notification authorization is unavailable."
        }
    }

    func refreshAuthorizationStatus() async {
        authorizationStatus = await service.authorizationStatus()
    }

    func openNotificationSettings() {
        if openNotificationSettingsAction() {
            errorMessage = nil
            actionConfirmationMessage = fixtureMessages?.openedSettings
        } else {
            actionConfirmationMessage = nil
            errorMessage = "Notification Settings could not be opened."
        }
    }

    func requestAuthorization() async -> Bool {
        do {
            await refreshAuthorizationStatus()

            if authorizationStatus == .notDetermined {
                _ = try await service.requestAuthorization()
                await refreshAuthorizationStatus()
            }

            errorMessage = isSystemAuthorized ? nil : recoveryMessage
            return isSystemAuthorized
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func send(_ alert: GaugeAlert) async {
        await refreshAuthorizationStatus()
        guard isSystemAuthorized else {
            errorMessage = recoveryMessage
            return
        }

        do {
            try await service.send(alert)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func sendTestNotification() async -> Bool {
        await refreshAuthorizationStatus()
        guard isSystemAuthorized else {
            errorMessage = recoveryMessage
            return false
        }

        do {
            try await service.sendTestNotification()
            errorMessage = nil
            actionConfirmationMessage = fixtureMessages?.sentTestNotification
            return true
        } catch {
            actionConfirmationMessage = nil
            errorMessage = error.localizedDescription
            return false
        }
    }

    private var recoveryMessage: String {
        "Notifications are not authorized. Enable them in System Settings to receive alerts."
    }
}
