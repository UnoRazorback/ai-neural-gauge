import Foundation
import XCTest
@testable import AI_Neural_Gauge

final class LocalAIActivityCrossAppIntegrationTests: XCTestCase {
    func testReadsProducerPhaseFromInjectedContainer() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let container = environment["LOCAL_AI_ACTIVITY_ACCEPTANCE_CONTAINER"],
              let expectation = environment["LOCAL_AI_ACTIVITY_ACCEPTANCE_EXPECTATION"],
              let nowValue = environment["LOCAL_AI_ACTIVITY_ACCEPTANCE_NOW"]
        else {
            throw XCTSkip("Injected Local AI Activity acceptance harness is absent")
        }
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: nowValue))
        let reader = LocalAIActivityLedgerReader(
            containerLocator: CrossAppInjectedContainer(
                url: URL(fileURLWithPath: container, isDirectory: true)
            )
        )

        let snapshot = reader.scan(now: now)

        switch expectation {
        case "active":
            XCTAssertFalse(snapshot.active.isEmpty)
            XCTAssertTrue(snapshot.recent.isEmpty)
        case "recent_success":
            XCTAssertTrue(snapshot.active.isEmpty)
            XCTAssertEqual(snapshot.recent.map(\.outcome), [.success])
        case "recent_cancelled":
            XCTAssertTrue(snapshot.active.isEmpty)
            XCTAssertEqual(snapshot.recent.map(\.outcome), [.cancelled])
        case "recent_failure":
            XCTAssertTrue(snapshot.active.isEmpty)
            XCTAssertEqual(snapshot.recent.map(\.outcome), [.failure])
        case "expired_recent":
            XCTAssertTrue(snapshot.active.isEmpty)
            XCTAssertTrue(snapshot.recent.isEmpty)
        default:
            XCTFail("Unknown injected acceptance expectation")
        }
    }
}

private struct CrossAppInjectedContainer: LocalAIActivityContainerLocating {
    let url: URL?
    func containerURL() -> URL? { url }
}
