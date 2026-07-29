import Foundation

public struct AppGroup: Equatable, Identifiable, Sendable {
    public let name: String
    public let processes: [ClassifiedProcess]
    public let totalCPUPercent: Double
    public let totalMemoryBytes: Int64

    public var id: String { name }
    public var processCount: Int { processes.count }
    public var isIdle: Bool { totalCPUPercent < 1.0 }

    public var memoryDisplay: String {
        MemoryDisplayFormatter.format(totalMemoryBytes)
    }

    public init(name: String, processes: [ClassifiedProcess]) {
        self.name = name
        self.processes = processes.sorted {
            if $0.record.cpuPercent != $1.record.cpuPercent {
                return $0.record.cpuPercent > $1.record.cpuPercent
            }
            return $0.record.pid < $1.record.pid
        }
        totalCPUPercent = processes.reduce(0) { $0 + $1.record.cpuPercent }
        totalMemoryBytes = processes.reduce(0) { $0 + $1.record.memoryBytes }
    }
}

public enum ProcessGrouper {
    public static func group(_ processes: [ClassifiedProcess]) -> [AppGroup] {
        Dictionary(grouping: processes, by: \.rootName)
            .map { AppGroup(name: $0.key, processes: $0.value) }
            .sorted {
                if $0.totalCPUPercent != $1.totalCPUPercent {
                    return $0.totalCPUPercent > $1.totalCPUPercent
                }
                return $0.name < $1.name
            }
    }
}

enum MemoryDisplayFormatter {
    static func format(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useMB, .useGB]
        formatter.countStyle = .memory
        formatter.includesUnit = true
        formatter.isAdaptive = true
        return formatter.string(fromByteCount: bytes)
    }
}
