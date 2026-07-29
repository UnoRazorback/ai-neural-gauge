import XCTest
@testable import AI_Neural_Gauge

final class CoreUsageSamplerTests: XCTestCase {
    func testReportsTickReadFailureAsCoreUsageDiagnostic() async {
        let sampler = CoreUsageSampler(tickReader: {
            .failure(source: .coreUsage, message: "Core ticks unavailable", fallback: [])
        })

        let result = await sampler.sampleResult()

        guard case let .failure(source, message, fallback) = result else {
            return XCTFail("Expected core sampling failure diagnostic")
        }
        XCTAssertEqual(source, .coreUsage)
        XCTAssertEqual(message, "Core ticks unavailable")
        XCTAssertTrue(fallback.isEmpty)
    }
}
