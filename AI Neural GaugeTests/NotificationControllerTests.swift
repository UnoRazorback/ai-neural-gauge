import XCTest
import UserNotifications
@testable import AI_Neural_Gauge

@MainActor
final class NotificationControllerTests: XCTestCase {
    func testNotificationBodyCombinesStructuredGuidance() {
        let alert = GaugeAlert(
            kind: .seriousThermal,
            severity: .critical,
            title: "Serious thermal condition",
            condition: "macOS reported a serious thermal state.",
            correlationNote: "AI activity may be correlated; AI Neural Gauge cannot establish cause.",
            suggestedAction: "Pause sustained workloads and let the Mac cool."
        )

        XCTAssertEqual(
            alert.notificationBody,
            "macOS reported a serious thermal state. AI activity may be correlated; AI Neural Gauge cannot establish cause. Pause sustained workloads and let the Mac cool."
        )
    }

    func testNotificationBodyOmitsCorrelationSentenceWhenNoEvidenceExists() {
        let alert = GaugeAlert(
            kind: .criticalMemoryPressure,
            severity: .critical,
            title: "Critical memory pressure",
            condition: "macOS reported critical memory pressure.",
            correlationNote: nil,
            suggestedAction: "Save work and reduce active workloads."
        )

        XCTAssertEqual(
            alert.notificationBody,
            "macOS reported critical memory pressure. Save work and reduce active workloads."
        )
    }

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
