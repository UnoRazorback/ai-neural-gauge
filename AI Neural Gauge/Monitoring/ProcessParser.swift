import Foundation

public enum ProcessParser {
    public static func parse(_ output: String) -> [ProcessRecord] {
        output
            .split(whereSeparator: \.isNewline)
            .compactMap { parseLine(String($0)) }
    }

    public static func parseArguments(_ output: String) -> [Int: String] {
        var argumentsByPID: [Int: String] = [:]

        for line in output.split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            let parts = trimmed.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
            guard parts.count == 2, let pid = Int(parts[0]) else { continue }
            argumentsByPID[pid] = String(parts[1])
        }

        return argumentsByPID
    }

    private static func parseLine(_ line: String) -> ProcessRecord? {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let parts = trimmed.split(separator: " ", maxSplits: 5, omittingEmptySubsequences: true)
        guard parts.count == 6,
              let pid = Int(parts[0]),
              let ppid = Int(parts[1]),
              let cpuPercent = Double(parts[2]),
              let memoryPercent = Double(parts[3]),
              let rssKilobytes = Int(parts[4])
        else {
            return nil
        }

        let command = String(parts[5])
        return ProcessRecord(
            pid: pid,
            ppid: ppid,
            cpuPercent: cpuPercent,
            memoryPercent: memoryPercent,
            rssKilobytes: rssKilobytes,
            commandName: commandName(from: command),
            arguments: command
        )
    }

    private static func commandName(from command: String) -> String {
        guard let firstToken = command.split(separator: " ").first else { return "" }
        if firstToken.hasPrefix("/") {
            return URL(fileURLWithPath: String(firstToken)).lastPathComponent
        }

        return command
    }
}

public struct ProcessListSampler: Sendable {
    private let commandRunner: @Sendable ([String]) throws -> String

    public init() {
        commandRunner = Self.runCommand(_:)
    }

    public init(commandRunner: @escaping @Sendable ([String]) throws -> String) {
        self.commandRunner = commandRunner
    }

    public func sample() -> [ProcessRecord] {
        do {
            let namesOutput = try commandRunner([
                "/bin/ps",
                "-arcwwwxo",
                "pid=,ppid=,pcpu=,pmem=,rss=,command="
            ])
            let records = ProcessParser.parse(namesOutput)
            let argumentsByPID = (try? commandRunner([
                "/bin/ps",
                "-awwwxo",
                "pid=,command="
            ])).map(ProcessParser.parseArguments) ?? [:]

            guard !argumentsByPID.isEmpty else { return records }

            return records.map { record in
                guard let arguments = argumentsByPID[record.pid] else { return record }
                return ProcessRecord(
                    pid: record.pid,
                    ppid: record.ppid,
                    cpuPercent: record.cpuPercent,
                    memoryPercent: record.memoryPercent,
                    rssKilobytes: record.rssKilobytes,
                    commandName: record.commandName,
                    arguments: arguments
                )
            }
        } catch {
            return []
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
            throw ProcessListSamplerError.commandFailed(message)
        }

        return String(data: outputData, encoding: .utf8) ?? ""
    }
}

private enum ProcessListSamplerError: Error {
    case commandFailed(String)
}
