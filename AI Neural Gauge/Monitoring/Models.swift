import Foundation

public struct ProcessRecord: Equatable, Identifiable, Sendable {
    public let pid: Int
    public let ppid: Int
    public let cpuPercent: Double
    public let memoryPercent: Double
    public let rssKilobytes: Int
    public let commandName: String
    public let arguments: String

    public var id: Int { pid }

    public var memoryBytes: Int64 {
        Int64(rssKilobytes) * 1024
    }

    public init(
        pid: Int,
        ppid: Int,
        cpuPercent: Double,
        memoryPercent: Double,
        rssKilobytes: Int,
        commandName: String,
        arguments: String
    ) {
        self.pid = pid
        self.ppid = ppid
        self.cpuPercent = cpuPercent
        self.memoryPercent = memoryPercent
        self.rssKilobytes = rssKilobytes
        self.commandName = commandName
        self.arguments = arguments
    }
}

public enum AIConfidence: String, Equatable, Sendable {
    case knownAI = "Known AI"
    case likelyHelper = "Likely helper"
    case possibleHelper = "Possible AI helper"
}

public struct ClassifiedProcess: Equatable, Identifiable, Sendable {
    public let record: ProcessRecord
    public let confidence: AIConfidence
    public let reason: String
    public let rootName: String

    public var id: Int { record.pid }

    public init(record: ProcessRecord, confidence: AIConfidence, reason: String, rootName: String? = nil) {
        self.record = record
        self.confidence = confidence
        self.reason = reason
        self.rootName = rootName ?? record.commandName
    }
}
