import XCTest
@testable import AI_Neural_Gauge

@MainActor
final class AppSettingsTests: XCTestCase {
    func testMuteSuppressesOnlyOneKindForOneHourAndSurvivesReload() {
        let store = TestDefaults()
        let start = Date(timeIntervalSince1970: 1_000)
        var settings = AppSettings(store: store)
        settings.muteAlert(.aiCPU, until: start.addingTimeInterval(3_600))
        settings = AppSettings(store: store)

        XCTAssertTrue(settings.isAlertSuppressed(.aiCPU, at: start.addingTimeInterval(3_599)))
        XCTAssertFalse(settings.isAlertSuppressed(.aiMemory, at: start.addingTimeInterval(3_599)))
        XCTAssertFalse(settings.isAlertSuppressed(.aiCPU, at: start.addingTimeInterval(3_600)))
        XCTAssertTrue(settings.activeAlertSuppressions(at: start.addingTimeInterval(3_600)).isEmpty)
    }

    func testClearingSuppressionRestoresAlertImmediately() {
        let settings = AppSettings(store: TestDefaults())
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
        let settings = AppSettings(store: store)

        XCTAssertTrue(settings.isAlertSuppressed(.aiMemory, at: Date(timeIntervalSince1970: 1_000)))
        XCTAssertFalse(settings.isAlertSuppressed(.aiCPU, at: Date(timeIntervalSince1970: 1_000)))
        XCTAssertEqual(
            store.object(forKey: "alertSuppressionExpirations") as? [String: Double],
            [GaugeAlertKind.aiMemory.rawValue: 4_600]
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
        XCTAssertEqual(settings.alertThresholds.cooldownSeconds, 15 * 60)
    }

    func testMenuBarDefaultsToCompactMemory() {
        let settings = AppSettings(store: TestDefaults())

        XCTAssertEqual(settings.menuBarDisplayMode, .compact)
        XCTAssertEqual(settings.menuBarMetric, .aiMemory)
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
