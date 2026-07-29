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
