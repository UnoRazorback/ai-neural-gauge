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

/// Coordinates local workload sources and caches the combined result for at least
/// five seconds, so a refresh never repeatedly opens files or loopback sockets.
public actor WorkloadSourceSampler {
    private let claude = ClaudeCodeSessionScanner()
    private let codex = CodexSessionScanner()
    private let ollama = OllamaStatusClient()
    private let lmStudio = LMStudioStatusClient()
    private let browser: BrowserActivityScanner
    private var lastSampleAt = Date.distantPast
    private var cached = WorkloadSample.unavailable

    public init(browser: BrowserActivityScanner = BrowserActivityScanner()) {
        self.browser = browser
    }

    public func sample(now: Date = .now) async -> WorkloadSample {
        guard now.timeIntervalSince(lastSampleAt) >= 5 else { return cached }
        let browser = self.browser
        let claude = self.claude
        let codex = self.codex
        let ollama = self.ollama
        let lmStudio = self.lmStudio
        async let browserSample = browser.scan(now: now)
        async let sessionActivities: [WorkloadActivity] = Self.offMain { claude.scan(now: now) + codex.scan(now: now) }
        async let modelActivities: [WorkloadActivity] = Self.offMain { ollama.sample() + lmStudio.sample() }
        let browserResult = await browserSample
        let sessions = await sessionActivities
        let models = await modelActivities
        let activities = sessions + models + browserResult.activities
        cached = WorkloadSample(
            activities: activities.sorted { ($0.lastActivity ?? .distantPast) > ($1.lastActivity ?? .distantPast) },
            sources: [
                "claudeCode": .available,
                "codex": .available,
                "ollama": .available,
                "lmStudio": .available,
                "browser": browserResult.availability
            ]
        )
        lastSampleAt = now
        return cached
    }

    private static func offMain<Value: Sendable>(_ operation: @escaping @Sendable () -> Value) async -> Value {
        await Task.detached(operation: operation).value
    }
}
