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
}

private extension Date {
    static let fixture = Date(timeIntervalSince1970: 1_700_000_000)
}
