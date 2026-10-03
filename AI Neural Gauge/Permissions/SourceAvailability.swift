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

public enum LocalBackendKind: String, Equatable, Sendable {
    case ollama = "Ollama"
    case lmStudio = "LM Studio"
    case llamaCpp = "llama.cpp"
}

public enum LocalBackendStatus: String, Equatable, Sendable {
    case active
    case loaded
    case idle
    case disconnected
    case activityUnavailable
}

public struct LocalBackendState: Equatable, Sendable {
    public let backend: LocalBackendKind
    public let status: LocalBackendStatus
    public let model: String?
    public let provenance: MetricProvenance
    public let sampledAt: Date
    public let isStale: Bool
    public let failureMessage: String?

    public init(
        backend: LocalBackendKind,
        status: LocalBackendStatus,
        model: String?,
        provenance: MetricProvenance,
        sampledAt: Date,
        isStale: Bool,
        failureMessage: String?
    ) {
        self.backend = backend
        self.status = status
        self.model = model
        self.provenance = provenance
        self.sampledAt = sampledAt
        self.isStale = isStale
        self.failureMessage = failureMessage
    }

    public var displayTitle: String {
        switch status {
        case .active: "Active"
        case .loaded: "Loaded"
        case .idle: "Idle"
        case .disconnected: "Disconnected"
        case .activityUnavailable: "Activity unavailable"
        }
    }

    public func displayText(now: Date) -> String {
        var parts = [displayTitle]
        if let model, !model.isEmpty {
            parts.append(model)
        }
        if isStale {
            parts.append(staleAgeText(now: now))
        } else if status == .loaded, failureMessage == nil {
            parts.append("activity unavailable")
        }
        if let failureMessage, !failureMessage.isEmpty {
            parts.append(failureMessage)
        }
        return parts.joined(separator: " · ")
    }

    public func accessibilityDescription(now: Date) -> String {
        "\(backend.rawValue), \(displayText(now: now)), \(provenance.accessibilityDescription)"
    }

    private func staleAgeText(now: Date) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(sampledAt)))
        return switch seconds {
        case 0 ..< 60: "\(seconds)s ago"
        case 60 ..< 3_600: "\(seconds / 60)m ago"
        default: "\(seconds / 3_600)h ago"
        }
    }
}

public struct WorkloadSample: Equatable, Sendable {
    public let activities: [WorkloadActivity]
    public let sources: [String: SourceAvailability]
    public let backendStates: [LocalBackendState]
    public let localAIActivityState: LocalAIActivitySourceState
    let aiActivityState: AIActivitySourceState
    let activeAIActivityRecords: [AIActivityRecord]

    public init(
        activities: [WorkloadActivity],
        sources: [String: SourceAvailability],
        backendStates: [LocalBackendState] = [],
        localAIActivityState: LocalAIActivitySourceState = .notConfigured
    ) {
        self.init(
            activities: activities, sources: sources, backendStates: backendStates,
            localAIActivityState: localAIActivityState, aiActivityState: .notConfigured,
            activeAIActivityRecords: []
        )
    }

    init(
        activities: [WorkloadActivity],
        sources: [String: SourceAvailability],
        backendStates: [LocalBackendState] = [],
        localAIActivityState: LocalAIActivitySourceState = .notConfigured,
        aiActivityState: AIActivitySourceState,
        activeAIActivityRecords: [AIActivityRecord]
    ) {
        self.activities = activities
        self.sources = sources
        self.backendStates = backendStates
        self.localAIActivityState = localAIActivityState
        self.aiActivityState = aiActivityState
        self.activeAIActivityRecords = activeAIActivityRecords
    }

    public static let unavailable = WorkloadSample(
        activities: [],
        sources: [:],
        backendStates: []
    )
}

public protocol LocalModelSampling: Sendable {
    func sample(now: Date) -> LocalModelSourceSample
}

public extension LocalModelSampling {
    func sample() -> LocalModelSourceSample {
        sample(now: .now)
    }
}

public struct LocalModelSourceSample: Equatable, Sendable {
    public let activities: [WorkloadActivity]
    public let availability: SourceAvailability
    public let backendState: LocalBackendState

    public init(
        activities: [WorkloadActivity],
        availability: SourceAvailability,
        backendState: LocalBackendState
    ) {
        self.activities = activities
        self.availability = availability
        self.backendState = backendState
    }

    public static func failed(
        backend: LocalBackendKind,
        message: String,
        sampledAt: Date
    ) -> LocalModelSourceSample {
        LocalModelSourceSample(
            activities: [],
            availability: .failed(message: message),
            backendState: LocalBackendState(
                backend: backend,
                status: .disconnected,
                model: nil,
                provenance: .backendReported,
                sampledAt: sampledAt,
                isStale: false,
                failureMessage: message
            )
        )
    }

    public static func idle(
        backend: LocalBackendKind,
        sampledAt: Date
    ) -> LocalModelSourceSample {
        LocalModelSourceSample(
            activities: [],
            availability: .available,
            backendState: LocalBackendState(
                backend: backend,
                status: .idle,
                model: nil,
                provenance: .backendReported,
                sampledAt: sampledAt,
                isStale: false,
                failureMessage: nil
            )
        )
    }
}

private struct LocalModelSample: Sendable {
    let ollama: LocalModelSourceSample
    let lmStudio: LocalModelSourceSample
    let llamaCpp: LocalModelSourceSample
    let sampledAt: Date

    var activities: [WorkloadActivity] {
        ollama.activities + lmStudio.activities + llamaCpp.activities
    }

    var backendStates: [LocalBackendState] {
        [ollama.backendState, lmStudio.backendState, llamaCpp.backendState]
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
    private var lastSuccessfulBackendStates: [LocalBackendState] = []
    private let localModelInterval: TimeInterval
    private let ollamaSample: @Sendable () -> LocalModelSourceSample
    private let llamaCppSample: @Sendable () -> LocalModelSourceSample
    private let lmStudioSample: @Sendable () -> LocalModelSourceSample
    private let localModelSampleJoinObserver: @Sendable () async -> Void
    private let localAIActivitySample: @Sendable (Date) async -> LocalAIActivityLedgerSnapshot
    private let aiActivitySample: @Sendable (Date) async -> AIActivityLedgerSnapshot

    public init(
        browser: BrowserActivityScanner = BrowserActivityScanner(),
        ollamaSample: @escaping @Sendable () -> LocalModelSourceSample = { OllamaStatusClient().sample() },
        lmStudioSample: @escaping @Sendable () -> LocalModelSourceSample = { LMStudioStatusClient().sample() },
        llamaCppSample: @escaping @Sendable () -> LocalModelSourceSample = { LlamaCppStatusClient().sample() },
        localAIActivitySample: @escaping @Sendable (Date) async -> LocalAIActivityLedgerSnapshot = { _ in .notConfigured },
        localModelInterval: TimeInterval = 15
    ) {
        self.init(
            browser: browser, ollamaSample: ollamaSample, lmStudioSample: lmStudioSample,
            llamaCppSample: llamaCppSample, localAIActivitySample: localAIActivitySample,
            aiActivitySample: { _ in .notConfigured }, localModelInterval: localModelInterval
        )
    }

    init(
        browser: BrowserActivityScanner = BrowserActivityScanner(),
        ollamaSample: @escaping @Sendable () -> LocalModelSourceSample = { OllamaStatusClient().sample() },
        lmStudioSample: @escaping @Sendable () -> LocalModelSourceSample = { LMStudioStatusClient().sample() },
        llamaCppSample: @escaping @Sendable () -> LocalModelSourceSample = { LlamaCppStatusClient().sample() },
        localAIActivitySample: @escaping @Sendable (Date) async -> LocalAIActivityLedgerSnapshot = { _ in .notConfigured },
        aiActivitySample: @escaping @Sendable (Date) async -> AIActivityLedgerSnapshot,
        localModelInterval: TimeInterval = 15
    ) {
        self.browser = browser
        self.ollamaSample = ollamaSample
        self.lmStudioSample = lmStudioSample
        self.llamaCppSample = llamaCppSample
        self.localAIActivitySample = localAIActivitySample
        self.aiActivitySample = aiActivitySample
        self.localModelInterval = max(15, localModelInterval)
        localModelSampleJoinObserver = {}
    }

    init(
        browser: BrowserActivityScanner,
        ollamaSample: @escaping @Sendable () -> LocalModelSourceSample,
        lmStudioSample: @escaping @Sendable () -> LocalModelSourceSample,
        llamaCppSample: @escaping @Sendable () -> LocalModelSourceSample = { LlamaCppStatusClient().sample() },
        localModelInterval: TimeInterval = 15,
        localModelSampleJoinObserver: @escaping @Sendable () async -> Void,
        localAIActivitySample: @escaping @Sendable (Date) async -> LocalAIActivityLedgerSnapshot = { _ in .notConfigured },
        aiActivitySample: @escaping @Sendable (Date) async -> AIActivityLedgerSnapshot = { _ in .notConfigured }
    ) {
        self.browser = browser
        self.ollamaSample = ollamaSample
        self.lmStudioSample = lmStudioSample
        self.llamaCppSample = llamaCppSample
        self.localAIActivitySample = localAIActivitySample
        self.aiActivitySample = aiActivitySample
        self.localModelInterval = max(15, localModelInterval)
        self.localModelSampleJoinObserver = localModelSampleJoinObserver
    }

    public func sample(now: Date = .now, forceLocalModels: Bool = false) async -> WorkloadSample {
        let browser = self.browser
        let claude = self.claude
        let codex = self.codex
        async let browserSample = browser.scan(now: now)
        async let sessionActivities: [WorkloadActivity] = Self.offMain { claude.scan(now: now) + codex.scan(now: now) }
        async let localAIActivity = localAIActivitySample(now)
        async let aiActivity = aiActivitySample(now)

        await refreshLocalModels(now: now, forceLocalModels: forceLocalModels)

        let browserResult = await browserSample
        let sessions = await sessionActivities
        let localAIActivityResult = await localAIActivity
        let aiActivityResult = await aiActivity
        let localModels = cachedLocalModels
        let activities = sessions
            + (localModels?.activities ?? [])
            + browserResult.activities
            + LocalAIActivityPresentation.activities(from: localAIActivityResult, now: now)
            + AIActivityPresentation.activities(from: aiActivityResult, now: now)
        return WorkloadSample(
            activities: activities.sorted { ($0.lastActivity ?? .distantPast) > ($1.lastActivity ?? .distantPast) },
            sources: [
                "claudeCode": .available,
                "codex": .available,
                "ollama": localModels?.ollama.availability
                    ?? .failed(message: "Local endpoint has not been sampled."),
                "lmStudio": localModels?.lmStudio.availability
                    ?? .failed(message: "Local endpoint has not been sampled."),
                "llamaCpp": localModels?.llamaCpp.availability ?? .failed(message: "Local endpoint has not been sampled."),
                "browser": browserResult.availability,
                "localAIActivity": LocalAIActivityPresentation.sourceAvailability(
                    from: localAIActivityResult.state
                ),
                "aiActivity": AIActivityPresentation.sourceAvailability(from: aiActivityResult.state)
            ],
            backendStates: localModels?.backendStates ?? [],
            localAIActivityState: localAIActivityResult.state,
            aiActivityState: aiActivityResult.state,
            activeAIActivityRecords: aiActivityResult.active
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
            let llamaCppSample = self.llamaCppSample
            let id = UUID()
            let task = Task<LocalModelSample, Never> {
                await Self.offMain {
                    LocalModelSample(
                        ollama: ollamaSample(),
                        lmStudio: lmStudioSample(),
                        llamaCpp: llamaCppSample(),
                        sampledAt: now
                    )
                }
            }
            sample = (id, task)
            inFlightLocalModelSample = sample
        }

        let result = await sample.task.value
        guard inFlightLocalModelSample?.id == sample.id else { return }
        cachedLocalModels = retainingRecentBackendEvidence(in: result)
        lastLocalModelSampleAt = result.sampledAt
        inFlightLocalModelSample = nil
    }

    private func retainingRecentBackendEvidence(in sample: LocalModelSample) -> LocalModelSample {
        LocalModelSample(
            ollama: retainingRecentBackendEvidence(in: sample.ollama),
            lmStudio: retainingRecentBackendEvidence(in: sample.lmStudio),
            llamaCpp: retainingRecentBackendEvidence(in: sample.llamaCpp),
            sampledAt: sample.sampledAt
        )
    }

    private func retainingRecentBackendEvidence(
        in sample: LocalModelSourceSample
    ) -> LocalModelSourceSample {
        let state = sample.backendState
        guard state.status == .disconnected else {
            lastSuccessfulBackendStates.removeAll { $0.backend == state.backend }
            lastSuccessfulBackendStates.append(state)
            return sample
        }
        guard let previous = lastSuccessfulBackendStates.first(where: { $0.backend == state.backend }) else {
            return sample
        }
        let age = state.sampledAt.timeIntervalSince(previous.sampledAt)
        guard age >= 0, age <= 120 else {
            return sample
        }
        return LocalModelSourceSample(
            activities: sample.activities,
            availability: sample.availability,
            backendState: LocalBackendState(
                backend: previous.backend,
                status: previous.status,
                model: previous.model,
                provenance: previous.provenance,
                sampledAt: previous.sampledAt,
                isStale: true,
                failureMessage: state.failureMessage
            )
        )
    }
}
