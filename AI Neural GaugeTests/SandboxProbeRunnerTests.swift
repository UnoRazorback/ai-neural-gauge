import Foundation
import XCTest
@testable import AI_Neural_Gauge

final class SandboxProbeRunnerTests: XCTestCase {
    func testPermissionDeniedMapsToPermissionRequired() {
        XCTAssertEqual(
            SandboxProbeClassification.status(for: .permissionDenied(message: "denied")),
            .permissionRequired
        )
    }

    func testFailedSourceMapsToRestricted() {
        XCTAssertEqual(
            SandboxProbeClassification.status(for: .failed(message: "Operation not permitted")),
            .restricted
        )
    }

    func testProbeEncoderUsesStableDatesAndSortedKeys() throws {
        let report = SandboxProbeReport(
            generatedAt: Date(timeIntervalSince1970: 0),
            results: [
                CollectorProbeResult(
                    collector: "process-list",
                    status: .supported,
                    detail: "Collector completed."
                )
            ]
        )

        let data = try JSONEncoder.probeEncoder.encode(report)
        let json = try XCTUnwrap(String(data: data, encoding: .utf8))
        let generatedAt = try XCTUnwrap(json.range(of: "\"generatedAt\""))
        let results = try XCTUnwrap(json.range(of: "\"results\""))

        XCTAssertTrue(json.contains("\"1970-01-01T00:00:00Z\""))
        XCTAssertLessThan(generatedAt.lowerBound, results.lowerBound)
    }
}
