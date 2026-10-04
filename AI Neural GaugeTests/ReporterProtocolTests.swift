import Foundation
import XCTest
@testable import AI_Neural_Gauge

final class ReporterProtocolTests: XCTestCase {
    func testBoundedReaderReturnsCompleteLineWhilePipeWriterRemainsOpen() throws {
        let pipe = Pipe()
        let reader = BoundedJSONLineReader(
            handle: pipe.fileHandleForReading,
            maximumBytes: ReporterRequestDecoder.maximumLineBytes
        )
        let result = ReaderResultBox()
        let completed = expectation(description: "reader returned one line")
        DispatchQueue.global().async {
            result.store(Result { try reader.nextLine() })
            completed.fulfill()
        }

        let line = Data("{\"command\":\"start_session\"}\n".utf8)
        pipe.fileHandleForWriting.write(line)
        let outcome = XCTWaiter.wait(for: [completed], timeout: 0.5)
        pipe.fileHandleForWriting.closeFile()

        XCTAssertEqual(outcome, .completed, "a complete line must not wait for pipe EOF")
        if outcome == .completed {
            XCTAssertEqual(try XCTUnwrap(result.value).get(), line.dropLast())
        }
    }

    func testDecodesEveryCommandWithExactKeys() throws {
        let decoder = ReporterRequestDecoder()
        XCTAssertEqual(
            try decoder.decode(line: data(["request_id": ids.request, "command": "start_session"])).get(),
            .startSession(requestID: UUID(uuidString: ids.request)!)
        )
        XCTAssertEqual(
            try decoder.decode(line: data(["request_id": ids.request, "command": "shutdown"])).get(),
            .shutdown(requestID: UUID(uuidString: ids.request)!)
        )
        XCTAssertEqual(
            try decoder.decode(line: data([
                "request_id": ids.request, "command": "end", "activity_id": ids.activity,
                "outcome": "cancelled"
            ])).get(),
            .end(.init(
                requestID: UUID(uuidString: ids.request)!, activityID: UUID(uuidString: ids.activity)!,
                outcome: .cancelled
            ))
        )
        let begin = try decoder.decode(line: localBeginData()).get()
        guard case let .begin(request) = begin else { return XCTFail("Expected begin") }
        XCTAssertEqual(request.participant, .gemma)
        XCTAssertEqual(request.phase, .answer)
        XCTAssertEqual(request.stage, .loading)
        XCTAssertEqual(request.runtimePID, 43_210)
        XCTAssertEqual(request.loopbackPort, 54_321)
    }

    func testRejectsMissingExtraDuplicateAndCallerDerivedRecordFields() {
        let decoder = ReporterRequestDecoder()
        XCTAssertEqual(category(decoder.decode(line: data(["command": "start_session"]))), .unexpectedKeys)
        XCTAssertEqual(category(decoder.decode(line: data([
            "request_id": ids.request, "command": "start_session", "extra": true
        ]))), .unexpectedKeys)
        let duplicate = Data("{\"request_id\":\"\(ids.request)\",\"request_id\":\"\(ids.request)\",\"command\":\"start_session\"}".utf8)
        XCTAssertEqual(category(decoder.decode(line: duplicate)), .duplicateKeys)
        for forbidden in ["producer_id", "runtime_family", "runtime_identifier", "route", "started_at", "evidence"] {
            var object = localBeginObject()
            object[forbidden] = "caller-value"
            XCTAssertEqual(category(decoder.decode(line: data(object))), .unexpectedKeys, forbidden)
        }
    }

    func testRejectsInvalidUTF8JSONAndOversizedLines() {
        let decoder = ReporterRequestDecoder()
        XCTAssertEqual(category(decoder.decode(line: Data([0xFF, 0xFE]))), .malformedJSON)
        XCTAssertEqual(category(decoder.decode(line: Data("{".utf8))), .malformedJSON)
        XCTAssertEqual(
            category(decoder.decode(line: Data(repeating: 0x20, count: ReporterRequestDecoder.maximumLineBytes + 1))),
            .oversized
        )
    }

    func testRejectsInvalidRequestSessionAndActivityUUIDs() {
        let decoder = ReporterRequestDecoder()
        XCTAssertEqual(category(decoder.decode(line: data(["request_id": "bad", "command": "start_session"]))), .invalidIdentifier)
        var begin = localBeginObject(); begin["session_id"] = "bad"
        XCTAssertEqual(category(decoder.decode(line: data(begin))), .invalidIdentifier)
        XCTAssertEqual(category(decoder.decode(line: data([
            "request_id": ids.request, "command": "end", "activity_id": "bad", "outcome": "success"
        ]))), .invalidIdentifier)
    }

    func testValidatesLocalPIDPortAndFableNullInputs() throws {
        let decoder = ReporterRequestDecoder()
        for pid in [0, -1] {
            var object = localBeginObject(); object["runtime_pid"] = pid
            XCTAssertEqual(category(decoder.decode(line: data(object))), .invalidLocalRuntime)
        }
        for port in [1_023, 65_536] {
            var object = localBeginObject(); object["loopback_port"] = port
            XCTAssertEqual(category(decoder.decode(line: data(object))), .invalidLocalRuntime)
        }
        var fable = localBeginObject()
        fable["participant"] = "fable"
        fable["stage"] = "generation"
        fable["runtime_pid"] = NSNull()
        fable["loopback_port"] = NSNull()
        guard case let .begin(request) = try decoder.decode(line: data(fable)).get() else {
            return XCTFail("Expected Fable begin")
        }
        XCTAssertNil(request.runtimePID)
        XCTAssertNil(request.loopbackPort)

        fable["runtime_pid"] = 12
        XCTAssertEqual(category(decoder.decode(line: data(fable))), .invalidLocalRuntime)
    }

    func testRejectsUnknownEnumsAndForbiddenParticipantCombinations() {
        let decoder = ReporterRequestDecoder()
        for (key, value) in [("participant", "other"), ("phase", "moderation"), ("stage", "idle")] {
            var object = localBeginObject(); object[key] = value
            XCTAssertEqual(category(decoder.decode(line: data(object))), .invalidEnum)
        }
        var gptSynthesis = localBeginObject()
        gptSynthesis["participant"] = "gpt_oss"
        gptSynthesis["phase"] = "synthesis"
        XCTAssertEqual(category(decoder.decode(line: data(gptSynthesis))), .unsupportedCombination)
        var fableLoading = localBeginObject()
        fableLoading["participant"] = "fable"
        fableLoading["runtime_pid"] = NSNull()
        fableLoading["loopback_port"] = NSNull()
        XCTAssertEqual(category(decoder.decode(line: data(fableLoading))), .unsupportedCombination)
    }

    func testFactoryDerivesAllowlistedFieldsAndValidatedRuntimeIdentity() throws {
        let start = protocolDate("2026-10-02T13:59:50Z")
        let now = protocolDate("2026-10-02T14:00:00Z")
        let resolver = ProtocolIdentityResolver(identity: .init(executableBasename: "llama-server", startedAt: start))
        let factory = RoundtableRecordFactory(resolver: resolver, activityID: { UUID(uuidString: ids.activity)! })

        let record = try factory.makeBeginRecord(
            participant: .gemma, phase: .synthesis, stage: .generation,
            runtimePID: 43_210, loopbackPort: 54_321,
            sessionID: UUID(uuidString: ids.session)!, now: now
        )

        XCTAssertEqual(record.activityID, UUID(uuidString: ids.activity)!)
        XCTAssertEqual(record.producerID, RoundtableProducerProfile.producerID)
        XCTAssertEqual(record.participantRole, .strategicArchitectSynthesizer)
        XCTAssertEqual(record.runtimeFamily, .llamaCpp)
        XCTAssertEqual(record.runtimeIdentifier, .gemma4_26BA4BQ8)
        XCTAssertEqual(record.route, .onDeviceLoopback)
        XCTAssertEqual(record.runtimeStartedAt, start)
        XCTAssertEqual(record.startedAt, now)
        XCTAssertEqual(record.expiresAt, now.addingTimeInterval(45))
        let encoded = try JSONEncoder().encode(record)
        let text = try XCTUnwrap(String(data: encoded, encoding: .utf8))
        XCTAssertFalse(text.contains("54321"), "ephemeral loopback port must not be persisted")
    }

    func testFactoryRejectsWrongExecutableAndBuildsCloudWithoutLocalIdentity() throws {
        let now = protocolDate("2026-10-02T14:00:00Z")
        let wrong = RoundtableRecordFactory(resolver: ProtocolIdentityResolver(
            identity: .init(executableBasename: "ollama", startedAt: now)
        ))
        XCTAssertThrowsError(try wrong.makeBeginRecord(
            participant: .gemma, phase: .answer, stage: .generation,
            runtimePID: 43_210, loopbackPort: 54_321, sessionID: UUID(), now: now
        ))

        let cloud = try wrong.makeBeginRecord(
            participant: .fable, phase: .critique, stage: .generation,
            runtimePID: nil, loopbackPort: nil, sessionID: UUID(), now: now
        )
        XCTAssertEqual(cloud.route, .cloud)
        XCTAssertNil(cloud.runtimePID)
        XCTAssertNil(cloud.runtimeStartedAt)
    }

    func testResponsesExposeOnlyBoundedCodesAndGeneratedIdentifiers() throws {
        let success = ReporterResponse.success(
            requestID: UUID(uuidString: ids.request)!,
            sessionID: UUID(uuidString: ids.session)!
        )
        let failure = ReporterResponse.failure(
            requestID: UUID(uuidString: ids.request)!, code: .invalidRequest
        )
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        let successObject = try JSONSerialization.jsonObject(with: encoder.encode(success)) as! [String: Any]
        let failureObject = try JSONSerialization.jsonObject(with: encoder.encode(failure)) as! [String: Any]
        XCTAssertEqual(Set(successObject.keys), ["request_id", "status", "session_id"])
        XCTAssertEqual(Set(failureObject.keys), ["request_id", "status", "error_code"])
        XCTAssertEqual(failureObject["error_code"] as? String, "invalid_request")
        XCTAssertFalse(String(data: try encoder.encode(failure), encoding: .utf8)!.contains("caller"))
    }
}

private final class ReaderResultBox: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Result<Data?, Error>?

    var value: Result<Data?, Error>? { lock.withLock { stored } }
    func store(_ value: Result<Data?, Error>) { lock.withLock { stored = value } }
}

private let ids = (
    request: "11111111-1111-4111-8111-111111111111",
    session: "33333333-3333-4333-8333-333333333333",
    activity: "22222222-2222-4222-8222-222222222222"
)

private struct ProtocolIdentityResolver: RuntimeProcessIdentityResolving {
    let identity: RuntimeProcessIdentity
    func resolve(pid: pid_t) throws -> RuntimeProcessIdentity { identity }
}

private func localBeginObject() -> [String: Any] {
    [
        "request_id": ids.request, "command": "begin", "session_id": ids.session,
        "participant": "gemma", "phase": "answer", "stage": "loading",
        "runtime_pid": 43_210, "loopback_port": 54_321
    ]
}

private func localBeginData() -> Data { data(localBeginObject()) }
private func data(_ object: [String: Any]) -> Data { try! JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]) }
private func category(_ result: Result<ReporterRequest, ReporterProtocolError>) -> ReporterProtocolError.Category? {
    if case let .failure(error) = result { return error.category }
    return nil
}
private func protocolDate(_ value: String) -> Date { ISO8601DateFormatter().date(from: value)! }
