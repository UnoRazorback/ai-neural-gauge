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

    private let service: any NotificationServicing

    init(service: any NotificationServicing = SystemNotificationService()) {
        self.service = service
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
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    private var recoveryMessage: String {
        "Notifications are not authorized. Enable them in System Settings to receive alerts."
    }
}
