import Foundation
import XCTest
@testable import AI_Neural_Gauge

final class LocalAIActivityContractTests: XCTestCase {
    private let canonicalNow = Date(timeIntervalSince1970: 1_788_184_830)

    func testDecodesCanonicalLocalOCRFoundationModelsFixture() throws {
        let data = try fixture("localocr-foundation-models-active")
        let record = try XCTUnwrap(try LocalAIActivityDecoder().decode(data, now: canonicalNow).get())

        XCTAssertEqual(record.schemaVersion, 1)
        XCTAssertEqual(record.activityID.uuidString, "11111111-1111-4111-8111-111111111111")
        XCTAssertEqual(record.producerID, "com.rayconsulting.localocr")
        XCTAssertEqual(record.producerRole, .studio)
        XCTAssertEqual(record.platform, .macos)
        XCTAssertEqual(record.runtimeFamily, .foundationModels)
        XCTAssertEqual(record.runtimeIdentifier, "SystemLanguageModel.default")
        XCTAssertEqual(record.route, .onDevice)
        XCTAssertEqual(record.operation, .generation)
        XCTAssertEqual(record.productTask, .summarize)
        XCTAssertEqual(record.state, .active)
        XCTAssertEqual(record.startedAt, Date(timeIntervalSince1970: 1_788_184_800))
        XCTAssertEqual(record.heartbeatAt, Date(timeIntervalSince1970: 1_788_184_800))
        XCTAssertEqual(record.expiresAt, Date(timeIntervalSince1970: 1_788_184_845))
        XCTAssertNil(record.endedAt)
        XCTAssertNil(record.outcome)
        XCTAssertEqual(record.evidence, .participatingAppReported)
    }

    func testAcceptsEveryAllowlistedEnumValue() {
        for role in ["studio", "mcp", "cli", "ios_app"] {
            XCTAssertNotNil(decoded(replacing: ["producer_role": role]), role)
        }
        for platform in ["macos", "ios", "ipados"] {
            XCTAssertNotNil(decoded(replacing: ["platform": platform]), platform)
        }
        for route in ["on_device", "on_device_loopback"] {
            XCTAssertNotNil(decoded(replacing: ["route": route]), route)
        }
        for operation in ["generation", "inference", "embedding", "training", "fine_tuning"] {
            XCTAssertNotNil(decoded(replacing: ["operation": operation]), operation)
        }
        for task in ["summarize", "organize", "extract"] {
            XCTAssertNotNil(decoded(replacing: ["product_task": task]), task)
        }
        for family in ["core_ml", "mlx", "local_runtime"] {
            XCTAssertNotNil(decoded(replacing: [
                "runtime_family": family,
                "runtime_identifier": NSNull()
            ]), family)
        }
        for outcome in ["success", "cancelled", "failure"] {
            XCTAssertNotNil(decoded(data: endedData(outcome: outcome)), outcome)
        }
    }

    func testAcceptsRequiredNullableKeysWhenTheirValuesAreNull() {
        let record = decoded(replacing: [
            "runtime_family": "core_ml",
            "runtime_identifier": NSNull(),
            "product_task": NSNull()
        ])

        XCTAssertNil(record?.runtimeIdentifier)
        XCTAssertNil(record?.productTask)
        XCTAssertNil(record?.endedAt)
        XCTAssertNil(record?.outcome)
    }

    func testAcceptsEndedRecordWithDerivedRetentionExpiry() {
        let record = decoded(data: endedData(outcome: "success"))

        XCTAssertEqual(record?.state, .ended)
        XCTAssertEqual(record?.endedAt, Date(timeIntervalSince1970: 1_788_184_820))
        XCTAssertEqual(record?.expiresAt, Date(timeIntervalSince1970: 1_788_271_220))
        XCTAssertEqual(record?.outcome, .success)
    }

    func testRejectsUnknownSchema() {
        XCTAssertEqual(category(replacing: ["schema_version": 2]), .unknownSchema)
    }

    func testRejectsEveryUnknownEnumValue() {
        let activeCases = [
            ("producer_role", "daemon"),
            ("platform", "watchos"),
            ("runtime_family", "remote_api"),
            ("route", "network"),
            ("operation", "chat"),
            ("product_task", "translate"),
            ("state", "paused"),
            ("evidence", "process_inferred")
        ]

        for (field, value) in activeCases {
            XCTAssertEqual(category(replacing: [field: value]), .invalidEnum, field)
        }
        XCTAssertEqual(category(data: endedData(outcome: "partial")), .invalidEnum, "outcome")
    }

    func testRejectsInvalidActivityIdentifierAndUnregisteredProducerRolePair() {
        XCTAssertEqual(category(replacing: ["activity_id": "not-a-uuid"]), .invalidIdentifier)
        XCTAssertEqual(category(replacing: ["producer_id": "com.example.unregistered"]), .unknownProducer)
    }

    func testRejectsUnknownKeysAndPathURLOrUnknownRuntimeIdentifiers() {
        XCTAssertEqual(category(adding: ["prompt": "secret"]), .unexpectedKeys)
        XCTAssertEqual(category(replacing: ["runtime_identifier": "/Users/example/model"]), .forbiddenValue)
        XCTAssertEqual(category(replacing: ["runtime_identifier": "https://example.test/model"]), .forbiddenValue)
        XCTAssertEqual(category(replacing: ["runtime_identifier": "Private Model Label"]), .forbiddenValue)
        XCTAssertEqual(category(replacing: ["runtime_identifier": "..\\private-model"]), .forbiddenValue)
    }

    func testRejectsEveryDuplicateTopLevelMember() throws {
        let duplicateMembers = [
            (#"\u0073chema_version"#, "1"),
            ("activity_id", #""22222222-2222-4222-8222-222222222222""#),
            ("producer_id", #""com.rayconsulting.localocr""#),
            ("producer_role", #""studio""#),
            ("platform", #""macos""#),
            ("runtime_family", #""foundation_models""#),
            ("runtime_identifier", #""secret-second""#),
            ("route", #""on_device""#),
            ("operation", #""generation""#),
            ("product_task", #""summarize""#),
            ("state", #""active""#),
            ("started_at", #""2026-08-31T14:00:00Z""#),
            ("heartbeat_at", #""2026-08-31T14:00:00Z""#),
            ("expires_at", #""2026-08-31T14:00:45Z""#),
            ("ended_at", "null"),
            ("outcome", "null"),
            ("evidence", #""participating_app_reported""#)
        ]

        for (key, value) in duplicateMembers {
            XCTAssertTrue(rejects(data: try dataByAppendingDuplicateMember(key: key, value: value)), key)
        }
    }

    func testRejectsMissingRequiredAndOmittedNullableKeys() {
        XCTAssertEqual(category(removing: ["producer_id"]), .unexpectedKeys)
        for nullableKey in ["runtime_identifier", "product_task", "ended_at", "outcome"] {
            XCTAssertEqual(category(removing: [nullableKey]), .unexpectedKeys, nullableKey)
        }
    }

    func testRejectsRuntimeIdentifierThatDoesNotMatchRuntimeFamily() {
        XCTAssertEqual(category(replacing: ["runtime_identifier": NSNull()]), .forbiddenValue)
        XCTAssertEqual(category(replacing: ["runtime_family": "core_ml"]), .forbiddenValue)
    }

    func testRejectsActiveRecordsWithEndedValues() {
        XCTAssertEqual(category(replacing: ["outcome": "success"]), .invalidState)
        XCTAssertEqual(category(replacing: ["ended_at": "2026-08-31T14:00:20Z"]), .invalidState)
    }

    func testRejectsEndedRecordsWithoutRequiredEndedValues() {
        XCTAssertEqual(category(data: endedData(outcome: NSNull())), .invalidState)
        XCTAssertEqual(category(data: endedData(outcome: "success", endedAt: NSNull())), .invalidState)
    }

    func testRejectsInvalidStateOrderingAndDerivedExpiry() {
        XCTAssertEqual(category(replacing: [
            "started_at": "2026-08-31T14:00:01Z"
        ]), .invalidState)
        XCTAssertEqual(category(replacing: [
            "expires_at": "2026-08-31T14:00:00Z"
        ]), .invalidState)
        XCTAssertEqual(category(replacing: [
            "expires_at": "2026-08-31T14:00:46Z"
        ]), .invalidState)
        XCTAssertEqual(category(data: endedData(
            outcome: "success",
            expiresAt: "2026-09-01T14:00:21Z"
        )), .invalidState)
    }

    func testRejectsTimestampsMoreThanFiveMinutesAfterNow() {
        XCTAssertEqual(category(replacing: [
            "started_at": "2026-08-31T14:05:31Z",
            "heartbeat_at": "2026-08-31T14:05:31Z",
            "expires_at": "2026-08-31T14:06:16Z"
        ]), .invalidTimestamp)
        XCTAssertEqual(category(data: endedData(
            outcome: "success",
            endedAt: "2026-08-31T14:05:31Z",
            expiresAt: "2026-09-01T14:05:31Z"
        )), .invalidTimestamp)
    }

    func testRejectsTimestampsBeforeContractEpoch() {
        XCTAssertEqual(category(replacing: [
            "started_at": "2023-12-31T23:59:00Z",
            "heartbeat_at": "2023-12-31T23:59:00Z",
            "expires_at": "2023-12-31T23:59:45Z"
        ]), .invalidTimestamp)
    }

    func testRejectsMalformedJSONAndInvalidTimestampSyntax() {
        XCTAssertEqual(category(data: Data("not json".utf8)), .malformedJSON)
        XCTAssertEqual(category(data: Data("[]".utf8)), .malformedJSON)
        XCTAssertEqual(category(replacing: ["started_at": "31 August 2026"]), .invalidTimestamp)
    }

    func testRejectsDataLargerThanMaximumRecordSize() {
        XCTAssertEqual(
            category(data: Data(repeating: 0x20, count: 16_385)),
            .oversized
        )
    }

    func testValidationErrorsNeverExposeRawDecodedValues() {
        let rawValue = "https://example.test/SuperSecretModel"
        let result = LocalAIActivityDecoder().decode(
            data(replacing: ["runtime_identifier": rawValue]),
            now: canonicalNow
        )

        guard case let .failure(error) = result else {
            return XCTFail("Expected forbidden value rejection")
        }
        XCTAssertEqual(error.category, .forbiddenValue)
        XCTAssertFalse(String(describing: error).contains(rawValue))
        XCTAssertFalse(error.localizedDescription.contains(rawValue))
    }

    private func fixture(_ name: String) throws -> Data {
        let bundle = Bundle(for: Self.self)
        let url = try XCTUnwrap(bundle.url(forResource: name, withExtension: "json"))
        return try Data(contentsOf: url)
    }

    private func decoded(replacing replacements: [String: Any] = [:]) -> LocalAIActivityRecord? {
        decoded(data: data(replacing: replacements))
    }

    private func decoded(data: Data) -> LocalAIActivityRecord? {
        switch LocalAIActivityDecoder().decode(data, now: canonicalNow) {
        case let .success(record):
            return record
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
    ) -> LocalAIActivityValidationError.Category? {
        let candidate = input ?? data(replacing: replacements, adding: additions, removing: removals)
        switch LocalAIActivityDecoder().decode(candidate, now: canonicalNow) {
        case .success:
            XCTFail("Expected record rejection")
            return nil
        case let .failure(error):
            return error.category
        }
    }

    private func rejects(data: Data) -> Bool {
        if case .failure = LocalAIActivityDecoder().decode(data, now: canonicalNow) {
            return true
        }
        return false
    }

    private func endedData(
        outcome: Any,
        endedAt: Any = "2026-08-31T14:00:20Z",
        expiresAt: String = "2026-09-01T14:00:20Z"
    ) -> Data {
        data(replacing: [
            "state": "ended",
            "heartbeat_at": "2026-08-31T14:00:15Z",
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
        for key in removals {
            object.removeValue(forKey: key)
        }
        for (key, value) in replacements {
            object[key] = value
        }
        for (key, value) in additions {
            object[key] = value
        }
        return try! JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
    }

    private func canonicalObject() -> [String: Any] {
        [
            "activity_id": "11111111-1111-4111-8111-111111111111",
            "ended_at": NSNull(),
            "evidence": "participating_app_reported",
            "expires_at": "2026-08-31T14:00:45Z",
            "heartbeat_at": "2026-08-31T14:00:00Z",
            "operation": "generation",
            "outcome": NSNull(),
            "platform": "macos",
            "producer_id": "com.rayconsulting.localocr",
            "producer_role": "studio",
            "product_task": "summarize",
            "route": "on_device",
            "runtime_family": "foundation_models",
            "runtime_identifier": "SystemLanguageModel.default",
            "schema_version": 1,
            "started_at": "2026-08-31T14:00:00Z",
            "state": "active"
        ]
    }

    private func dataByAppendingDuplicateMember(key: String, value: String) throws -> Data {
        let canonical = try fixture("localocr-foundation-models-active")
        let closingBrace = try XCTUnwrap(canonical.lastIndex(of: 0x7D))
        var mutated = Data(canonical[..<closingBrace])
        mutated.append(Data(",\"\(key)\":\(value)".utf8))
        mutated.append(canonical[closingBrace...])
        return mutated
    }
}
