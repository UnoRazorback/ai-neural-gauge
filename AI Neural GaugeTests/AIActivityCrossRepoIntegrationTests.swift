import Foundation
import XCTest
@testable import AI_Neural_Gauge

final class AIActivityCrossRepoIntegrationTests: XCTestCase {
    func testCanonicalFixtureRemainsStrictTwentyTwoFieldHandshake() throws {
        let url = try XCTUnwrap(
            Bundle(for: Self.self).url(
                forResource: "roundtable-gemma-answer-generation-active",
                withExtension: "json"
            )
        )
        let data = try Data(contentsOf: url)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(object.count, 22)
        let record = try AIActivityDecoder().decode(
            data,
            now: ISO8601DateFormatter().date(from: "2026-10-02T14:00:15Z")!
        ).get()
        XCTAssertEqual(record.participant, .gemma)
        XCTAssertEqual(record.runtimePID, 43_210)
    }

    func testDebugHostEmbedsExactlyOneExecutableReporterAtSupportedPath() throws {
        let helper = Bundle.main.bundleURL
            .appendingPathComponent("Contents/Helpers/ai-gauge-reporter")
        XCTAssertTrue(FileManager.default.isExecutableFile(atPath: helper.path))
        let helpers = try FileManager.default.contentsOfDirectory(
            at: helper.deletingLastPathComponent(),
            includingPropertiesForKeys: nil
        ).filter { $0.lastPathComponent == "ai-gauge-reporter" }
        XCTAssertEqual(helpers.count, 1)
    }

    func testAppAndReporterDeclareSameConfiguredGroupIdentifier() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let app = try XCTUnwrap(
            NSDictionary(contentsOf: root.appendingPathComponent("AI Neural Gauge/Resources/Info.plist"))
        )
        let helper = try XCTUnwrap(
            NSDictionary(contentsOf: root.appendingPathComponent("AI Gauge Reporter/Info.plist"))
        )
        XCTAssertEqual(
            app["LocalAIActivityAppGroupIdentifier"] as? String,
            helper["LocalAIActivityAppGroupIdentifier"] as? String
        )
    }
}
