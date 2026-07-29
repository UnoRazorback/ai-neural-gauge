import XCTest
@testable import AI_Neural_Gauge

final class ProcessGroupingTests: XCTestCase {
    func testGroupsHelpersUnderTheirRootApp() {
        let records = [
            record(pid: 10, ppid: 1, commandName: "Claude", arguments: "Claude", cpuPercent: 5),
            record(pid: 11, ppid: 10, commandName: "node", arguments: "node server.js", cpuPercent: 40),
            record(pid: 20, ppid: 1, commandName: "Ollama", arguments: "Ollama serve", cpuPercent: 90)
        ]

        let groups = ProcessGrouper.group(AIProcessClassifier().classify(records))

        XCTAssertEqual(groups.map(\.name), ["Ollama", "Claude"])
        XCTAssertEqual(groups[0].processCount, 1)
        XCTAssertEqual(groups[1].processCount, 2)
        XCTAssertEqual(groups[1].totalCPUPercent, 45, accuracy: 0.01)
        XCTAssertEqual(groups[1].processes.map(\.record.pid), [11, 10])
    }

    func testFlagsLowCpuGroupsAsIdle() {
        let records = [
            record(pid: 30, ppid: 1, commandName: "Cursor", arguments: "Cursor", cpuPercent: 0.3)
        ]

        let groups = ProcessGrouper.group(AIProcessClassifier().classify(records))

        XCTAssertEqual(groups.count, 1)
        XCTAssertTrue(groups[0].isIdle)
    }

    private func record(
        pid: Int,
        ppid: Int,
        commandName: String,
        arguments: String,
        cpuPercent: Double
    ) -> ProcessRecord {
        ProcessRecord(
            pid: pid,
            ppid: ppid,
            cpuPercent: cpuPercent,
            memoryPercent: 0.1,
            rssKilobytes: 1024,
            commandName: commandName,
            arguments: arguments
        )
    }
}
