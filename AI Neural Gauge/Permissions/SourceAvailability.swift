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

/// Coordinates local workload sources while limiting loopback model polling to at
/// least fifteen-second intervals.
public actor WorkloadSourceSampler {
    private let claude = ClaudeCodeSessionScanner()
    private let codex = CodexSessionScanner()
    private let browser: BrowserActivityScanner
    private var lastLocalModelSampleAt = Date.distantPast
    private var cachedLocalModels: [WorkloadActivity] = []
    private let localModelInterval: TimeInterval
    private let ollamaSample: @Sendable () -> [WorkloadActivity]
    private let lmStudioSample: @Sendable () -> [WorkloadActivity]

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
    }

    public func sample(now: Date = .now, forceLocalModels: Bool = false) async -> WorkloadSample {
        let browser = self.browser
        let claude = self.claude
        let codex = self.codex
        async let browserSample = browser.scan(now: now)
        async let sessionActivities: [WorkloadActivity] = Self.offMain { claude.scan(now: now) + codex.scan(now: now) }

        let shouldPollLocalModels =
            forceLocalModels ||
            now.timeIntervalSince(lastLocalModelSampleAt) >= localModelInterval

        if shouldPollLocalModels {
            let ollamaSample = self.ollamaSample
            let lmStudioSample = self.lmStudioSample
            cachedLocalModels = await Self.offMain {
                ollamaSample() + lmStudioSample()
            }
            lastLocalModelSampleAt = now
        }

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
}
