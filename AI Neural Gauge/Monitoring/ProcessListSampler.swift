import Foundation

public struct ProcessListSampler: Sendable {
    private let commandRunner: @Sendable ([String]) throws -> String

    public init() { commandRunner = Self.runCommand(_:) }

    public init(commandRunner: @escaping @Sendable ([String]) throws -> String) {
        self.commandRunner = commandRunner
    }

    public func sample() -> [ProcessRecord] { sampleResult().value }

    public func sampleResult() -> SampleResult<[ProcessRecord]> {
        do {
            let namesOutput = try commandRunner(["/bin/ps", "-arcwwwxo", "pid=,ppid=,pcpu=,pmem=,rss=,command="])
            let records = ProcessParser.parse(namesOutput)
            let argumentsOutput: String
            do {
                argumentsOutput = try commandRunner(["/bin/ps", "-awwwxo", "pid=,command="])
            } catch {
                return .failure(
                    source: .processList,
                    message: "Process arguments unavailable: \(error.localizedDescription)",
                    fallback: records
                )
            }
            let argumentsByPID = ProcessParser.parseArguments(argumentsOutput)
            let resolvedRecords = records.map { record in
                guard let arguments = argumentsByPID[record.pid] else { return record }
                return ProcessRecord(pid: record.pid, ppid: record.ppid, cpuPercent: record.cpuPercent, memoryPercent: record.memoryPercent, rssKilobytes: record.rssKilobytes, commandName: record.commandName, arguments: arguments)
            }
            return .success(resolvedRecords)
        } catch {
            return .failure(source: .processList, message: "Process sampling failed: \(error.localizedDescription)", fallback: [])
        }
    }

    private static func runCommand(_ arguments: [String]) throws -> String {
        guard let executable = arguments.first else { return "" }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = Array(arguments.dropFirst())
        let output = Pipe()
        let error = Pipe()
        process.standardOutput = output
        process.standardError = error
        try process.run()
        let outputData = output.fileHandleForReading.readDataToEndOfFile()
        let errorData = error.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            let message = String(data: errorData, encoding: .utf8) ?? "exit \(process.terminationStatus)"
            throw SamplingCommandError.failed(message.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return String(data: outputData, encoding: .utf8) ?? ""
    }
}

enum SamplingCommandError: LocalizedError {
    case failed(String)
    var errorDescription: String? {
        switch self {
        case .failed(let message): message
        }
    }
}
