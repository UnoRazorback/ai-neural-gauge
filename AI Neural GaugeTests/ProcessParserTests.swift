import XCTest
@testable import AI_Neural_Gauge

final class ProcessParserTests: XCTestCase {
    func testParsesPsRowsWithArgumentsContainingSpaces() throws {
        let output = """
          32379 32350  32.0  0.5 721472 Claude Helper (Renderer) app.asar --renderer-client-id=8
          32402 32384  23.4  0.1 171728 Codex --start-stack-profiler --gpu-preferences=abc
        """

        let records = ProcessParser.parse(output)

        XCTAssertEqual(records.count, 2)
        XCTAssertEqual(records[0].pid, 32379)
        XCTAssertEqual(records[0].ppid, 32350)
        XCTAssertEqual(records[0].cpuPercent, 32.0, accuracy: 0.01)
        XCTAssertEqual(records[0].memoryPercent, 0.5, accuracy: 0.01)
        XCTAssertEqual(records[0].rssKilobytes, 721472)
        XCTAssertTrue(records[0].arguments.contains("Claude Helper"))
        XCTAssertTrue(records[1].arguments.contains("Codex --start-stack-profiler"))
    }

    func testSkipsHeaderAndMalformedRows() throws {
        let output = """
        PID PPID %CPU %MEM RSS COMMAND
        not a process row
        10 1 0.2 0.1 2048 /usr/bin/python3 script.py
        """

        let records = ProcessParser.parse(output)

        XCTAssertEqual(records.map(\.pid), [10])
        XCTAssertEqual(records[0].commandName, "python3")
    }

    func testKeepsBareExecutableNamesWithSpacesIntact() throws {
        let output = "  32379 32350  32.0  0.5 721472 Claude Helper (Renderer)"

        let records = ProcessParser.parse(output)

        XCTAssertEqual(records.count, 1)
        XCTAssertEqual(records[0].commandName, "Claude Helper (Renderer)")
    }

    func testParsesArgumentsOutputIntoPIDMap() throws {
        let output = """
          10 /usr/bin/python3 model-helper.py --model llama3
          11 /Applications/LM Studio.app/Contents/MacOS/LM Studio
          bad row
        """

        let argumentsByPID = ProcessParser.parseArguments(output)

        XCTAssertEqual(argumentsByPID.count, 2)
        XCTAssertEqual(argumentsByPID[10], "/usr/bin/python3 model-helper.py --model llama3")
        XCTAssertEqual(argumentsByPID[11], "/Applications/LM Studio.app/Contents/MacOS/LM Studio")
    }

    func testSamplerMergesFullArgumentsIntoRecords() throws {
        let sampler = ProcessListSampler { arguments in
            if arguments.contains("-arcwwwxo") {
                return "  10 1 5.0 0.1 1024 Claude Helper (Renderer)"
            }

            return "  10 /Applications/Claude.app/Contents/Frameworks/Claude Helper (Renderer).app/Contents/MacOS/Claude Helper (Renderer) --type=renderer"
        }

        let records = sampler.sample()

        XCTAssertEqual(records.count, 1)
        XCTAssertEqual(records[0].commandName, "Claude Helper (Renderer)")
        XCTAssertTrue(records[0].arguments.contains("--type=renderer"))
    }

    func testSamplerReportsArgumentQueryFailureWhilePreservingProcessRecords() throws {
        let sampler = ProcessListSampler { arguments in
            if arguments.contains("-arcwwwxo") {
                return "  10 1 5.0 0.1 1024 Claude"
            }
            throw SamplingCommandError.failed("arguments unavailable")
        }

        let result = sampler.sampleResult()

        guard case let .failure(source, message, fallback) = result else {
            return XCTFail("Expected argument sampling failure diagnostic")
        }
        XCTAssertEqual(source, .processList)
        XCTAssertEqual(message, "Process arguments unavailable: arguments unavailable")
        XCTAssertEqual(fallback.map(\.pid), [10])
    }
}
