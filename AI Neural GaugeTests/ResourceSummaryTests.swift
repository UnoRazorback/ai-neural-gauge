import XCTest
@testable import AI_Neural_Gauge

final class ResourceSummaryTests: XCTestCase {
    func testAggregatesCpuMemoryAndConfidenceCounts() {
        let processes = [
            classified(pid: 1, cpu: 25.5, rssKilobytes: 1_000, confidence: .knownAI),
            classified(pid: 2, cpu: 10.0, rssKilobytes: 2_000, confidence: .likelyHelper),
            classified(pid: 3, cpu: 4.5, rssKilobytes: 500, confidence: .possibleHelper)
        ]

        let summary = ResourceSummary(processes: processes)

        XCTAssertEqual(summary.totalCPUPercent, 40.0, accuracy: 0.01)
        XCTAssertEqual(summary.totalMemoryBytes, 3_500 * 1024)
        XCTAssertEqual(summary.knownCount, 1)
        XCTAssertEqual(summary.likelyHelperCount, 1)
        XCTAssertEqual(summary.possibleHelperCount, 1)
    }

    func testFormatsMemoryForCompactDisplay() {
        let summary = ResourceSummary(
            totalCPUPercent: 2,
            totalMemoryBytes: 1_610_612_736,
            knownCount: 1,
            likelyHelperCount: 0,
            possibleHelperCount: 0
        )

        XCTAssertEqual(summary.memoryDisplay, "1.5 GB")
    }

    private func classified(
        pid: Int,
        cpu: Double,
        rssKilobytes: Int,
        confidence: AIConfidence
    ) -> ClassifiedProcess {
        ClassifiedProcess(
            record: ProcessRecord(
                pid: pid,
                ppid: 1,
                cpuPercent: cpu,
                memoryPercent: 0.1,
                rssKilobytes: rssKilobytes,
                commandName: "test",
                arguments: "test"
            ),
            confidence: confidence,
            reason: "test"
        )
    }
}
