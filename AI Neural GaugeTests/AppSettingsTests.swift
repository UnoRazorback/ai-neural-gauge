import XCTest
@testable import AI_Neural_Gauge

@MainActor
final class AppSettingsTests: XCTestCase {
    func testMuteSuppressesOnlyOneKindForOneHourAndSurvivesReload() {
        let store = TestDefaults()
        let start = Date(timeIntervalSince1970: 1_000)
        var settings = AppSettings(store: store, now: { start })
        settings.muteAlert(.aiCPU, until: start.addingTimeInterval(3_600))
        settings = AppSettings(store: store, now: { start })

        XCTAssertTrue(settings.isAlertSuppressed(.aiCPU, at: start.addingTimeInterval(3_599)))
        XCTAssertFalse(settings.isAlertSuppressed(.aiMemory, at: start.addingTimeInterval(3_599)))
        XCTAssertFalse(settings.isAlertSuppressed(.aiCPU, at: start.addingTimeInterval(3_600)))
        XCTAssertTrue(settings.activeAlertSuppressions(at: start.addingTimeInterval(3_600)).isEmpty)
    }

    func testClearingSuppressionRestoresAlertImmediately() {
        let now = Date(timeIntervalSince1970: 1_000)
        let settings = AppSettings(store: TestDefaults(), now: { now })
        settings.muteAlert(.seriousThermal, until: Date(timeIntervalSince1970: 4_600))
        settings.clearAlertSuppression(.seriousThermal)

        XCTAssertFalse(settings.isAlertSuppressed(.seriousThermal, at: Date(timeIntervalSince1970: 1_001)))
    }

    func testInvalidStoredSuppressionsAreRemovedDuringLoad() {
        let store = TestDefaults([
            "alertSuppressionExpirations": [
                GaugeAlertKind.aiMemory.rawValue: 4_600.0,
                "unknown": 5_000.0,
                GaugeAlertKind.aiCPU.rawValue: "later"
            ]
        ])
        let settings = AppSettings(
            store: store,
            now: { Date(timeIntervalSince1970: 1_000) }
        )

        XCTAssertTrue(settings.isAlertSuppressed(.aiMemory, at: Date(timeIntervalSince1970: 1_000)))
        XCTAssertFalse(settings.isAlertSuppressed(.aiCPU, at: Date(timeIntervalSince1970: 1_000)))
        XCTAssertEqual(
            store.object(forKey: "alertSuppressionExpirations") as? [String: Double],
            [GaugeAlertKind.aiMemory.rawValue: 4_600]
        )
    }

    func testExpiredSuppressionsArePrunedFromBackingStoreDuringLoad() {
        let store = TestDefaults([
            "alertSuppressionExpirations": [
                GaugeAlertKind.aiCPU.rawValue: 999.0,
                GaugeAlertKind.aiMemory.rawValue: 1_100.0
            ]
        ])

        let settings = AppSettings(
            store: store,
            now: { Date(timeIntervalSince1970: 1_000) }
        )

        XCTAssertFalse(settings.isAlertSuppressed(.aiCPU, at: Date(timeIntervalSince1970: 1_000)))
        XCTAssertEqual(
            store.object(forKey: "alertSuppressionExpirations") as? [String: Double],
            [GaugeAlertKind.aiMemory.rawValue: 1_100]
        )
    }

    func testMuteMutationPrunesSuppressionsThatExpiredAfterLoad() {
        let clock = TestSettingsClock(now: Date(timeIntervalSince1970: 1_000))
        let store = TestDefaults([
            "alertSuppressionExpirations": [
                GaugeAlertKind.aiCPU.rawValue: 1_100.0,
                GaugeAlertKind.aiMemory.rawValue: 1_200.0
            ]
        ])
        let settings = AppSettings(store: store, now: { clock.now })
        clock.now = Date(timeIntervalSince1970: 1_150)

        settings.muteAlert(.seriousThermal, until: Date(timeIntervalSince1970: 1_300))

        XCTAssertEqual(
            store.object(forKey: "alertSuppressionExpirations") as? [String: Double],
            [
                GaugeAlertKind.aiMemory.rawValue: 1_200,
                GaugeAlertKind.seriousThermal.rawValue: 1_300
            ]
        )
    }

    func testClearMutationPrunesSuppressionsThatExpiredAfterLoad() {
        let clock = TestSettingsClock(now: Date(timeIntervalSince1970: 1_000))
        let store = TestDefaults([
            "alertSuppressionExpirations": [
                GaugeAlertKind.aiCPU.rawValue: 1_100.0,
                GaugeAlertKind.aiMemory.rawValue: 1_200.0
            ]
        ])
        let settings = AppSettings(store: store, now: { clock.now })
        clock.now = Date(timeIntervalSince1970: 1_150)

        settings.clearAlertSuppression(.seriousThermal)

        XCTAssertEqual(
            store.object(forKey: "alertSuppressionExpirations") as? [String: Double],
            [GaugeAlertKind.aiMemory.rawValue: 1_200]
        )
    }

    func testDocumentedDefaultsAreLoadedWhenStoreIsEmpty() {
        let settings = AppSettings(store: TestDefaults())

        XCTAssertEqual(settings.menuBarMetric, .aiMemory)
        XCTAssertEqual(settings.acRefreshSeconds, 5)
        XCTAssertEqual(settings.batteryRefreshSeconds, 15)
        XCTAssertTrue(settings.adaptOnBattery)
        XCTAssertTrue(settings.adaptForLowPowerMode)
        XCTAssertFalse(settings.notificationsEnabled)
        XCTAssertTrue(settings.localAIActivityEnabled)
        XCTAssertEqual(settings.alertThresholds.cooldownSeconds, 15 * 60)
    }

    func testExplicitLocalAIActivityDisablePersistsAcrossReload() {
        let store = TestDefaults()
        var settings = AppSettings(store: store)

        settings.localAIActivityEnabled = false
        settings = AppSettings(store: store)

        XCTAssertFalse(settings.localAIActivityEnabled)
        XCTAssertEqual(store.object(forKey: "localAIActivityEnabled") as? Bool, false)
    }

    func testMenuBarDefaultsToCompactMemory() {
        let settings = AppSettings(store: TestDefaults())

        XCTAssertEqual(settings.menuBarDisplayMode, .compact)
        XCTAssertEqual(settings.menuBarMetric, .aiMemory)
    }

    func testExplicitUITestSuiteSelectsFreshDefaultsInsteadOfProductionPreferences() {
        let productionStore = TestDefaults([
            "menuBarDisplayMode": "minimal",
            "menuBarMetric": "aiCPU"
        ])
        let isolatedStore = TestDefaults()
        var requestedSuiteName: String?
        let store = AppSettings.launchStore(
            arguments: [
                "/Applications/AI Neural Gauge.app/Contents/MacOS/AI Neural Gauge",
                "--ui-test-settings-suite",
                "com.scottray.ai-neural-gauge.uitests.1234"
            ],
            standardStore: productionStore,
            suiteStore: { suiteName in
                requestedSuiteName = suiteName
                return isolatedStore
            }
        )

        let settings = AppSettings(store: store)
        XCTAssertEqual(requestedSuiteName, "com.scottray.ai-neural-gauge.uitests.1234")
        XCTAssertEqual(settings.menuBarDisplayMode, .compact)
        XCTAssertEqual(settings.menuBarMetric, .aiMemory)
    }

    func testProductionLaunchUsesStandardDefaultsWithoutExplicitUITestArgument() {
        let productionStore = TestDefaults([
            "menuBarDisplayMode": "minimal",
            "menuBarMetric": "aiCPU"
        ])
        var requestedSuite = false
        let store = AppSettings.launchStore(
            arguments: ["/Applications/AI Neural Gauge.app/Contents/MacOS/AI Neural Gauge"],
            standardStore: productionStore,
            suiteStore: { _ in
                requestedSuite = true
                return TestDefaults()
            }
        )

        let settings = AppSettings(store: store)
        XCTAssertFalse(requestedSuite)
        XCTAssertEqual(settings.menuBarDisplayMode, .minimal)
        XCTAssertEqual(settings.menuBarMetric, .aiCPU)
    }

    func testLegacyStateMetricMigratesToCompactMemoryWithoutResettingOtherSettings() {
        let settings = AppSettings(store: TestDefaults([
            "menuBarMetric": "state",
            "batteryRefreshSeconds": 30
        ]))

        XCTAssertEqual(settings.menuBarDisplayMode, .compact)
        XCTAssertEqual(settings.menuBarMetric, .aiMemory)
        XCTAssertEqual(settings.batteryRefreshSeconds, 30)
    }

    func testInvalidDisplayModeFallsBackToCompact() {
        let settings = AppSettings(store: TestDefaults(["menuBarDisplayMode": "wide-open"]))

        XCTAssertEqual(settings.menuBarDisplayMode, .compact)
    }

    func testInvalidIntervalsFallBackToDefaults() {
        let store = TestDefaults(["acRefreshSeconds": -1, "batteryRefreshSeconds": 0])
        let settings = AppSettings(store: store)

        XCTAssertEqual(settings.acRefreshSeconds, 5)
        XCTAssertEqual(settings.batteryRefreshSeconds, 15)
    }

    @MainActor
    func testLegacyTwoSecondACIntervalMigratesToFiveSeconds() {
        let store = MemorySettingsStore(values: ["acRefreshSeconds": 2])
        let settings = AppSettings(store: store)

        XCTAssertEqual(settings.acRefreshSeconds, 5)
    }

    func testChangesArePersistedAndProduceMonitoringConfiguration() {
        let store = TestDefaults()
        let settings = AppSettings(store: store)

        settings.acRefreshSeconds = 15
        settings.batteryRefreshSeconds = 30
        settings.adaptOnBattery = false
        settings.cpuSustainedSeconds = 90
        settings.notificationCooldownSeconds = 30 * 60

        XCTAssertEqual(store.object(forKey: "acRefreshSeconds") as? Int, 15)
        XCTAssertEqual(store.object(forKey: "batteryRefreshSeconds") as? Int, 30)
        XCTAssertEqual(store.object(forKey: "adaptOnBattery") as? Bool, false)
        XCTAssertEqual(settings.refreshSettings.acInterval, .seconds(15))
        XCTAssertEqual(settings.alertThresholds.aiCPUSustainedSeconds, 90)
        XCTAssertEqual(settings.alertThresholds.cooldownSeconds, 30 * 60)
    }

    func testApplyPresetPersistsEveryControlledFieldAndPreservesUncontrolledSettingsAndMutes() {
        let settings = AppSettings(store: TestDefaults())
        settings.notificationsEnabled = true
        settings.acRefreshSeconds = 30
        settings.batteryRefreshSeconds = 5
        settings.adaptOnBattery = false
        settings.adaptForLowPowerMode = false
        settings.muteAlert(.aiCPU, until: .distantFuture)

        settings.apply(.quiet, physicalMemoryBytes: 16_000_000_000)

        XCTAssertEqual(settings.alertThresholds, AlertThresholds(
            aiCPUPercent: 90,
            aiMemoryBytes: 7_000_000_000,
            aiCPUSustainedSeconds: 300,
            aiMemorySustainedSeconds: 300,
            notifySeriousThermal: true,
            notifyCriticalMemoryPressure: true,
            cooldownSeconds: 1_800
        ))
        XCTAssertTrue(settings.notificationsEnabled)
        XCTAssertEqual(settings.acRefreshSeconds, 30)
        XCTAssertEqual(settings.batteryRefreshSeconds, 5)
        XCTAssertFalse(settings.adaptOnBattery)
        XCTAssertFalse(settings.adaptForLowPowerMode)
        XCTAssertTrue(settings.isAlertSuppressed(.aiCPU, at: .now))
    }

    func testApplyingCustomLeavesExistingSettingsUnchanged() {
        let settings = AppSettings(store: TestDefaults())
        settings.aiCPUThresholdPercent = 85
        let existingThresholds = settings.alertThresholds

        settings.apply(.custom, physicalMemoryBytes: 16_000_000_000)

        XCTAssertEqual(settings.alertThresholds, existingThresholds)
    }

    func testApplyingBalancedResetsPresetControlsForCurrentPhysicalMemoryAndPreservesMutes() {
        let settings = AppSettings(store: TestDefaults())
        settings.aiCPUThresholdPercent = 90
        settings.aiMemoryThresholdBytes = 1_000_000_000
        settings.cpuSustainedSeconds = 300
        settings.memorySustainedSeconds = 300
        settings.notifySeriousThermal = false
        settings.notifyCriticalMemoryPressure = false
        settings.notificationCooldownSeconds = 1_800
        settings.muteAlert(.criticalMemoryPressure, until: .distantFuture)

        settings.apply(.balanced, physicalMemoryBytes: 24_000_000_000)

        XCTAssertEqual(settings.alertThresholds, AlertThresholds(
            aiCPUPercent: 80,
            aiMemoryBytes: 6_000_000_000,
            aiCPUSustainedSeconds: 60,
            aiMemorySustainedSeconds: 60,
            notifySeriousThermal: true,
            notifyCriticalMemoryPressure: true,
            cooldownSeconds: 900
        ))
        XCTAssertTrue(settings.isAlertSuppressed(.criticalMemoryPressure, at: .now))
    }
}

private final class TestDefaults: AppSettingsStore {
    private var values: [String: Any]

    init(_ values: [String: Any] = [:]) {
        self.values = values
    }

    func object(forKey key: String) -> Any? {
        values[key]
    }

    func set(_ value: Any?, forKey key: String) {
        values[key] = value
    }
}

private final class MemorySettingsStore: AppSettingsStore {
    private var values: [String: Any]

    init(values: [String: Any] = [:]) {
        self.values = values
    }

    func object(forKey key: String) -> Any? {
        values[key]
    }

    func set(_ value: Any?, forKey key: String) {
        values[key] = value
    }
}

private final class TestSettingsClock {
    var now: Date

    init(now: Date) {
        self.now = now
    }
}
