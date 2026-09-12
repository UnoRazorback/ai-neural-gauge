import XCTest
@testable import AI_Neural_Gauge

final class AIProcessClassifierTests: XCTestCase {
    func testLlamaServerNameIsObservationWithoutVerifiedIdentity() {
        let result = AIProcessClassifier().classify([
            record(pid: 301, ppid: 1, commandName: "llama-server", arguments: "/tmp/llama-server"),
            record(pid: 302, ppid: 1, commandName: "llama-server-backup", arguments: "/tmp/llama-server-backup")
        ])
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result.first?.confidence, .possibleHelper)
        XCTAssertEqual(result.first?.rootName, "llama.cpp (process observed)")
        XCTAssertEqual(result.first?.reason, "Process name observed; backend identity and inference not verified")
    }

    func testClassifiesExactLocalOCRTargetsWithoutCreatingGenericMatches() {
        let records = [
            record(pid: 201, ppid: 1, commandName: "LocalOCR Studio", arguments: "/Applications/LocalOCR Studio.app/Contents/MacOS/LocalOCR Studio"),
            record(pid: 202, ppid: 1, commandName: "localocr-mcp", arguments: "/Applications/LocalOCR Studio.app/Contents/Helpers/localocr-mcp"),
            record(pid: 203, ppid: 1, commandName: "localocr", arguments: "/Applications/LocalOCR Studio.app/Contents/Helpers/localocr"),
            record(pid: 204, ppid: 1, commandName: "localocr-backup", arguments: "/tmp/localocr-backup"),
            record(pid: 205, ppid: 1, commandName: "python3", arguments: "python3 /tmp/localocr-mcp-notes.py")
        ]

        let names = Dictionary(uniqueKeysWithValues: AIProcessClassifier().classify(records).map { ($0.record.pid, $0.rootName) })
        XCTAssertEqual(names[201], "LocalOCR Studio")
        XCTAssertEqual(names[202], "LocalOCR MCP")
        XCTAssertEqual(names[203], "LocalOCR CLI")
        XCTAssertNil(names[204])
        XCTAssertNil(names[205])
    }

    func testClassifiesKnownAIProcesses() {
        let records = [
            record(pid: 10, ppid: 1, commandName: "Claude", arguments: "Claude"),
            record(pid: 11, ppid: 1, commandName: "Codex", arguments: "Codex app-server --analytics-default-enabled"),
            record(pid: 12, ppid: 1, commandName: "Safari", arguments: "Safari")
        ]

        let classified = AIProcessClassifier().classify(records)

        XCTAssertEqual(classified.map(\.record.pid), [10, 11])
        XCTAssertEqual(classified.map(\.confidence), [.knownAI, .knownAI])
        XCTAssertEqual(classified[0].reason, "Known AI app: Claude")
        XCTAssertEqual(classified[1].reason, "Known AI app: Codex")
    }

    func testClassifiesChildRuntimeAsLikelyHelper() {
        let records = [
            record(pid: 20, ppid: 1, commandName: "Claude", arguments: "Claude"),
            record(pid: 21, ppid: 20, commandName: "node", arguments: "node /tmp/agent/server.js"),
            record(pid: 22, ppid: 21, commandName: "python3", arguments: "python3 /tmp/model-helper.py")
        ]

        let classified = AIProcessClassifier().classify(records)

        XCTAssertEqual(classified.map(\.record.pid), [20, 21, 22])
        XCTAssertEqual(classified[1].confidence, .likelyHelper)
        XCTAssertEqual(classified[1].reason, "Child of Claude")
        XCTAssertEqual(classified[2].confidence, .likelyHelper)
        XCTAssertEqual(classified[2].reason, "Descendant of Claude")
    }

    func testClassifiesWeakArgumentMatchAsPossibleHelper() {
        let records = [
            record(
                pid: 30,
                ppid: 1,
                commandName: "python3",
                arguments: "python3 /Users/example/Claude Code/tools/local-llm-helper.py"
            )
        ]

        let classified = AIProcessClassifier().classify(records)

        XCTAssertEqual(classified.count, 1)
        XCTAssertEqual(classified[0].confidence, .possibleHelper)
        XCTAssertEqual(classified[0].reason, "Matched AI-related command arguments")
    }

    func testExcludesUnrelatedProcesses() {
        let records = [
            record(pid: 40, ppid: 1, commandName: "WindowServer", arguments: "WindowServer -daemon"),
            record(pid: 41, ppid: 1, commandName: "node", arguments: "node /Users/example/site/index.js")
        ]

        XCTAssertTrue(AIProcessClassifier().classify(records).isEmpty)
    }

    func testDoesNotTreatNormalMacAgentsAsPossibleHelpers() {
        let records = [
            record(pid: 50, ppid: 1, commandName: "UserEventAgent", arguments: "UserEventAgent"),
            record(pid: 51, ppid: 1, commandName: "PowerUIAgent", arguments: "PowerUIAgent"),
            record(pid: 52, ppid: 1, commandName: "iconservicesagent", arguments: "iconservicesagent")
        ]

        XCTAssertTrue(AIProcessClassifier().classify(records).isEmpty)
    }

    func testDoesNotMatchWeakTokensInsideOtherWords() {
        let records = [
            record(pid: 70, ppid: 1, commandName: "betaenrollmentd", arguments: "/usr/libexec/betaenrollmentd"),
            record(pid: 71, ppid: 1, commandName: "python3", arguments: "/usr/bin/python3 enrollment-tool.py")
        ]

        XCTAssertTrue(AIProcessClassifier().classify(records).isEmpty)
    }

    func testStillMatchesHyphenatedWeakTokens() {
        let records = [
            record(pid: 72, ppid: 1, commandName: "python3", arguments: "python3 run-llm.py --local-llm")
        ]

        let classified = AIProcessClassifier().classify(records)

        XCTAssertEqual(classified.count, 1)
        XCTAssertEqual(classified[0].confidence, .possibleHelper)
    }

    func testExcludedNamesAreNeverClassified() {
        let records = [
            record(pid: 73, ppid: 1, commandName: "betaenrollmentagent", arguments: "betaenrollmentagent --llm")
        ]

        XCTAssertTrue(AIProcessClassifier().classify(records).isEmpty)
    }

    func testSortsByCPUDescendingSoTopConsumersAreFirst() {
        let records = [
            record(pid: 60, ppid: 1, commandName: "Claude", arguments: "Claude", cpuPercent: 2.0),
            record(pid: 61, ppid: 1, commandName: "Ollama", arguments: "Ollama", cpuPercent: 88.5),
            record(pid: 62, ppid: 1, commandName: "Codex", arguments: "Codex", cpuPercent: 14.0)
        ]

        let classified = AIProcessClassifier().classify(records)

        XCTAssertEqual(classified.map(\.record.pid), [61, 62, 60])
    }

    func testGroupsCurrentSharedChatGPTCodexDesktopShellByBundlePath() {
        let records = [
            record(
                pid: 80,
                ppid: 1,
                commandName: "ChatGPT",
                arguments: "/Applications/Codex.app/Contents/MacOS/ChatGPT"
            ),
            record(
                pid: 81,
                ppid: 80,
                commandName: "Codex (Renderer)",
                arguments: "/Applications/Codex.app/Contents/Frameworks/Codex (Renderer).app/Contents/MacOS/Codex (Renderer)"
            ),
            record(
                pid: 82,
                ppid: 80,
                commandName: "codex",
                arguments: "/Applications/Codex.app/Contents/Resources/codex app-server"
            )
        ]

        let classified = AIProcessClassifier().classify(records)

        XCTAssertEqual(Set(classified.map(\.rootName)), ["ChatGPT / Codex"])
    }

    func testRecognizesPlaudDesktopAndOtherNamedAIApps() {
        let records = [
            record(pid: 90, ppid: 1, commandName: "Plaud", arguments: "/Applications/Plaud.app/Contents/MacOS/Plaud"),
            record(pid: 91, ppid: 1, commandName: "Microsoft 365 Copilot", arguments: "Microsoft 365 Copilot"),
            record(pid: 92, ppid: 1, commandName: "Perplexity", arguments: "/Applications/Perplexity.app/Contents/MacOS/Perplexity")
        ]

        let classified = AIProcessClassifier().classify(records)

        XCTAssertEqual(Set(classified.map(\.rootName)), ["PLAUD", "Microsoft 365 Copilot", "Perplexity"])
    }

    func testWeakArgumentProcessUnderKnownAppRollsUpToAncestor() {
        let records = [
            record(pid: 100, ppid: 1, commandName: "Claude", arguments: "/Applications/Claude.app/Contents/MacOS/Claude"),
            record(
                pid: 101,
                ppid: 100,
                commandName: "disclaimer",
                arguments: "/Applications/Claude.app/Contents/Helpers/disclaimer python -m ocr_service.server"
            )
        ]

        let classified = AIProcessClassifier().classify(records)
        let helper = classified.first { $0.record.pid == 101 }

        XCTAssertEqual(helper?.rootName, "Claude")
        XCTAssertEqual(helper?.confidence, .possibleHelper)
    }

    func testClassificationDoesNotDependOnAUserHomePath() {
        let record = ProcessRecord(
            pid: 42, ppid: 1, cpuPercent: 5, memoryPercent: 1,
            rssKilobytes: 100_000,
            commandName: "ollama",
            arguments: "/opt/homebrew/bin/ollama serve"
        )
        let result = AIProcessClassifier().classify([record])
        XCTAssertEqual(result.first?.rootName, "Ollama")
    }

    private func record(
        pid: Int,
        ppid: Int,
        commandName: String,
        arguments: String,
        cpuPercent: Double = 1.0,
        rssKilobytes: Int = 1024
    ) -> ProcessRecord {
        ProcessRecord(
            pid: pid,
            ppid: ppid,
            cpuPercent: cpuPercent,
            memoryPercent: 0.1,
            rssKilobytes: rssKilobytes,
            commandName: commandName,
            arguments: arguments
        )
    }
}
