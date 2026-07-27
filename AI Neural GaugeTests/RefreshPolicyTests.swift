import XCTest
@testable import AI_Neural_Gauge

final class RefreshPolicyTests: XCTestCase {
    func testACPowerUsesACInterval() {
        let settings = RefreshSettings(
            acInterval: .seconds(5),
            batteryInterval: .seconds(15),
            adaptOnBattery: true,
            adaptForLowPowerMode: true
        )

        XCTAssertEqual(
            RefreshPolicy.interval(
                settings: settings,
                health: .fixture(powerSource: .ac),
                paused: false
            ),
            .seconds(5)
        )
    }

    func testBatteryUsesBatteryIntervalWhenAdaptationIsEnabled() {
        let settings = RefreshSettings(
            acInterval: .seconds(5),
            batteryInterval: .seconds(15),
            adaptOnBattery: true,
            adaptForLowPowerMode: true
        )

        XCTAssertEqual(
            RefreshPolicy.interval(
                settings: settings,
                health: .fixture(powerSource: .battery),
                paused: false
            ),
            .seconds(15)
        )
    }

    func testLowPowerModeUsesBatteryInterval() {
        let settings = RefreshSettings(
            acInterval: .seconds(5),
            batteryInterval: .seconds(15),
            adaptOnBattery: true,
            adaptForLowPowerMode: true
        )

        XCTAssertEqual(
            RefreshPolicy.interval(
                settings: settings,
                health: .fixture(powerSource: .ac, isLowPowerModeEnabled: true),
                paused: false
            ),
            .seconds(15)
        )
    }

    func testDisabledAdaptationKeepsACIntervalWhileOnBattery() {
        let settings = RefreshSettings(
            acInterval: .seconds(5),
            batteryInterval: .seconds(15),
            adaptOnBattery: false,
            adaptForLowPowerMode: false
        )

        XCTAssertEqual(
            RefreshPolicy.interval(
                settings: settings,
                health: .fixture(powerSource: .battery, isLowPowerModeEnabled: true),
                paused: false
            ),
            .seconds(5)
        )
    }

    func testUnknownPowerSourceKeepsACInterval() {
        let settings = RefreshSettings(
            acInterval: .seconds(5),
            batteryInterval: .seconds(15),
            adaptOnBattery: true,
            adaptForLowPowerMode: true
        )

        XCTAssertEqual(
            RefreshPolicy.interval(
                settings: settings,
                health: .fixture(powerSource: .unknown),
                paused: false
            ),
            .seconds(5)
        )
    }

    func testPausedReturnsNoInterval() {
        XCTAssertNil(RefreshPolicy.interval(
            settings: .defaults,
            health: .fixture(powerSource: .ac),
            paused: true
        ))
    }
}

private extension SystemHealthSnapshot {
    static func fixture(
        powerSource: PowerSource = .ac,
        isLowPowerModeEnabled: Bool = false
    ) -> SystemHealthSnapshot {
        SystemHealthSnapshot(
            timestamp: .now,
            systemCPUPercent: nil,
            perCoreCPUPercent: [],
            availableMemoryBytes: nil,
            memoryPressure: .normal,
            swapUsedBytes: nil,
            thermalState: .nominal,
            powerSource: powerSource,
            isLowPowerModeEnabled: isLowPowerModeEnabled,
            batteryChargePercent: nil
        )
    }
}
