import XCTest
@testable import AI_Neural_Gauge

final class TrendBufferTests: XCTestCase {
    func testRetainsOnlySamplesFromLastTwoMinutes() {
        let now = Date(timeIntervalSince1970: 1_000)
        var buffer = TrendBuffer(window: 120)

        buffer.append(.fixture(at: now.addingTimeInterval(-121)), now: now)
        buffer.append(.fixture(at: now.addingTimeInterval(-120)), now: now)
        buffer.append(.fixture(at: now), now: now)

        XCTAssertEqual(buffer.samples.map(\.timestamp), [now.addingTimeInterval(-120), now])
    }
}

private extension HistorySample {
    static func fixture(at timestamp: Date) -> HistorySample {
        HistorySample(timestamp: timestamp, cpuPercent: 12, memoryBytes: 4_096)
    }
}
