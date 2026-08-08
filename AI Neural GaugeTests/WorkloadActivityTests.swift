import XCTest
@testable import AI_Neural_Gauge

final class WorkloadActivityTests: XCTestCase {
    func testParsesClaudeCodeSessionTailWithoutPersistingProjectPath() {
        let activity = ClaudeCodeSessionParser.activity(
            fromTailLines: [
                #"{"type":"assistant","cwd":"/Users/example/private-project","message":{"model":"claude-opus","usage":{"input_tokens":12,"cache_read_input_tokens":38000,"cache_creation_input_tokens":500,"output_tokens":420}}}"#
            ],
            lastModified: .fixture
        )

        XCTAssertEqual(activity?.kind, .claudeCode)
        XCTAssertEqual(activity?.title, "Recent session")
        XCTAssertEqual(activity?.model, "claude-opus")
        XCTAssertEqual(activity?.contextUsedTokens, 38_512)
        XCTAssertEqual(activity?.tokensOut, 420)
        XCTAssertEqual(activity?.route, .cloudLikely)
        XCTAssertFalse(activity?.nameDisplay.contains("private-project") == true)
    }

    func testParsesCodexRolloutIntoActivityWithoutPersistingProjectPath() {
        let activity = CodexSessionParser.activity(
            fromLines: [
                #"{"type":"session_meta","payload":{"cwd":"/Users/example/secret-project"}}"#,
                #"{"type":"turn_context","payload":{"model":"gpt-5.4"}}"#,
                #"{"type":"event_msg","payload":{"info":{"total_token_usage":{"input_tokens":24938106,"output_tokens":82871},"last_token_usage":{"input_tokens":30261}}}}"#
            ],
            lastModified: .fixture
        )

        XCTAssertEqual(activity?.kind, .codex)
        XCTAssertEqual(activity?.title, "Recent session")
        XCTAssertEqual(activity?.model, "gpt-5.4")
        XCTAssertEqual(activity?.contextUsedTokens, 30_261)
        XCTAssertEqual(activity?.tokensIn, 24_938_106)
        XCTAssertEqual(activity?.tokensOut, 82_871)
    }

    func testParsesLoadedOllamaAndLMStudioModels() {
        let ollama = OllamaResponseParser.activities(fromJSON: Data(#"{"models":[{"name":"llama3.2:latest","size_vram":4700000000}]}"#.utf8))
        let studio = LMStudioResponseParser.activities(fromJSON: Data(#"{"data":[{"id":"qwen2.5-14b","state":"loaded"},{"id":"phi-4","state":"not-loaded"}]}"#.utf8))

        XCTAssertEqual(ollama.first?.model, "llama3.2:latest")
        XCTAssertEqual(ollama.first?.memoryBytes, 4_700_000_000)
        XCTAssertEqual(studio.map(\.model), ["qwen2.5-14b"])
        XCTAssertEqual(studio.first?.route, .local)
    }

    func testOllamaValidEmptyResponseIsAvailable() {
        let client = OllamaStatusClient(responseLoader: { _ in
            .response(statusCode: 200, data: Data(#"{"models":[]}"#.utf8))
        })

        let sample = client.sample()

        XCTAssertEqual(sample.activities, [])
        XCTAssertEqual(sample.availability, .available)
    }

    func testLMStudioValidEmptyResponseIsAvailable() {
        let client = LMStudioStatusClient(responseLoader: { _ in
            .response(statusCode: 200, data: Data(#"{"data":[]}"#.utf8))
        })

        let sample = client.sample()

        XCTAssertEqual(sample.activities, [])
        XCTAssertEqual(sample.availability, .available)
    }

    func testOllamaFailuresAreNotAvailable() {
        let failures: [LoopbackResponse] = [
            .noResponse,
            .transportFailure,
            .timedOut,
            .response(statusCode: 503, data: Data(#"{"models":[]}"#.utf8)),
            .response(statusCode: 200, data: Data(#"{"unexpected":[]}"#.utf8))
        ]

        for failure in failures {
            let sample = OllamaStatusClient(responseLoader: { _ in failure }).sample()
            XCTAssertNotEqual(sample.availability, .available)
            XCTAssertEqual(sample.activities, [])
        }
    }

    func testLMStudioFailuresAreNotAvailable() {
        let failures: [LoopbackResponse] = [
            .noResponse,
            .transportFailure,
            .timedOut,
            .response(statusCode: 503, data: Data(#"{"data":[]}"#.utf8)),
            .response(statusCode: 200, data: Data(#"{"unexpected":[]}"#.utf8))
        ]

        for failure in failures {
            let sample = LMStudioStatusClient(responseLoader: { _ in failure }).sample()
            XCTAssertNotEqual(sample.availability, .available)
            XCTAssertEqual(sample.activities, [])
        }
    }

    func testOllamaLoadedModelIsNotClaimedAsActive() {
        let client = OllamaStatusClient(responseLoader: { _ in
            .response(statusCode: 200, data: Data(#"{"models":[{"name":"qwen","size_vram":8}]}"#.utf8))
        })

        let sample = client.sample(now: Date(timeIntervalSince1970: 100))

        XCTAssertEqual(sample.backendState.status, .loaded)
        XCTAssertEqual(sample.backendState.model, "qwen")
        XCTAssertEqual(sample.backendState.provenance, .backendReported)
    }

    func testHealthyEmptyBackendIsIdle() {
        let client = LMStudioStatusClient(responseLoader: { _ in
            .response(statusCode: 200, data: Data(#"{"data":[]}"#.utf8))
        })

        XCTAssertEqual(client.sample(now: .fixture).backendState.status, .idle)
    }

    func testTransportFailureIsDisconnectedNotIdle() {
        let client = OllamaStatusClient(responseLoader: { _ in .transportFailure })

        XCTAssertEqual(client.sample(now: .fixture).backendState.status, .disconnected)
    }

    func testRespondingBackendWithoutActivityCapabilityIsUnavailableNotActive() {
        let client = LMStudioStatusClient(responseLoader: { _ in
            .response(statusCode: 200, data: Data(#"{"data":[{"id":"qwen"}]}"#.utf8))
        })

        XCTAssertEqual(client.sample(now: .fixture).backendState.status, .activityUnavailable)
    }

    func testLoadedStateDoesNotSayActive() {
        let timestamp = Date(timeIntervalSince1970: 1_700_000_000)
        let state = LocalBackendState(
            backend: .ollama,
            status: .loaded,
            model: "qwen",
            provenance: .backendReported,
            sampledAt: timestamp,
            isStale: false,
            failureMessage: nil
        )

        XCTAssertEqual(state.displayText(now: timestamp), "Loaded · qwen · activity unavailable")
    }

    func testStaleStateShowsAgeAndCurrentFailure() {
        let timestamp = Date(timeIntervalSince1970: 1_700_000_000)
        let state = LocalBackendState(
            backend: .ollama,
            status: .loaded,
            model: "qwen",
            provenance: .backendReported,
            sampledAt: timestamp,
            isStale: true,
            failureMessage: "backend disconnected"
        )

        XCTAssertEqual(
            state.displayText(now: timestamp.addingTimeInterval(28)),
            "Loaded · qwen · 28s ago · backend disconnected"
        )
    }

    func testStaleStateFormatsWholeMinuteAndHourAges() {
        let timestamp = Date(timeIntervalSince1970: 1_700_000_000)
        let state = LocalBackendState(
            backend: .ollama,
            status: .idle,
            model: nil,
            provenance: .backendReported,
            sampledAt: timestamp,
            isStale: true,
            failureMessage: nil
        )

        XCTAssertEqual(state.displayText(now: timestamp.addingTimeInterval(119)), "Idle · 1m ago")
        XCTAssertEqual(state.displayText(now: timestamp.addingTimeInterval(7_199)), "Idle · 1h ago")
    }
}

private extension Date {
    static let fixture = Date(timeIntervalSince1970: 1_700_000_000)
}
