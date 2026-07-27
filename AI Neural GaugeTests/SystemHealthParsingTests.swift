import XCTest
@testable import AI_Neural_Gauge

final class SystemHealthParsingTests: XCTestCase {
    func testLowAvailableMemoryIsCriticalPressure() {
        XCTAssertEqual(
            SystemHealthSampler.memoryPressureLevel(
                availableMemoryBytes: 400_000_000,
                totalMemoryBytes: 16_000_000_000
            ),
            .critical
        )
    }

    func testModeratelyLowAvailableMemoryIsWarningPressure() {
        XCTAssertEqual(
            SystemHealthSampler.memoryPressureLevel(
                availableMemoryBytes: 1_000_000_000,
                totalMemoryBytes: 16_000_000_000
            ),
            .warning
        )
    }

    func testZeroTotalMemoryMakesPressureUnavailable() {
        XCTAssertEqual(
            SystemHealthSampler.memoryPressureLevel(
                availableMemoryBytes: 1_000_000_000,
                totalMemoryBytes: 0
            ),
            .unavailable
        )
    }

    func testThermalMappingPreservesSeriousState() {
        XCTAssertEqual(
            SystemHealthSampler.thermalState(from: .serious),
            .serious
        )
    }

    func testMissingPowerSourceAPIsReturnUnknownPower() {
        XCTAssertEqual(
            SystemHealthSampler.powerSample(powerSourceInfo: nil, sourceList: nil).source,
            .unknown
        )
    }
}
