import XCTest
import UserNotifications
@testable import AI_Neural_Gauge

@MainActor
final class NotificationControllerTests: XCTestCase {
    func testRefreshReadsExistingAuthorizationWithoutRequestingPermission() async {
        let service = TestNotificationService(status: .authorized)
        let controller = NotificationController(service: service)

        await controller.refreshAuthorizationStatus()

        XCTAssertEqual(controller.authorizationStatus, .authorized)
        XCTAssertEqual(service.authorizationRequestCount, 0)
    }
}

@MainActor
private final class TestNotificationService: NotificationServicing {
    var status: UNAuthorizationStatus
    private(set) var authorizationRequestCount = 0
    private(set) var sentAlerts: [GaugeAlert] = []

    init(status: UNAuthorizationStatus) {
        self.status = status
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        status
    }

    func requestAuthorization() async throws -> Bool {
        authorizationRequestCount += 1
        return status == .authorized
    }

    func send(_ alert: GaugeAlert) async throws {
        sentAlerts.append(alert)
    }
}
