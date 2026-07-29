import XCTest
import UserNotifications
@testable import AI_Neural_Gauge

@MainActor
final class AppShellTests: XCTestCase {
    func testInitialModelIsUnavailableAndDoesNotRequestDashboard() {
        let model = AppModel()
        XCTAssertEqual(model.presentationState, .unavailable)
        XCTAssertFalse(model.isDashboardRequested)
    }

    func testRequestDashboardIsExplicit() {
        let model = AppModel()
        model.requestDashboard()
        XCTAssertTrue(model.isDashboardRequested)
    }

    func testEnablingNotificationsDuringAPersistentConditionDeliversItsFirstAlert() async {
        let settings = AppSettings(store: AppModelTestDefaults([
            "notificationsEnabled": false,
            "cpuSustainedSeconds": 1
        ]))
        let service = AppModelNotificationService(status: .authorized)
        let notificationController = NotificationController(service: service)
        let model = AppModel(
            monitoringService: MonitoringService(automaticallyStarts: false),
            settings: settings,
            notificationController: notificationController
        )
        let start = Date(timeIntervalSinceReferenceDate: 1_000)

        model.evaluateAlert(after: .appModelFixture(aiCPUPercent: 90, timestamp: start))
        model.evaluateAlert(after: .appModelFixture(aiCPUPercent: 90, timestamp: start.addingTimeInterval(1)))

        settings.notificationsEnabled = true
        model.evaluateAlert(after: .appModelFixture(aiCPUPercent: 90, timestamp: start.addingTimeInterval(2)))
        model.evaluateAlert(after: .appModelFixture(aiCPUPercent: 90, timestamp: start.addingTimeInterval(3)))
        await Task.yield()

        XCTAssertEqual(service.sentAlerts.map(\.kind), [.aiCPU])
    }

    func testStaleProcessSampleRestartsSustainedAlertTiming() {
        assertInvalidProcessSampleRestartsSustainedAlertTiming(
            .stale(message: "ps timed out")
        )
    }

    func testUnavailableProcessSampleRestartsSustainedAlertTiming() {
        assertInvalidProcessSampleRestartsSustainedAlertTiming(
            .unavailable(message: "ps exited 1")
        )
    }

    private func assertInvalidProcessSampleRestartsSustainedAlertTiming(
        _ processMetricAvailability: ProcessMetricAvailability
    ) {
        let settings = AppSettings(store: AppModelTestDefaults([
            "notificationsEnabled": true,
            "cpuSustainedSeconds": 60
        ]))
        let notificationController = NotificationController(
            service: AppModelNotificationService(status: .authorized)
        )
        let model = AppModel(
            monitoringService: MonitoringService(automaticallyStarts: false),
            settings: settings,
            notificationController: notificationController
        )
        let start = Date(timeIntervalSinceReferenceDate: 1_000)

        model.evaluateAlert(after: .appModelFixture(aiCPUPercent: 90, timestamp: start))
        model.evaluateAlert(
            after: .appModelFixture(
                aiCPUPercent: 90,
                timestamp: start.addingTimeInterval(59),
                processMetricAvailability: processMetricAvailability
            )
        )
        model.evaluateAlert(
            after: .appModelFixture(
                aiCPUPercent: 90,
                timestamp: start.addingTimeInterval(61)
            )
        )

        XCTAssertNil(model.lastAlert)

        model.evaluateAlert(
            after: .appModelFixture(
                aiCPUPercent: 90,
                timestamp: start.addingTimeInterval(120)
            )
        )
        XCTAssertNil(model.lastAlert)

        model.evaluateAlert(
            after: .appModelFixture(
                aiCPUPercent: 90,
                timestamp: start.addingTimeInterval(121)
            )
        )
        XCTAssertEqual(model.lastAlert?.kind, .aiCPU)
    }
}

private final class AppModelTestDefaults: AppSettingsStore {
    private var values: [String: Any]

    init(_ values: [String: Any]) {
        self.values = values
    }

    func object(forKey key: String) -> Any? { values[key] }
    func set(_ value: Any?, forKey key: String) { values[key] = value }
}

@MainActor
private final class AppModelNotificationService: NotificationServicing {
    let status: UNAuthorizationStatus
    private(set) var sentAlerts: [GaugeAlert] = []

    init(status: UNAuthorizationStatus) {
        self.status = status
    }

    func authorizationStatus() async -> UNAuthorizationStatus { status }
    func requestAuthorization() async throws -> Bool { status == .authorized }
    func send(_ alert: GaugeAlert) async throws { sentAlerts.append(alert) }
}

private extension DashboardSnapshot {
    static func appModelFixture(
        aiCPUPercent: Double,
        timestamp: Date,
        processMetricAvailability: ProcessMetricAvailability = .available
    ) -> DashboardSnapshot {
        DashboardSnapshot(
            timestamp: timestamp,
            isAvailable: true,
            health: SystemHealthSnapshot(
                timestamp: timestamp,
                systemCPUPercent: nil,
                perCoreCPUPercent: [],
                availableMemoryBytes: nil,
                memoryPressure: .normal,
                swapUsedBytes: nil,
                thermalState: .nominal,
                powerSource: .ac,
                isLowPowerModeEnabled: false,
                batteryChargePercent: nil
            ),
            aiCPUPercent: aiCPUPercent,
            aiMemoryBytes: 0,
            leadingAIApplicationName: nil,
            hasActiveLocalModel: false,
            processMetricAvailability: processMetricAvailability
        )
    }
}
