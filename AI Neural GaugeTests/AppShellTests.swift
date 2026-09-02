import XCTest
import UserNotifications
@testable import AI_Neural_Gauge

@MainActor
final class AppShellTests: XCTestCase {
    func testAbsentOptionalBackendIsNeutral() {
        let item = SetupDiagnosticItem.backend(.ollama, diagnostic: .notRunning)

        XCTAssertEqual(item.severity, .neutral)
        XCTAssertEqual(item.detail, "Ollama is not running. Core monitoring still works.")
    }

    func testUnavailableCoreMonitoringRequiresAttentionWithoutZeroValues() {
        let item = SetupDiagnosticItem.core(.unavailable)

        XCTAssertEqual(item.severity, .attention)
        XCTAssertFalse(item.detail.contains("0%"))
    }

    func testLocalAIActivityDiagnosticsCountOnlyUnavailableAndRejectedStatesAsIssues() {
        XCTAssertTrue(AdvancedDiagnosticsIssueSummary.localAIActivityIsIssue(.unavailable))
        XCTAssertTrue(
            AdvancedDiagnosticsIssueSummary.localAIActivityIsIssue(
                .available(activeCount: 0, recentCount: 0, rejectedCount: 1)
            )
        )
        XCTAssertFalse(AdvancedDiagnosticsIssueSummary.localAIActivityIsIssue(.notConfigured))
        XCTAssertFalse(AdvancedDiagnosticsIssueSummary.localAIActivityIsIssue(.disabled))
        XCTAssertFalse(
            AdvancedDiagnosticsIssueSummary.localAIActivityIsIssue(
                .available(activeCount: 0, recentCount: 0, rejectedCount: 0)
            ),
            "No recent app report is neutral rather than a diagnostics issue"
        )
    }

    func testOptionalNotificationAndLaunchAtLoginStatesRemainNeutral() {
        XCTAssertEqual(
            SetupDiagnosticItem.notifications(.blocked).severity,
            .neutral
        )
        XCTAssertEqual(
            SetupDiagnosticItem.launchAtLogin(.requiresApproval).severity,
            .neutral
        )
    }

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

        XCTAssertEqual(copied, .copied)
        XCTAssertEqual(pasteboard.currentString, "AI Neural Gauge: 0.3.2 (5)\nReview this text before sharing it.")
        XCTAssertEqual(pasteboard.restoreCount, 0)
    }

    func testIncompleteClipboardSnapshotRefusesMutation() {
        let previous = ClipboardItemSnapshot(representations: [
            "public.utf8-plain-text": Data("keep me".utf8)
        ])
        let pasteboard = TestDiagnosticsPasteboard(
            items: [previous],
            snapshotSucceeds: false
        )

        let result = DiagnosticsClipboardWriter.write("replacement", to: pasteboard)

        XCTAssertEqual(result, .currentClipboardUnavailable)
        XCTAssertEqual(pasteboard.items, [previous])
        XCTAssertEqual(pasteboard.replaceCount, 0)
        XCTAssertEqual(
            result.userMessage,
            "Diagnostics could not be copied because the current clipboard could not be safely preserved."
        )
    }

    func testDestructiveCopyFailureWithSuccessfulRestoreReportsRestored() {
        let previous = ClipboardItemSnapshot(representations: [
            "public.utf8-plain-text": Data("keep me".utf8),
            "public.html": Data("<strong>keep me</strong>".utf8)
        ])
        let pasteboard = TestDiagnosticsPasteboard(
            items: [previous],
            replacementSucceeds: false
        )

        let copied = DiagnosticsClipboardWriter.write("replacement", to: pasteboard)

        XCTAssertEqual(copied, .writeFailedAndRestored)
        XCTAssertEqual(pasteboard.items, [previous])
        XCTAssertEqual(pasteboard.restoreCount, 1)
        XCTAssertEqual(
            copied.userMessage,
            "Diagnostics could not be copied. Your previous clipboard contents were restored."
        )
    }

    func testDestructiveCopyFailureWithFailedRestoreReportsClipboardLoss() {
        let previous = ClipboardItemSnapshot(representations: [
            "public.utf8-plain-text": Data("keep me".utf8)
        ])
        let pasteboard = TestDiagnosticsPasteboard(
            items: [previous],
            replacementSucceeds: false,
            restorationSucceeds: false
        )

        let result = DiagnosticsClipboardWriter.write("replacement", to: pasteboard)

        XCTAssertEqual(result, .writeFailedAndRestoreFailed)
        XCTAssertTrue(pasteboard.items.isEmpty)
        XCTAssertEqual(pasteboard.restoreCount, 1)
        XCTAssertEqual(
            result.userMessage,
            "Diagnostics could not be copied, and the previous clipboard contents could not be restored."
        )
    }

    func testEveryPresetAndResetConfirmationNamesEveryPreferenceChanged() {
        let cases: [(name: String, preset: AlertPreset, expected: String)] = [
            (
                "Quiet preset",
                .quiet,
                "AI CPU: 90%\nAI memory: 7 GB\nAI CPU sustained for: 5 minutes\nAI memory sustained for: 5 minutes\nNotify for serious thermal state: On\nNotify for critical memory pressure: On\nCooldown: 30 minutes"
            ),
            (
                "Balanced preset",
                .balanced,
                "AI CPU: 80%\nAI memory: 4 GB\nAI CPU sustained for: 1 minute\nAI memory sustained for: 1 minute\nNotify for serious thermal state: On\nNotify for critical memory pressure: On\nCooldown: 15 minutes"
            ),
            (
                "Sensitive preset",
                .sensitive,
                "AI CPU: 60%\nAI memory: 4 GB\nAI CPU sustained for: 30 seconds\nAI memory sustained for: 30 seconds\nNotify for serious thermal state: On\nNotify for critical memory pressure: On\nCooldown: 5 minutes"
            ),
            (
                "Balanced reset",
                .balanced,
                "AI CPU: 80%\nAI memory: 4 GB\nAI CPU sustained for: 1 minute\nAI memory sustained for: 1 minute\nNotify for serious thermal state: On\nNotify for critical memory pressure: On\nCooldown: 15 minutes"
            )
        ]

        for testCase in cases {
            let values = AlertPresetCalculator.values(
                for: testCase.preset,
                physicalMemoryBytes: 16_000_000_000
            )
            XCTAssertEqual(
                AlertPresetConfirmationText.message(for: values),
                testCase.expected,
                testCase.name
            )
        }
    }

    func testPresetConfirmationDisclosesWhenAdditionalPreferencesWillBeDisabled() {
        let values = AlertPresetValues(
            cpuPercent: 70,
            memoryBytes: 3_000_000_000,
            cpuSustainedSeconds: 30,
            memorySustainedSeconds: 60,
            notifySeriousThermal: false,
            notifyCriticalMemoryPressure: false,
            cooldownSeconds: 300
        )

        let message = AlertPresetConfirmationText.message(for: values)

        XCTAssertTrue(message.contains("AI CPU sustained for: 30 seconds"))
        XCTAssertTrue(message.contains("AI memory sustained for: 1 minute"))
        XCTAssertTrue(message.contains("Notify for serious thermal state: Off"))
        XCTAssertTrue(message.contains("Notify for critical memory pressure: Off"))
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

    func testLocalAIActivityPreferenceUpdatesSharedControllerAndWakeObservation() async {
        let settings = AppSettings(store: AppModelTestDefaults(["localAIActivityEnabled": true]))
        let reader = AppModelLocalAIActivityReader()
        let controller = LocalAIActivitySourceController(reader: reader, enabled: true)
        let observer = AppModelWakeObserver()
        let model = AppModel(
            monitoringService: MonitoringService(automaticallyStarts: false),
            settings: settings,
            localAIActivityController: controller,
            localAIActivityWakeObserver: observer,
            localAIActivityConfigurationEnabled: true
        )
        await observer.waitForStarts(1)

        XCTAssertTrue(model.localAIActivityController === controller)
        let initiallyEnabled = await controller.isWakeObservationEnabled()
        XCTAssertTrue(initiallyEnabled)

        settings.localAIActivityEnabled = false
        await observer.waitForStops(1)
        let disabledSnapshot = await controller.sample(now: .now)
        XCTAssertEqual(disabledSnapshot, .disabled)

        settings.localAIActivityEnabled = true
        await observer.waitForStarts(2)
        let reenabled = await controller.isWakeObservationEnabled()
        XCTAssertTrue(reenabled)
        XCTAssertEqual(observer.startCount, 2)
    }

    func testSetLocalAIActivityEnabledPersistsPreferenceAndDelegatesToSharedControllerLifecycle() async {
        let settings = AppSettings(store: AppModelTestDefaults(["localAIActivityEnabled": true]))
        let reader = AppModelLocalAIActivityReader()
        let controller = LocalAIActivitySourceController(reader: reader, enabled: true)
        let observer = AppModelWakeObserver()
        let model = AppModel(
            monitoringService: MonitoringService(automaticallyStarts: false),
            settings: settings,
            localAIActivityController: controller,
            localAIActivityWakeObserver: observer,
            localAIActivityConfigurationEnabled: true
        )
        await observer.waitForStarts(1)

        await model.setLocalAIActivityEnabled(false)

        XCTAssertFalse(settings.localAIActivityEnabled)
        let disabledSnapshot = await controller.sample(now: .now)
        XCTAssertEqual(disabledSnapshot, .disabled)
        XCTAssertEqual(reader.scanCount, 0)
        XCTAssertGreaterThanOrEqual(observer.stopCount, 1)
    }

    func testClearRecentLocalAIActivityDelegatesToSharedControllerAndRefreshesSnapshot() async {
        let reader = AppModelLocalAIActivityReader(
            clearResult: .init(removedCount: 2, failedCount: 1)
        )
        let controller = LocalAIActivitySourceController(reader: reader, enabled: true)
        let collector = AppModelRefreshCollector()
        let monitoringService = MonitoringService(
            collector: collector,
            automaticallyStarts: false
        )
        let model = AppModel(
            monitoringService: monitoringService,
            settings: AppSettings(store: AppModelTestDefaults(["localAIActivityEnabled": true])),
            localAIActivityController: controller
        )

        let result = await model.clearRecentLocalAIActivity()
        let forceWorkloadsValues = await collector.forceWorkloadsValues

        XCTAssertEqual(result, .init(removedCount: 2, failedCount: 1))
        XCTAssertEqual(reader.clearCount, 1)
        XCTAssertEqual(forceWorkloadsValues, [true])
    }

    func testExplicitConfigurationDisableStopsWakeAndReaderDespiteEnabledPreference() async {
        let settings = AppSettings(store: AppModelTestDefaults(["localAIActivityEnabled": true]))
        let reader = AppModelLocalAIActivityReader()
        let controller = LocalAIActivitySourceController(reader: reader, enabled: true)
        let observer = AppModelWakeObserver()
        let model = AppModel(
            monitoringService: MonitoringService(automaticallyStarts: false),
            settings: settings,
            localAIActivityController: controller,
            localAIActivityWakeObserver: observer,
            localAIActivityConfigurationEnabled: false
        )

        await observer.waitForStops(1)

        XCTAssertTrue(model.localAIActivityController === controller)
        let snapshot = await controller.sample(now: .now)
        XCTAssertEqual(snapshot, .disabled)
        XCTAssertEqual(reader.scanCount, 0)
        XCTAssertEqual(observer.startCount, 0)
    }

    func testRootCompositionSharesControllerAcrossCollectorModelWakeAndSettings() async {
        let settings = AppSettings(store: AppModelTestDefaults(["localAIActivityEnabled": true]))
        let center = CompositionNotificationCenter()
        let reader = AppModelLocalAIActivityReader()
        let composition = LocalAIActivityAppComposition(
            configuration: LocalAIActivityConfiguration(
                groupIdentifier: "group.test-only.local-ai-activity",
                wakeNotificationName: Notification.Name("test.local-ai-activity.rescan"),
                isEnabled: true
            ),
            settings: settings,
            notificationCenter: center,
            readerFactory: { _ in reader }
        )
        let collector = composition.makeSnapshotCollector()
        let model = composition.makeAppModel(
            monitoringService: MonitoringService(automaticallyStarts: false)
        )

        await fulfillment(of: [center.registrationExpectation], timeout: 1)

        XCTAssertTrue(collector.localAIActivityController === composition.localAIActivityController)
        XCTAssertTrue(model.localAIActivityController === composition.localAIActivityController)
        XCTAssertTrue(model.localAIActivityWakeObserver === composition.localAIActivityWakeObserver)
        XCTAssertTrue(model.settings === settings)

        settings.localAIActivityEnabled = false
        await fulfillment(of: [center.removalExpectation], timeout: 1)

        let disabled = await composition.localAIActivityController.sample(now: .now)
        XCTAssertEqual(disabled, .disabled)
        XCTAssertEqual(center.registeredNames, [Notification.Name("test.local-ai-activity.rescan")])
        XCTAssertEqual(center.activeRegistrationCount, 0)
    }

    func testRootCompositionWithoutIdentifierOrWakeNameCreatesNoReaderOrObserverToken() async {
        let settings = AppSettings(store: AppModelTestDefaults(["localAIActivityEnabled": true]))
        let center = CompositionNotificationCenter()
        let readerFactoryCalls = LockedWakeCounterForComposition()
        let composition = LocalAIActivityAppComposition(
            configuration: LocalAIActivityConfiguration(
                groupIdentifier: nil,
                wakeNotificationName: nil,
                isEnabled: true
            ),
            settings: settings,
            notificationCenter: center,
            readerFactory: { _ in
                readerFactoryCalls.increment()
                return AppModelLocalAIActivityReader()
            }
        )
        let collector = composition.makeSnapshotCollector()
        let model = composition.makeAppModel(
            monitoringService: MonitoringService(automaticallyStarts: false)
        )

        await Task.yield()

        let snapshot = await composition.localAIActivityController.sample(now: .now)
        XCTAssertEqual(snapshot, .notConfigured)
        XCTAssertEqual(readerFactoryCalls.value, 0)
        XCTAssertTrue(collector.localAIActivityController === composition.localAIActivityController)
        XCTAssertTrue(model.localAIActivityController === composition.localAIActivityController)
        XCTAssertTrue(center.registeredNames.isEmpty)
        XCTAssertEqual(center.activeRegistrationCount, 0)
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

    func testUITestNotificationStatusParsesOnlyExactLaunchValues() {
        XCTAssertEqual(
            NotificationController.uiTestAuthorizationStatus(
                arguments: ["app", "--ui-test-notification-status", "notDetermined"]
            ),
            .notDetermined
        )
        XCTAssertEqual(
            NotificationController.uiTestAuthorizationStatus(
                arguments: ["app", "--ui-test-notification-status", "denied"]
            ),
            .denied
        )
        XCTAssertEqual(
            NotificationController.uiTestAuthorizationStatus(
                arguments: ["app", "--ui-test-notification-status", "authorized"]
            ),
            .authorized
        )
        XCTAssertNil(
            NotificationController.uiTestAuthorizationStatus(arguments: ["app"]),
            "Production launches without the fixture argument must continue using the system notification service."
        )
    }

    func testUnknownOrMissingUITestNotificationValueFailsSafeToNotDetermined() {
        XCTAssertEqual(
            NotificationController.uiTestAuthorizationStatus(
                arguments: ["app", "--ui-test-notification-status", "provisional"]
            ),
            .notDetermined
        )
        XCTAssertEqual(
            NotificationController.uiTestAuthorizationStatus(
                arguments: ["app", "--ui-test-notification-status"]
            ),
            .notDetermined
        )
    }

    func testUITestSettingsSuiteSelectsDeterministicPresetMemoryWithoutChangingProductionMemory() {
        let productionMemory: Int64 = 25_769_803_776
        XCTAssertEqual(
            AppSettings.physicalMemoryBytes(
                arguments: ["app"],
                productionValue: productionMemory
            ),
            productionMemory
        )
        XCTAssertEqual(
            AppSettings.physicalMemoryBytes(
                arguments: [
                    "app",
                    "--ui-test-settings-suite",
                    "com.scottray.ai-neural-gauge.uitests.00000000-0000-0000-0000-000000000000"
                ],
                productionValue: productionMemory
            ),
            16_000_000_000
        )
        XCTAssertEqual(
            AppSettings.physicalMemoryBytes(
                arguments: ["app", "--ui-test-settings-suite", "not-approved"],
                productionValue: productionMemory
            ),
            productionMemory
        )
    }

    func testUITestWindowRequestsAreExplicitAndDeterministic() {
        XCTAssertNil(UITestWindowRequest(arguments: ["app"]))
        XCTAssertEqual(UITestWindowRequest(arguments: ["app", "--ui-test-open-dashboard"]), .dashboard)
        XCTAssertEqual(UITestWindowRequest(arguments: ["app", "--ui-test-open-about"]), .about)
        XCTAssertEqual(UITestWindowRequest(arguments: ["app", "--ui-test-open-setup"]), .setup)
        XCTAssertEqual(UITestWindowRequest(arguments: ["app", "--ui-test-alert-fixture"]), .alertFixture)

        XCTAssertNil(UITestWindowRequest.requestedWindowID(arguments: ["app"]))
        XCTAssertEqual(
            UITestWindowRequest.requestedWindowID(arguments: ["app", "--ui-test-open-dashboard"]),
            "dashboard"
        )
        XCTAssertEqual(
            UITestWindowRequest.requestedWindowID(arguments: ["app", "--ui-test-open-about"]),
            "about"
        )
        XCTAssertEqual(
            UITestWindowRequest.requestedWindowID(arguments: ["app", "--ui-test-open-setup"]),
            "setup"
        )
        XCTAssertEqual(
            UITestWindowRequest.requestedWindowID(arguments: ["app", "--ui-test-alert-fixture"]),
            "dashboard"
        )
    }

    func testInjectedNotificationActionsStayInMemoryAndExposeFixtureConfirmation() async {
        let service = UITestNotificationService(status: .authorized)
        var openCount = 0
        let controller = NotificationController(
            service: service,
            openNotificationSettings: {
                openCount += 1
                return true
            },
            fixtureMessages: .init(
                openedSettings: "Notification Settings opening was handled by the UI test fixture.",
                sentTestNotification: "Test notification was handled by the UI test fixture."
            )
        )

        controller.openNotificationSettings()
        XCTAssertEqual(openCount, 1)
        XCTAssertEqual(
            controller.actionConfirmationMessage,
            "Notification Settings opening was handled by the UI test fixture."
        )

        let sent = await controller.sendTestNotification()
        XCTAssertTrue(sent)
        XCTAssertEqual(service.testNotificationCount, 1)
        XCTAssertEqual(
            controller.actionConfirmationMessage,
            "Test notification was handled by the UI test fixture."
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
    let snapshotSucceeds: Bool
    let replacementSucceeds: Bool
    let restorationSucceeds: Bool
    private(set) var replaceCount = 0
    private(set) var restoreCount = 0

    init(
        items: [ClipboardItemSnapshot],
        snapshotSucceeds: Bool = true,
        replacementSucceeds: Bool = true,
        restorationSucceeds: Bool = true
    ) {
        self.items = items
        self.snapshotSucceeds = snapshotSucceeds
        self.replacementSucceeds = replacementSucceeds
        self.restorationSucceeds = restorationSucceeds
    }

    var currentString: String? {
        guard let data = items.first?.representations["public.utf8-plain-text"] else { return nil }
        return String(data: data, encoding: .utf8)
    }

    func snapshot() -> [ClipboardItemSnapshot]? {
        snapshotSucceeds ? items : nil
    }

    func replace(with string: String) -> Bool {
        replaceCount += 1
        items = []
        guard replacementSucceeds else { return false }
        items = [ClipboardItemSnapshot(representations: [
            "public.utf8-plain-text": Data(string.utf8)
        ])]
        return true
    }

    func restore(_ snapshot: [ClipboardItemSnapshot]) -> Bool {
        restoreCount += 1
        guard restorationSucceeds else { return false }
        items = snapshot
        return true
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

private final class AppModelLocalAIActivityReader: LocalAIActivityLedgerReading, @unchecked Sendable {
    private let lock = NSLock()
    private var storedScanCount = 0
    private var storedClearCount = 0
    private let clearResult: LocalAIActivityClearResult
    var scanCount: Int { lock.withLock { storedScanCount } }
    var clearCount: Int { lock.withLock { storedClearCount } }

    init(clearResult: LocalAIActivityClearResult = .init(removedCount: 0, failedCount: 0)) {
        self.clearResult = clearResult
    }

    func scan(now: Date) -> LocalAIActivityLedgerSnapshot {
        lock.withLock { storedScanCount += 1 }
        return .init(
            active: [],
            recent: [],
            state: .available(activeCount: 0, recentCount: 0, rejectedCount: 0),
            validationCounts: [:]
        )
    }

    func clearRecent(now: Date) -> LocalAIActivityClearResult {
        lock.withLock { storedClearCount += 1 }
        return clearResult
    }
}

private actor AppModelRefreshCollector: SnapshotCollecting {
    private(set) var forceWorkloadsValues: [Bool] = []

    func collect(forceWorkloads: Bool) -> DashboardSnapshot {
        forceWorkloadsValues.append(forceWorkloads)
        return .unavailable
    }
}

private final class AppModelWakeObserver: LocalAIActivityWakeObserving, @unchecked Sendable {
    private let lock = NSLock()
    private var storedStartCount = 0
    private var storedStopCount = 0
    private var startWaiters: [(count: Int, continuation: CheckedContinuation<Void, Never>)] = []
    private var stopWaiters: [(count: Int, continuation: CheckedContinuation<Void, Never>)] = []

    var startCount: Int { lock.withLock { storedStartCount } }
    var stopCount: Int { lock.withLock { storedStopCount } }

    func start(onWake: @escaping @Sendable () -> Void) {
        let continuations = lock.withLock { () -> [CheckedContinuation<Void, Never>] in
            storedStartCount += 1
            let ready = startWaiters.filter { $0.count <= storedStartCount }.map(\.continuation)
            startWaiters.removeAll { $0.count <= storedStartCount }
            return ready
        }
        continuations.forEach { $0.resume() }
    }

    func stop() {
        let continuations = lock.withLock { () -> [CheckedContinuation<Void, Never>] in
            storedStopCount += 1
            let ready = stopWaiters.filter { $0.count <= storedStopCount }.map(\.continuation)
            stopWaiters.removeAll { $0.count <= storedStopCount }
            return ready
        }
        continuations.forEach { $0.resume() }
    }

    func waitForStarts(_ count: Int) async {
        guard startCount < count else { return }
        await withCheckedContinuation { continuation in
            lock.withLock { startWaiters.append((count, continuation)) }
        }
    }

    func waitForStops(_ count: Int) async {
        let current = lock.withLock { storedStopCount }
        guard current < count else { return }
        await withCheckedContinuation { continuation in
            lock.withLock { stopWaiters.append((count, continuation)) }
        }
    }
}

private final class CompositionNotificationCenter: LocalAIActivityNotificationCenter, @unchecked Sendable {
    private final class Token: NSObject {}

    let registrationExpectation = XCTestExpectation(description: "wake observer registered")
    let removalExpectation = XCTestExpectation(description: "wake observer removed")
    private let lock = NSLock()
    private var registrations: [(token: Token, name: Notification.Name)] = []
    private var storedNames: [Notification.Name] = []

    var registeredNames: [Notification.Name] { lock.withLock { storedNames } }
    var activeRegistrationCount: Int { lock.withLock { registrations.count } }

    func addObserver(
        forName name: Notification.Name,
        using handler: @escaping @Sendable (Notification) -> Void
    ) -> NSObjectProtocol {
        let token = Token()
        lock.withLock {
            registrations.append((token, name))
            storedNames.append(name)
        }
        registrationExpectation.fulfill()
        return token
    }

    func removeObserver(_ token: NSObjectProtocol) {
        lock.withLock { registrations.removeAll { $0.token === token } }
        removalExpectation.fulfill()
    }
}

private final class LockedWakeCounterForComposition: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0

    var value: Int { lock.withLock { count } }
    func increment() { lock.withLock { count += 1 } }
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
