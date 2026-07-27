import Foundation

public struct TrendBuffer: Sendable {
    public private(set) var samples: [HistorySample]
    private let window: TimeInterval

    public init(window: TimeInterval = 120, samples: [HistorySample] = []) {
        self.window = window
        self.samples = samples
    }

    public mutating func append(_ sample: HistorySample, now: Date) {
        samples.append(sample)
        let cutoff = now.addingTimeInterval(-window)
        samples.removeAll { $0.timestamp < cutoff }
        samples.sort { $0.timestamp < $1.timestamp }
    }
}
