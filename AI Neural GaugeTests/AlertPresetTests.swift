import XCTest
@testable import AI_Neural_Gauge

final class AlertPresetTests: XCTestCase {
    func testBalancedScalesMemoryAndKeepsDocumentedValues() {
        let values = AlertPresetCalculator.values(for: .balanced, physicalMemoryBytes: 16_000_000_000)

        XCTAssertEqual(values.cpuPercent, 80)
        XCTAssertEqual(values.memoryBytes, 4_000_000_000)
        XCTAssertEqual(values.cpuSustainedSeconds, 60)
        XCTAssertEqual(values.memorySustainedSeconds, 60)
        XCTAssertTrue(values.notifySeriousThermal)
        XCTAssertTrue(values.notifyCriticalMemoryPressure)
        XCTAssertEqual(values.cooldownSeconds, 900)
    }

    func testPresetMemoryTable() {
        let sizes: [Int64] = [8, 16, 24, 32, 64, 128].map { $0 * 1_000_000_000 }

        XCTAssertEqual(sizes.map { AlertPresetCalculator.values(for: .sensitive, physicalMemoryBytes: $0).memoryBytes / 1_000_000_000 }, [2, 4, 5, 7, 13, 26])
        XCTAssertEqual(sizes.map { AlertPresetCalculator.values(for: .balanced, physicalMemoryBytes: $0).memoryBytes / 1_000_000_000 }, [4, 4, 6, 8, 16, 32])
        XCTAssertEqual(sizes.map { AlertPresetCalculator.values(for: .quiet, physicalMemoryBytes: $0).memoryBytes / 1_000_000_000 }, [6, 7, 10, 13, 26, 52])
    }

    func testPresetMemoryThresholdCapsAtInstalledPhysicalMemory() {
        let physicalMemoryBytes: Int64 = 1_000_000_000

        XCTAssertEqual(AlertPresetCalculator.values(for: .sensitive, physicalMemoryBytes: physicalMemoryBytes).memoryBytes, physicalMemoryBytes)
        XCTAssertEqual(AlertPresetCalculator.values(for: .balanced, physicalMemoryBytes: physicalMemoryBytes).memoryBytes, physicalMemoryBytes)
        XCTAssertEqual(AlertPresetCalculator.values(for: .quiet, physicalMemoryBytes: physicalMemoryBytes).memoryBytes, physicalMemoryBytes)
    }

    func testMatchingReturnsPresetOnlyForCompleteThresholdMatch() {
        let physicalMemoryBytes: Int64 = 16_000_000_000
        let balanced = AlertPresetCalculator.values(for: .balanced, physicalMemoryBytes: physicalMemoryBytes).thresholds

        XCTAssertEqual(AlertPresetCalculator.matching(thresholds: balanced, physicalMemoryBytes: physicalMemoryBytes), .balanced)
        XCTAssertEqual(AlertPresetCalculator.matching(thresholds: AlertThresholds(), physicalMemoryBytes: physicalMemoryBytes), .balanced)
    }

    func testEditingOneBalancedValueBecomesCustom() {
        var thresholds = AlertPresetCalculator.values(for: .balanced, physicalMemoryBytes: 16_000_000_000).thresholds
        thresholds = AlertThresholds(
            aiCPUPercent: 85,
            aiMemoryBytes: thresholds.aiMemoryBytes,
            aiCPUSustainedSeconds: thresholds.aiCPUSustainedSeconds,
            aiMemorySustainedSeconds: thresholds.aiMemorySustainedSeconds,
            notifySeriousThermal: thresholds.notifySeriousThermal,
            notifyCriticalMemoryPressure: thresholds.notifyCriticalMemoryPressure,
            cooldownSeconds: thresholds.cooldownSeconds
        )

        XCTAssertEqual(AlertPresetCalculator.matching(thresholds: thresholds, physicalMemoryBytes: 16_000_000_000), .custom)
    }
}
