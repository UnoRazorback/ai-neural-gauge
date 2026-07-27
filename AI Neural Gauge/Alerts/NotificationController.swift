import Foundation
import UserNotifications

@MainActor
final class NotificationController: ObservableObject {
    @Published private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined
    @Published private(set) var errorMessage: String?

    private let center: UNUserNotificationCenter

    init(center: UNUserNotificationCenter = .current()) {
        self.center = center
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

    func requestAuthorizationAfterUserOptIn() async -> Bool {
        do {
            let settings = await center.notificationSettings()
            authorizationStatus = settings.authorizationStatus

            if authorizationStatus == .notDetermined {
                _ = try await center.requestAuthorization(options: [.alert, .sound])
                authorizationStatus = await center.notificationSettings().authorizationStatus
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
        guard authorizationStatus == .authorized || authorizationStatus == .provisional else { return }

        let content = UNMutableNotificationContent()
        content.title = alert.title
        content.body = alert.message
        content.sound = .default

        do {
            try await center.add(UNNotificationRequest(identifier: "gauge-alert-\(alert.kind.rawValue)-\(UUID().uuidString)", content: content, trigger: nil))
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
