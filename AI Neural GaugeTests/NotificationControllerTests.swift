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

    func testDeniedStatusPresentsRecoveryInsteadOfEnableToggle() async {
        let controller = NotificationController(service: TestNotificationService(status: .denied))

        await controller.refreshAuthorizationStatus()

        XCTAssertEqual(controller.presentation, .blocked)
        XCTAssertFalse(controller.isSystemAuthorized)
    }

    func testAllowRequestsOnceAndReportsAuthorized() async {
        let service = TestNotificationService(status: .notDetermined, requestResult: true)
        service.statusAfterRequest = .authorized
        let controller = NotificationController(service: service)

        let allowed = await controller.requestAuthorization()

        XCTAssertTrue(allowed)
        XCTAssertEqual(service.authorizationRequestCount, 1)
        XCTAssertEqual(controller.presentation, .authorized)
    }

    func testTestNotificationUsesDedicatedPath() async {
        let service = TestNotificationService(status: .authorized)
        let controller = NotificationController(service: service)

        let sent = await controller.sendTestNotification()

        XCTAssertTrue(sent)
        XCTAssertEqual(service.testNotificationCount, 1)
        XCTAssertTrue(service.sentAlerts.isEmpty)
    }
}

@MainActor
private final class TestNotificationService: NotificationServicing {
    var status: UNAuthorizationStatus
    var statusAfterRequest: UNAuthorizationStatus?
    var requestResult: Bool
    var requestError: Error?
    var sendError: Error?
    private(set) var authorizationRequestCount = 0
    private(set) var sentAlerts: [GaugeAlert] = []
    private(set) var testNotificationCount = 0

    init(status: UNAuthorizationStatus, requestResult: Bool? = nil) {
        self.status = status
        self.requestResult = requestResult ?? (status == .authorized)
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        status
    }

    func requestAuthorization() async throws -> Bool {
        authorizationRequestCount += 1
        if let requestError { throw requestError }
        if let statusAfterRequest { status = statusAfterRequest }
        return requestResult
    }

    func send(_ alert: GaugeAlert) async throws {
        if let sendError { throw sendError }
        sentAlerts.append(alert)
    }

    func sendTestNotification() async throws {
        if let sendError { throw sendError }
        testNotificationCount += 1
    }
}
