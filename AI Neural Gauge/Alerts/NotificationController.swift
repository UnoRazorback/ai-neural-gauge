import Foundation
import UserNotifications

@MainActor
protocol NotificationServicing: AnyObject {
    func authorizationStatus() async -> UNAuthorizationStatus
    func requestAuthorization() async throws -> Bool
    func send(_ alert: GaugeAlert) async throws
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
}

@MainActor
final class NotificationController: ObservableObject {
    @Published private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined
    @Published private(set) var errorMessage: String?

    private let service: any NotificationServicing

    init(service: any NotificationServicing = SystemNotificationService()) {
        self.service = service
    }

    var authorizationMessage: String {
        switch authorizationStatus {
        case .authorized, .provisional:
            "Authorized"
        case .denied:
            "Notifications are denied in System Settings."
        case .notDetermined:
            "Not requested"
        @unknown default:
            "Notification authorization is unavailable."
        }
    }

    func refreshAuthorizationStatus() async {
        authorizationStatus = await service.authorizationStatus()
    }

    func requestAuthorizationAfterUserOptIn() async -> Bool {
        do {
            await refreshAuthorizationStatus()

            if authorizationStatus == .notDetermined {
                _ = try await service.requestAuthorization()
                await refreshAuthorizationStatus()
            }

            let isAuthorized = authorizationStatus == .authorized || authorizationStatus == .provisional
            errorMessage = isAuthorized ? nil : "Notifications are not authorized. Enable them in System Settings to receive alerts."
            return isAuthorized
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func send(_ alert: GaugeAlert) async {
        await refreshAuthorizationStatus()
        guard authorizationStatus == .authorized || authorizationStatus == .provisional else { return }

        do {
            try await service.send(alert)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
