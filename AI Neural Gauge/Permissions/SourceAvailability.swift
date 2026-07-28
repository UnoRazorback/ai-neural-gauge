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
    func sample() -> LocalModelSourceSample
}

public struct LocalModelSourceSample: Equatable, Sendable {
    public let activities: [WorkloadActivity]
    public let availability: SourceAvailability

    public init(
        activities: [WorkloadActivity],
        availability: SourceAvailability
    ) {
        self.activities = activities
        self.availability = availability
    }

    public static func failed(message: String) -> LocalModelSourceSample {
        LocalModelSourceSample(
            activities: [],
            availability: .failed(message: message)
        )
    }
}

private struct LocalModelSample: Sendable {
    let ollama: LocalModelSourceSample
    let lmStudio: LocalModelSourceSample
    let sampledAt: Date

    var activities: [WorkloadActivity] {
        ollama.activities + lmStudio.activities
    }
}

/// Coordinates local workload sources while limiting loopback model polling to at
/// least fifteen-second intervals.
public actor WorkloadSourceSampler {
    private let claude = ClaudeCodeSessionScanner()
    private let codex = CodexSessionScanner()
    private let browser: BrowserActivityScanner
    private var lastLocalModelSampleAt = Date.distantPast
    private var cachedLocalModels: LocalModelSample?
    private var inFlightLocalModelSample: (id: UUID, task: Task<LocalModelSample, Never>)?
    private let localModelInterval: TimeInterval
    private let ollamaSample: @Sendable () -> LocalModelSourceSample
    private let lmStudioSample: @Sendable () -> LocalModelSourceSample
    private let localModelSampleJoinObserver: @Sendable () async -> Void

    public init(
        browser: BrowserActivityScanner = BrowserActivityScanner(),
        ollamaSample: @escaping @Sendable () -> LocalModelSourceSample = { OllamaStatusClient().sample() },
        lmStudioSample: @escaping @Sendable () -> LocalModelSourceSample = { LMStudioStatusClient().sample() },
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
        ollamaSample: @escaping @Sendable () -> LocalModelSourceSample,
        lmStudioSample: @escaping @Sendable () -> LocalModelSourceSample,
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
        let localModels = cachedLocalModels
        let activities = sessions + (localModels?.activities ?? []) + browserResult.activities
        return WorkloadSample(
            activities: activities.sorted { ($0.lastActivity ?? .distantPast) > ($1.lastActivity ?? .distantPast) },
            sources: [
                "claudeCode": .available,
                "codex": .available,
                "ollama": localModels?.ollama.availability
                    ?? .failed(message: "Local endpoint has not been sampled."),
                "lmStudio": localModels?.lmStudio.availability
                    ?? .failed(message: "Local endpoint has not been sampled."),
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
                await Self.offMain {
                    LocalModelSample(
                        ollama: ollamaSample(),
                        lmStudio: lmStudioSample(),
                        sampledAt: now
                    )
                }
            }
            sample = (id, task)
            inFlightLocalModelSample = sample
        }

        let result = await sample.task.value
        guard inFlightLocalModelSample?.id == sample.id else { return }
        cachedLocalModels = result
        lastLocalModelSampleAt = result.sampledAt
        inFlightLocalModelSample = nil
    }
}
