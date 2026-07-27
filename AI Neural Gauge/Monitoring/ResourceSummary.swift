import Foundation

public struct ResourceSummary: Equatable, Sendable {
    public let totalCPUPercent: Double
    public let totalMemoryBytes: Int64
    public let knownCount: Int
    public let likelyHelperCount: Int
    public let possibleHelperCount: Int

    public var processCount: Int {
        knownCount + likelyHelperCount + possibleHelperCount
    }

    public var memoryDisplay: String {
        MemoryDisplayFormatter.format(totalMemoryBytes)
    }

    public init(
        totalCPUPercent: Double,
        totalMemoryBytes: Int64,
        knownCount: Int,
        likelyHelperCount: Int,
        possibleHelperCount: Int
    ) {
        self.totalCPUPercent = totalCPUPercent
        self.totalMemoryBytes = totalMemoryBytes
        self.knownCount = knownCount
        self.likelyHelperCount = likelyHelperCount
        self.possibleHelperCount = possibleHelperCount
    }

    public init(processes: [ClassifiedProcess]) {
        totalCPUPercent = processes.reduce(0) { $0 + $1.record.cpuPercent }
        totalMemoryBytes = processes.reduce(0) { $0 + $1.record.memoryBytes }
        knownCount = processes.filter { $0.confidence == .knownAI }.count
        likelyHelperCount = processes.filter { $0.confidence == .likelyHelper }.count
        possibleHelperCount = processes.filter { $0.confidence == .possibleHelper }.count
    }
}
