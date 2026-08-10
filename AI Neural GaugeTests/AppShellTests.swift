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

    func testNotificationDisabledStillMaintainsCurrentInlineAlert() async {
        let settings = AppSettings(store: AppModelTestDefaults([
            "notificationsEnabled": false,
            "cpuSustainedSeconds": 1
        ]))
        let service = AppModelNotificationService(status: .authorized)
        let model = AppModel(
            monitoringService: MonitoringService(automaticallyStarts: false),
            settings: settings,
            notificationController: NotificationController(service: service)
        )
        let start = Date(timeIntervalSinceReferenceDate: 1_000)

        model.evaluateAlert(after: .appModelFixture(aiCPUPercent: 90, timestamp: start))
        model.evaluateAlert(after: .appModelFixture(aiCPUPercent: 90, timestamp: start.addingTimeInterval(1)))
        await Task.yield()

        XCTAssertEqual(model.lastAlert?.kind, .aiCPU)
        XCTAssertTrue(service.sentAlerts.isEmpty)
    }

    func testInlineAlertPersistsDuringDeliveryCooldownAndClearsOnRecovery() async {
        let settings = AppSettings(store: AppModelTestDefaults([
            "notificationsEnabled": true,
            "cpuSustainedSeconds": 1,
            "notificationCooldownSeconds": 900
        ]))
        let service = AppModelNotificationService(status: .authorized)
        let model = AppModel(
            monitoringService: MonitoringService(automaticallyStarts: false),
            settings: settings,
            notificationController: NotificationController(service: service)
        )
        let start = Date(timeIntervalSinceReferenceDate: 1_000)

        model.evaluateAlert(after: .appModelFixture(aiCPUPercent: 90, timestamp: start))
        model.evaluateAlert(after: .appModelFixture(aiCPUPercent: 90, timestamp: start.addingTimeInterval(1)))
        model.evaluateAlert(after: .appModelFixture(aiCPUPercent: 90, timestamp: start.addingTimeInterval(2)))
        await Task.yield()

        XCTAssertEqual(model.lastAlert?.kind, .aiCPU)
        XCTAssertEqual(service.sentAlerts.map(\.kind), [.aiCPU])

        model.evaluateAlert(after: .appModelFixture(aiCPUPercent: 0, timestamp: start.addingTimeInterval(3)))
        XCTAssertNil(model.lastAlert)
    }

    func testCriticalSystemAlertEvaluatesWithUnavailableProcessMetrics() async {
        let settings = AppSettings(store: AppModelTestDefaults([
            "notificationsEnabled": true
        ]))
        let service = AppModelNotificationService(status: .authorized)
        let model = AppModel(
            monitoringService: MonitoringService(automaticallyStarts: false),
            settings: settings,
            notificationController: NotificationController(service: service)
        )
        let timestamp = Date(timeIntervalSinceReferenceDate: 1_000)

        model.evaluateAlert(after: .appModelFixture(
            aiCPUPercent: 0,
            timestamp: timestamp,
            processMetricAvailability: .unavailable(message: "ps exited 1"),
            memoryPressure: .critical
        ))
        await Task.yield()

        XCTAssertEqual(model.lastAlert?.kind, .criticalMemoryPressure)
        XCTAssertEqual(service.sentAlerts.map(\.kind), [.criticalMemoryPressure])
    }

    func testMutedKindDoesNotSendWhileOtherKindsRemainEligible() async {
        let start = Date(timeIntervalSinceReferenceDate: 1_000)
        let settings = AppSettings(store: AppModelTestDefaults([
            "notificationsEnabled": true,
            "cpuSustainedSeconds": 1,
            "memorySustainedSeconds": 1
        ]), now: { start })
        let service = AppModelNotificationService(status: .authorized)
        let model = AppModel(
            monitoringService: MonitoringService(automaticallyStarts: false),
            settings: settings,
            notificationController: NotificationController(service: service)
        )
        model.muteAlert(.aiCPU, until: start.addingTimeInterval(3_600))

        model.evaluateAlert(after: .appModelFixture(
            aiCPUPercent: 90,
            aiMemoryBytes: 5_000_000_000,
            timestamp: start
        ))
        model.evaluateAlert(after: .appModelFixture(
            aiCPUPercent: 90,
            aiMemoryBytes: 5_000_000_000,
            timestamp: start.addingTimeInterval(1)
        ))
        await Task.yield()

        XCTAssertEqual(model.lastAlert?.kind, .aiMemory)
        XCTAssertEqual(service.sentAlerts.map(\.kind), [.aiMemory])
    }

    func testPersistentMutedKindDeliversAtExactExpiryWithoutSuppressedCooldownMutation() async {
        let start = Date(timeIntervalSinceReferenceDate: 1_000)
        let settings = AppSettings(store: AppModelTestDefaults([
            "notificationsEnabled": true,
            "cpuSustainedSeconds": 1,
            "notificationCooldownSeconds": 15 * 60
        ]), now: { start })
        let service = AppModelNotificationService(status: .authorized)
        let model = AppModel(
            monitoringService: MonitoringService(automaticallyStarts: false),
            settings: settings,
            notificationController: NotificationController(service: service)
        )
        let expiration = start.addingTimeInterval(3_600)
        model.muteAlert(.aiCPU, until: expiration)

        model.evaluateAlert(after: .appModelFixture(aiCPUPercent: 90, timestamp: start))
        model.evaluateAlert(after: .appModelFixture(
            aiCPUPercent: 90,
            timestamp: expiration.addingTimeInterval(-1)
        ))

        XCTAssertNil(model.lastAlert)
        XCTAssertTrue(service.sentAlerts.isEmpty)

        model.evaluateAlert(after: .appModelFixture(aiCPUPercent: 90, timestamp: expiration))
        await Task.yield()

        XCTAssertEqual(model.lastAlert?.kind, .aiCPU)
        XCTAssertEqual(service.sentAlerts.map(\.kind), [.aiCPU])
    }

    func testMutingCurrentInlineAlertClearsItImmediately() {
        let start = Date(timeIntervalSinceReferenceDate: 1_000)
        let settings = AppSettings(store: AppModelTestDefaults([
            "notificationsEnabled": false,
            "cpuSustainedSeconds": 1
        ]), now: { start })
        let model = AppModel(
            monitoringService: MonitoringService(automaticallyStarts: false),
            settings: settings
        )
        model.evaluateAlert(after: .appModelFixture(aiCPUPercent: 90, timestamp: start))
        model.evaluateAlert(after: .appModelFixture(aiCPUPercent: 90, timestamp: start.addingTimeInterval(1)))
        XCTAssertEqual(model.lastAlert?.kind, .aiCPU)

        model.muteAlert(.aiCPU, until: start.addingTimeInterval(3_600))

        XCTAssertNil(model.lastAlert)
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
        model.evaluateAlert(after: .appModelFixture(aiCPUPercent: 90, timestamp: start.addingTimeInterval(60)))
        XCTAssertEqual(model.lastAlert?.kind, .aiCPU)

        model.evaluateAlert(
            after: .appModelFixture(
                aiCPUPercent: 90,
                timestamp: start.addingTimeInterval(61),
                processMetricAvailability: processMetricAvailability
            )
        )
        model.evaluateAlert(
            after: .appModelFixture(
                aiCPUPercent: 90,
                timestamp: start.addingTimeInterval(62)
            )
        )

        XCTAssertNil(model.lastAlert)

        model.evaluateAlert(
            after: .appModelFixture(
                aiCPUPercent: 90,
                timestamp: start.addingTimeInterval(121)
            )
        )
        XCTAssertNil(model.lastAlert)

        model.evaluateAlert(
            after: .appModelFixture(
                aiCPUPercent: 90,
                timestamp: start.addingTimeInterval(122)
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
        aiMemoryBytes: Int64 = 0,
        timestamp: Date,
        processMetricAvailability: ProcessMetricAvailability = .available,
        memoryPressure: MemoryPressureLevel = .normal,
        thermalState: ThermalState = .nominal
    ) -> DashboardSnapshot {
        DashboardSnapshot(
            timestamp: timestamp,
            isAvailable: true,
            health: SystemHealthSnapshot(
                timestamp: timestamp,
                systemCPUPercent: nil,
                perCoreCPUPercent: [],
                availableMemoryBytes: nil,
                memoryPressure: memoryPressure,
                swapUsedBytes: nil,
                thermalState: thermalState,
                powerSource: .ac,
                isLowPowerModeEnabled: false,
                batteryChargePercent: nil
            ),
            aiCPUPercent: aiCPUPercent,
            aiMemoryBytes: aiMemoryBytes,
            leadingAIApplicationName: nil,
            hasActiveLocalModel: false,
            processMetricAvailability: processMetricAvailability
        )
    }
}
