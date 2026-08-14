import XCTest
import UserNotifications
@testable import AI_Neural_Gauge

@MainActor
final class AppShellTests: XCTestCase {
    func testBlockedNotificationActionsExposeOnlyRecovery() {
        let state = NotificationSettingsPresentation(
            authorization: .blocked,
            preferenceEnabled: true
        )

        XCTAssertEqual(state.primaryAction, .openSystemSettings)
        XCTAssertFalse(state.showsDeliveryToggle)
        XCTAssertFalse(state.showsTestAction)
    }

    func testAuthorizedEnabledShowsToggleAndTest() {
        let state = NotificationSettingsPresentation(
            authorization: .authorized,
            preferenceEnabled: true
        )

        XCTAssertNil(state.primaryAction)
        XCTAssertTrue(state.showsDeliveryToggle)
        XCTAssertTrue(state.showsTestAction)
    }

    func testSuccessfulDiagnosticsCopyReplacesClipboardWithCompleteReport() {
        let previous = ClipboardItemSnapshot(representations: [
            "public.utf8-plain-text": Data("previous".utf8)
        ])
        let pasteboard = TestDiagnosticsPasteboard(
            items: [previous],
            replacementSucceeds: true
        )

        let copied = DiagnosticsClipboardWriter.write(
            "AI Neural Gauge: 0.3.2 (5)\nReview this text before sharing it.",
            to: pasteboard
        )

        XCTAssertTrue(copied)
        XCTAssertEqual(pasteboard.currentString, "AI Neural Gauge: 0.3.2 (5)\nReview this text before sharing it.")
        XCTAssertEqual(pasteboard.restoreCount, 0)
    }

    func testFailedDiagnosticsCopyRestoresEveryPriorClipboardRepresentation() {
        let previous = ClipboardItemSnapshot(representations: [
            "public.utf8-plain-text": Data("keep me".utf8),
            "public.html": Data("<strong>keep me</strong>".utf8)
        ])
        let pasteboard = TestDiagnosticsPasteboard(
            items: [previous],
            replacementSucceeds: false
        )

        let copied = DiagnosticsClipboardWriter.write("replacement", to: pasteboard)

        XCTAssertFalse(copied)
        XCTAssertEqual(pasteboard.items, [previous])
        XCTAssertEqual(pasteboard.restoreCount, 1)
    }

    func testBalancedPresetConfirmationNamesEveryValueThatWillChange() {
        let values = AlertPresetCalculator.values(
            for: .balanced,
            physicalMemoryBytes: 16_000_000_000
        )

        XCTAssertEqual(
            AlertPresetConfirmationText.message(for: values),
            "AI CPU: 80%\nAI memory: 4 GB\nSustained duration: 1 minute\nCooldown: 15 minutes"
        )
    }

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

    func testEffectiveNotificationDeliveryRequiresAppIntentAndSystemAuthorization() async {
        let settings = AppSettings(store: AppModelTestDefaults(["notificationsEnabled": true]))
        let model = AppModel(
            monitoringService: MonitoringService(automaticallyStarts: false),
            settings: settings,
            notificationController: NotificationController(
                service: AppModelNotificationService(status: .denied)
            )
        )

        await model.refreshNotificationAuthorization()

        XCTAssertFalse(model.effectiveNotificationDelivery)
        XCTAssertTrue(settings.notificationsEnabled)
    }

    func testDeclinedFirstAuthorizationDoesNotEnableDeliveryPreference() async {
        let settings = AppSettings(store: AppModelTestDefaults(["notificationsEnabled": false]))
        let service = AppModelNotificationService(status: .notDetermined, requestResult: false)
        service.statusAfterRequest = .denied
        let model = AppModel(
            monitoringService: MonitoringService(automaticallyStarts: false),
            settings: settings,
            notificationController: NotificationController(service: service)
        )

        await model.requestNotificationAuthorization()

        XCTAssertFalse(settings.notificationsEnabled)
        XCTAssertFalse(model.effectiveNotificationDelivery)
    }

    func testNotificationSettingsUsesSpecificPaneWithoutSystemSettingsFallback() {
        var openedURL: URL?

        let opened = PermissionSettingsLink.openNotifications(
            open: { url in
                openedURL = url
                return true
            },
            openSystemSettings: {
                XCTFail("System Settings fallback should not be used when the deep link opens")
                return false
            }
        )

        XCTAssertTrue(opened)
        XCTAssertEqual(
            openedURL?.absoluteString,
            "x-apple.systempreferences:com.apple.Notifications-Settings.extension"
        )
    }

    func testNotificationSettingsFallsBackThroughInjectedOpener() {
        var fallbackCount = 0

        let opened = PermissionSettingsLink.openNotifications(
            open: { _ in false },
            openSystemSettings: {
                fallbackCount += 1
                return true
            }
        )

        XCTAssertTrue(opened)
        XCTAssertEqual(fallbackCount, 1)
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

        await model.refreshNotificationAuthorization()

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

        await model.refreshNotificationAuthorization()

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

        await model.refreshNotificationAuthorization()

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

        await model.refreshNotificationAuthorization()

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

        await model.refreshNotificationAuthorization()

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

        await model.refreshNotificationAuthorization()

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

@MainActor
private final class TestDiagnosticsPasteboard: DiagnosticsPasteboard {
    var items: [ClipboardItemSnapshot]
    let replacementSucceeds: Bool
    private(set) var restoreCount = 0

    init(items: [ClipboardItemSnapshot], replacementSucceeds: Bool) {
        self.items = items
        self.replacementSucceeds = replacementSucceeds
    }

    var currentString: String? {
        guard let data = items.first?.representations["public.utf8-plain-text"] else { return nil }
        return String(data: data, encoding: .utf8)
    }

    func snapshot() -> [ClipboardItemSnapshot] {
        items
    }

    func replace(with string: String) -> Bool {
        items = []
        guard replacementSucceeds else { return false }
        items = [ClipboardItemSnapshot(representations: [
            "public.utf8-plain-text": Data(string.utf8)
        ])]
        return true
    }

    func restore(_ snapshot: [ClipboardItemSnapshot]) {
        restoreCount += 1
        items = snapshot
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
    var status: UNAuthorizationStatus
    var statusAfterRequest: UNAuthorizationStatus?
    var requestResult: Bool
    private(set) var sentAlerts: [GaugeAlert] = []

    init(status: UNAuthorizationStatus, requestResult: Bool? = nil) {
        self.status = status
        self.requestResult = requestResult ?? (status == .authorized)
    }

    func authorizationStatus() async -> UNAuthorizationStatus { status }
    func requestAuthorization() async throws -> Bool {
        if let statusAfterRequest { status = statusAfterRequest }
        return requestResult
    }
    func send(_ alert: GaugeAlert) async throws { sentAlerts.append(alert) }
    func sendTestNotification() async throws {}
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
