import Foundation
import XCTest
@testable import AI_Neural_Gauge

final class AIActivityContractTests: XCTestCase {
    private lazy var canonicalNow = date("2026-10-02T14:00:15Z")

    func testDecodesCanonicalRoundtableFixtureWithExactlyTwentyTwoKeys() throws {
        let data = try fixture("roundtable-gemma-answer-generation-active")
        let object = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(object.count, 22)

        let record = try AIActivityDecoder().decode(data, now: canonicalNow).get()
        XCTAssertEqual(record.schemaVersion, 2)
        XCTAssertEqual(record.activityID.uuidString, "22222222-2222-4222-8222-222222222222")
        XCTAssertEqual(record.sessionID.uuidString, "33333333-3333-4333-8333-333333333333")
        XCTAssertEqual(record.producerID, "com.rayconsulting.ai-roundtable")
        XCTAssertEqual(record.producerRole, .orchestrator)
        XCTAssertEqual(record.platform, .macos)
        XCTAssertEqual(record.participant, .gemma)
        XCTAssertEqual(record.participantRole, .strategicArchitectSynthesizer)
        XCTAssertEqual(record.phase, .answer)
        XCTAssertEqual(record.stage, .generation)
        XCTAssertEqual(record.runtimeFamily, .llamaCpp)
        XCTAssertEqual(record.runtimeIdentifier, .gemma4_26BA4BQ8)
        XCTAssertEqual(record.route, .onDeviceLoopback)
        XCTAssertEqual(record.runtimePID, 43_210)
        XCTAssertEqual(record.runtimeStartedAt, date("2026-10-02T13:59:50Z"))
        XCTAssertEqual(record.state, .active)
        XCTAssertNil(record.endedAt)
        XCTAssertNil(record.outcome)
        XCTAssertEqual(record.evidence, .participatingAppReported)
    }

    func testAcceptsEverySupportedParticipantPhaseAndStageCombination() {
        let cases: [(String, String, String, [String: Any])] = [
            ("gemma", "answer", "loading", [:]),
            ("gemma", "critique", "generation", [:]),
            ("gemma", "synthesis", "generation", [:]),
            ("gpt_oss", "answer", "loading", gptOSSFields()),
            ("gpt_oss", "critique", "generation", gptOSSFields()),
            ("fable", "answer", "generation", fableFields()),
            ("fable", "critique", "generation", fableFields())
        ]

        for (participant, phase, stage, fields) in cases {
            var replacements = fields
            replacements["participant"] = participant
            replacements["phase"] = phase
            replacements["stage"] = stage
            XCTAssertNotNil(decoded(replacing: replacements), "\(participant) \(phase) \(stage)")
        }
    }

    func testAcceptsEveryEndedOutcomeWithExactRetention() {
        for outcome in ["success", "cancelled", "failure"] {
            let record = decoded(data: endedData(outcome: outcome))
            XCTAssertEqual(record?.state, .ended)
            XCTAssertEqual(record?.outcome?.rawValue, outcome)
            XCTAssertEqual(record?.endedAt, date("2026-10-02T14:00:20Z"))
            XCTAssertEqual(record?.expiresAt, date("2026-10-03T14:00:20Z"))
        }
    }

    func testRejectsEveryMissingAdditionalAndDuplicateKey() throws {
        for key in canonicalObject().keys {
            XCTAssertEqual(category(removing: [key]), .unexpectedKeys, "missing \(key)")
            XCTAssertEqual(
                category(data: try dataByAppendingDuplicateMember(key: key, value: duplicateValue(for: key))),
                .duplicateKeys,
                "duplicate \(key)"
            )
        }
        XCTAssertEqual(category(adding: ["prompt": "private"]), .unexpectedKeys)
    }

    func testRejectsUnknownSchemaAndMalformedIdentifiers() {
        XCTAssertEqual(category(replacing: ["schema_version": 1]), .unknownSchema)
        XCTAssertEqual(category(replacing: ["schema_version": 3]), .unknownSchema)
        XCTAssertEqual(category(replacing: ["activity_id": "not-a-uuid"]), .invalidIdentifier)
        XCTAssertEqual(category(replacing: ["session_id": "not-a-uuid"]), .invalidIdentifier)
    }

    func testRejectsUnknownEnumPathURLAndControlCharacterValues() {
        let enumCases: [(String, Any)] = [
            ("producer_role", "worker"),
            ("platform", "ios"),
            ("participant", "/Users/private/model"),
            ("participant_role", "https://example.test/private"),
            ("phase", "answer\u{1}"),
            ("stage", "idle"),
            ("runtime_family", "mlx"),
            ("runtime_identifier", "private_model"),
            ("route", "lan"),
            ("state", "paused"),
            ("evidence", "process_inferred")
        ]
        for (field, value) in enumCases {
            XCTAssertEqual(category(replacing: [field: value]), .invalidEnum, field)
        }
        XCTAssertEqual(category(data: endedData(outcome: "partial")), .invalidEnum)
    }

    func testRejectsInvalidTimestampsAndFutureClockSkew() {
        XCTAssertEqual(category(replacing: ["started_at": "2 October 2026"]), .invalidTimestamp)
        XCTAssertEqual(category(replacing: [
            "started_at": "2026-10-02T14:05:16Z",
            "heartbeat_at": "2026-10-02T14:05:16Z",
            "expires_at": "2026-10-02T14:06:01Z"
        ]), .invalidTimestamp)
        XCTAssertEqual(category(replacing: ["runtime_started_at": "2023-12-31T23:59:59Z"]), .invalidTimestamp)
    }

    func testRejectsInvalidLocalAndCloudRuntimeIdentityFields() {
        XCTAssertEqual(category(replacing: ["runtime_pid": 0]), .invalidLifecycle)
        XCTAssertEqual(category(replacing: ["runtime_pid": NSNull()]), .invalidLifecycle)
        XCTAssertEqual(category(replacing: ["runtime_started_at": NSNull()]), .invalidLifecycle)

        var fableWithPID = fableFields()
        fableWithPID["runtime_pid"] = 99
        fableWithPID["runtime_started_at"] = "2026-10-02T13:59:50Z"
        XCTAssertEqual(category(replacing: fableWithPID), .invalidLifecycle)
    }

    func testRejectsUnsupportedParticipantCombinations() {
        XCTAssertEqual(category(replacing: ["participant_role": "independent_reviewer"]), .unsupportedCombination)
        XCTAssertEqual(category(replacing: ["runtime_identifier": "gpt_oss_120b_mxfp4"]), .unsupportedCombination)
        XCTAssertEqual(category(replacing: ["route": "cloud"]), .unsupportedCombination)
        XCTAssertEqual(category(replacing: ["participant": "gpt_oss", "phase": "synthesis"]), .unsupportedCombination)
        XCTAssertEqual(category(replacing: fableFields().merging(["stage": "loading"]) { _, rhs in rhs }), .unsupportedCombination)
        XCTAssertEqual(category(replacing: fableFields().merging(["phase": "synthesis"]) { _, rhs in rhs }), .unsupportedCombination)
    }

    func testRejectsInvalidActiveAndEndedLifecycle() {
        XCTAssertEqual(category(replacing: ["outcome": "success"]), .invalidLifecycle)
        XCTAssertEqual(category(replacing: ["ended_at": "2026-10-02T14:00:20Z"]), .invalidLifecycle)
        XCTAssertEqual(category(replacing: ["started_at": "2026-10-02T14:00:01Z"]), .invalidLifecycle)
        XCTAssertEqual(category(replacing: ["expires_at": "2026-10-02T14:00:46Z"]), .invalidLifecycle)
        XCTAssertEqual(category(data: endedData(outcome: NSNull())), .invalidLifecycle)
        XCTAssertEqual(category(data: endedData(outcome: "success", endedAt: NSNull())), .invalidLifecycle)
        XCTAssertEqual(category(data: endedData(outcome: "success", expiresAt: "2026-10-03T14:00:21Z")), .invalidLifecycle)
    }

    func testRejectsMalformedJSONAndOversizedPayload() {
        XCTAssertEqual(category(data: Data("not json".utf8)), .malformedJSON)
        XCTAssertEqual(category(data: Data("[]".utf8)), .malformedJSON)
        XCTAssertEqual(category(data: Data(repeating: 0x20, count: 16_385)), .oversized)
    }

    func testValidationErrorsExposeOnlySafeCategories() {
        let secret = "/Users/scott/private-model.gguf"
        let result = AIActivityDecoder().decode(data(replacing: ["participant": secret]), now: canonicalNow)
        guard case let .failure(error) = result else { return XCTFail("Expected rejection") }
        XCTAssertEqual(error.category, .invalidEnum)
        XCTAssertFalse(String(describing: error).contains(secret))
        XCTAssertFalse(error.localizedDescription.contains(secret))
    }

    private func fixture(_ name: String) throws -> Data {
        let bundle = Bundle(for: Self.self)
        let url = try XCTUnwrap(bundle.url(forResource: name, withExtension: "json"))
        return try Data(contentsOf: url)
    }

    private func decoded(replacing replacements: [String: Any] = [:]) -> AIActivityRecord? {
        decoded(data: data(replacing: replacements))
    }

    private func decoded(data: Data) -> AIActivityRecord? {
        switch AIActivityDecoder().decode(data, now: canonicalNow) {
        case let .success(record): return record
        case let .failure(error):
            XCTFail("Expected valid record, received \(error.category)")
            return nil
        }
    }

    private func category(
        data input: Data? = nil,
        replacing replacements: [String: Any] = [:],
        adding additions: [String: Any] = [:],
        removing removals: [String] = []
    ) -> AIActivityValidationError.Category? {
        let candidate = input ?? data(replacing: replacements, adding: additions, removing: removals)
        switch AIActivityDecoder().decode(candidate, now: canonicalNow) {
        case .success:
            XCTFail("Expected record rejection")
            return nil
        case let .failure(error): return error.category
        }
    }

    private func endedData(
        outcome: Any,
        endedAt: Any = "2026-10-02T14:00:20Z",
        expiresAt: String = "2026-10-03T14:00:20Z"
    ) -> Data {
        data(replacing: [
            "state": "ended",
            "heartbeat_at": "2026-10-02T14:00:15Z",
            "ended_at": endedAt,
            "outcome": outcome,
            "expires_at": expiresAt
        ])
    }

    private func data(
        replacing replacements: [String: Any] = [:],
        adding additions: [String: Any] = [:],
        removing removals: [String] = []
    ) -> Data {
        var object = canonicalObject()
        removals.forEach { object.removeValue(forKey: $0) }
        replacements.forEach { object[$0.key] = $0.value }
        additions.forEach { object[$0.key] = $0.value }
        return try! JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
    }

    private func canonicalObject() -> [String: Any] {
        [
            "activity_id": "22222222-2222-4222-8222-222222222222", "ended_at": NSNull(),
            "evidence": "participating_app_reported", "expires_at": "2026-10-02T14:00:45Z",
            "heartbeat_at": "2026-10-02T14:00:00Z", "outcome": NSNull(), "participant": "gemma",
            "participant_role": "strategic_architect_synthesizer", "phase": "answer", "platform": "macos",
            "producer_id": "com.rayconsulting.ai-roundtable", "producer_role": "orchestrator",
            "route": "on_device_loopback", "runtime_family": "llama_cpp",
            "runtime_identifier": "gemma_4_26b_a4b_q8", "runtime_pid": 43_210,
            "runtime_started_at": "2026-10-02T13:59:50Z", "schema_version": 2,
            "session_id": "33333333-3333-4333-8333-333333333333", "stage": "generation",
            "started_at": "2026-10-02T13:59:55Z", "state": "active"
        ]
    }

    private func gptOSSFields() -> [String: Any] {
        ["participant_role": "contrarian_reasoning_analyst", "runtime_identifier": "gpt_oss_120b_mxfp4"]
    }

    private func fableFields() -> [String: Any] {
        [
            "participant": "fable", "participant_role": "independent_reviewer",
            "runtime_family": "claude", "runtime_identifier": "claude_fable_5_1", "route": "cloud",
            "runtime_pid": NSNull(), "runtime_started_at": NSNull()
        ]
    }

    private func dataByAppendingDuplicateMember(key: String, value: String) throws -> Data {
        let canonical = try fixture("roundtable-gemma-answer-generation-active")
        let closingBrace = try XCTUnwrap(canonical.lastIndex(of: 0x7D))
        var mutated = Data(canonical[..<closingBrace])
        mutated.append(Data(",\"\(key)\":\(value)".utf8))
        mutated.append(canonical[closingBrace...])
        return mutated
    }

    private func duplicateValue(for key: String) -> String {
        let value = canonicalObject()[key]!
        if value is NSNull { return "null" }
        let encoded = try! JSONSerialization.data(withJSONObject: [value])
        let array = String(decoding: encoded, as: UTF8.self)
        return String(array.dropFirst().dropLast())
    }

    private func date(_ value: String) -> Date { ISO8601DateFormatter().date(from: value)! }
}
