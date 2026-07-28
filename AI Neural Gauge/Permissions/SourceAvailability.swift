import Foundation

public enum SourceAvailability: Equatable, Sendable {
    case available
    case permissionDenied(message: String)
    case unsupported(message: String)
    case failed(message: String)

    public var diagnosticMessage: String? {
        switch self {
        case .available: nil
        case let .permissionDenied(message), let .unsupported(message), let .failed(message): message
        }
    }
}

public struct WorkloadSample: Equatable, Sendable {
    public let activities: [WorkloadActivity]
    public let sources: [String: SourceAvailability]

    public init(activities: [WorkloadActivity], sources: [String: SourceAvailability]) {
        self.activities = activities
        self.sources = sources
    }

    public static let unavailable = WorkloadSample(activities: [], sources: [:])
}

public protocol LocalModelSampling: Sendable {
    func sample() -> [WorkloadActivity]
}

private struct LocalModelSample: Sendable {
    let activities: [WorkloadActivity]
    let sampledAt: Date
}

/// Coordinates local workload sources while limiting loopback model polling to at
/// least fifteen-second intervals.
public actor WorkloadSourceSampler {
    private let claude = ClaudeCodeSessionScanner()
    private let codex = CodexSessionScanner()
    private let browser: BrowserActivityScanner
    private var lastLocalModelSampleAt = Date.distantPast
    private var cachedLocalModels: [WorkloadActivity] = []
    private var inFlightLocalModelSample: (id: UUID, task: Task<LocalModelSample, Never>)?
    private let localModelInterval: TimeInterval
    private let ollamaSample: @Sendable () -> [WorkloadActivity]
    private let lmStudioSample: @Sendable () -> [WorkloadActivity]
    private let localModelSampleJoinObserver: @Sendable () async -> Void

    public init(
        browser: BrowserActivityScanner = BrowserActivityScanner(),
        ollamaSample: @escaping @Sendable () -> [WorkloadActivity] = { OllamaStatusClient().sample() },
        lmStudioSample: @escaping @Sendable () -> [WorkloadActivity] = { LMStudioStatusClient().sample() },
        localModelInterval: TimeInterval = 15
    ) {
        self.browser = browser
        self.ollamaSample = ollamaSample
        self.lmStudioSample = lmStudioSample
        self.localModelInterval = max(15, localModelInterval)
        localModelSampleJoinObserver = {}
    }

    init(
        browser: BrowserActivityScanner,
        ollamaSample: @escaping @Sendable () -> [WorkloadActivity],
        lmStudioSample: @escaping @Sendable () -> [WorkloadActivity],
        localModelInterval: TimeInterval = 15,
        localModelSampleJoinObserver: @escaping @Sendable () async -> Void
    ) {
        self.browser = browser
        self.ollamaSample = ollamaSample
        self.lmStudioSample = lmStudioSample
        self.localModelInterval = max(15, localModelInterval)
        self.localModelSampleJoinObserver = localModelSampleJoinObserver
    }

    public func sample(now: Date = .now, forceLocalModels: Bool = false) async -> WorkloadSample {
        let browser = self.browser
        let claude = self.claude
        let codex = self.codex
        async let browserSample = browser.scan(now: now)
        async let sessionActivities: [WorkloadActivity] = Self.offMain { claude.scan(now: now) + codex.scan(now: now) }

        await refreshLocalModels(now: now, forceLocalModels: forceLocalModels)

        let browserResult = await browserSample
        let sessions = await sessionActivities
        let activities = sessions + cachedLocalModels + browserResult.activities
        return WorkloadSample(
            activities: activities.sorted { ($0.lastActivity ?? .distantPast) > ($1.lastActivity ?? .distantPast) },
            sources: [
                "claudeCode": .available,
                "codex": .available,
                "ollama": .available,
                "lmStudio": .available,
                "browser": browserResult.availability
            ]
        )
    }

    private static func offMain<Value: Sendable>(_ operation: @escaping @Sendable () -> Value) async -> Value {
        await Task.detached(operation: operation).value
    }

    private func refreshLocalModels(now: Date, forceLocalModels: Bool) async {
        let sample: (id: UUID, task: Task<LocalModelSample, Never>)
        if let inFlightLocalModelSample {
            sample = inFlightLocalModelSample
            await localModelSampleJoinObserver()
        } else {
            let shouldPollLocalModels =
                forceLocalModels ||
                now.timeIntervalSince(lastLocalModelSampleAt) >= localModelInterval
            guard shouldPollLocalModels else { return }

            let ollamaSample = self.ollamaSample
            let lmStudioSample = self.lmStudioSample
            let id = UUID()
            let task = Task<LocalModelSample, Never> {
                let activities = await Self.offMain {
                    ollamaSample() + lmStudioSample()
                }
                return LocalModelSample(activities: activities, sampledAt: now)
            }
            sample = (id, task)
            inFlightLocalModelSample = sample
        }

        let result = await sample.task.value
        guard inFlightLocalModelSample?.id == sample.id else { return }
        cachedLocalModels = result.activities
        lastLocalModelSampleAt = result.sampledAt
        inFlightLocalModelSample = nil
    }
}
