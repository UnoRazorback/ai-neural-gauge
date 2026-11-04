import Foundation

public enum BackendFailureCategory: String, Equatable, Sendable {
    case notRunning = "not running"
    case connectionFailed = "connection failed"
    case responseInvalid = "response invalid"
    case timedOut = "timed out"
    case activityUnavailable = "activity unavailable"
}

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

    func relabeling(rootName: String, reason: String) -> Self {
        .init(record: record, confidence: confidence, reason: reason, rootName: rootName)
    }
}

public struct HistorySample: Equatable, Sendable {
    public let timestamp: Date
    public let cpuPercent: Double
    public let memoryBytes: Int64

    public init(timestamp: Date, cpuPercent: Double, memoryBytes: Int64) {
        self.timestamp = timestamp
        self.cpuPercent = cpuPercent
        self.memoryBytes = memoryBytes
    }
}

public enum SamplingSource: String, Equatable, Sendable {
    case processList
    case coreUsage
    case gpu
    case systemHealth
    case workloads
}

public enum MetricProvenance: String, Equatable, Sendable {
    case macOSSampled
    case backendReported
    case appReported
    case estimated

    public var title: String {
        switch self {
        case .macOSSampled: "macOS sampled"
        case .backendReported: "Backend reported"
        case .appReported: "App reported"
        case .estimated: "Estimated"
        }
    }

    public var accessibilityDescription: String {
        switch self {
        case .macOSSampled: "Sampled locally from macOS"
        case .backendReported: "Reported by the local AI backend"
        case .appReported: "Reported by a participating app"
        case .estimated: "Estimated from local evidence; not directly reported"
        }
    }

    public var helpText: String {
        switch self {
        case .macOSSampled: "Sampled locally from macOS APIs or system tools."
        case .backendReported: "Reported by a supported loopback AI backend."
        case .appReported: "Reported by a participating app."
        case .estimated: "Inferred from local evidence and not directly reported."
        }
    }
}

public enum DiagnosticMetric: String, CaseIterable, Sendable {
    case aiCPU, aiMemory, systemCPU, memoryPressure, swap, power, lowPowerMode
    case thermal, perCoreCPU, gpu, processClassification, browserClassification
    case codexSession, claudeSession, ollamaModel, lmStudioModel, llamaCppModel

    public var provenance: MetricProvenance {
        switch self {
        case .ollamaModel, .lmStudioModel, .llamaCppModel: .backendReported
        case .memoryPressure, .processClassification, .browserClassification, .codexSession, .claudeSession: .estimated
        default: .macOSSampled
        }
    }
}

public enum DiagnosticSource: String, CaseIterable, Sendable {
    case ollama
    case lmStudio
    case llamaCpp
    case browser
    case codex
    case claudeCode
    case processList
    case coreUsage
    case gpu
    case systemHealth
    case workloads
    case localAIActivity
    case aiActivity

    public var provenance: MetricProvenance {
        switch self {
        case .ollama, .lmStudio, .llamaCpp: .backendReported
        case .localAIActivity, .aiActivity: .appReported
        case .browser, .codex, .claudeCode, .workloads: .estimated
        case .processList, .coreUsage, .gpu, .systemHealth: .macOSSampled
        }
    }

    public static func provenance(forRawValue value: String) -> MetricProvenance {
        Self(rawValue: value)?.provenance ?? .estimated
    }
}

public extension WorkloadActivity.Kind {
    var provenance: MetricProvenance {
        switch self {
        case .ollama, .lmStudio, .llamaCpp: .backendReported
        case .localAIActivity, .aiActivity: .appReported
        default: .estimated
        }
    }
}

public struct SamplingDiagnostic: Equatable, Sendable {
    public let source: SamplingSource
    public let message: String

    public init(source: SamplingSource, message: String) {
        self.source = source
        self.message = message
    }
}

public enum SampleResult<Value: Sendable>: Sendable {
    case success(Value)
    case failure(source: SamplingSource, message: String, fallback: Value)

    public var value: Value {
        switch self {
        case .success(let value), .failure(_, _, let value): value
        }
    }

    public var diagnostic: SamplingDiagnostic? {
        guard case let .failure(source, message, _) = self else { return nil }
        return SamplingDiagnostic(source: source, message: message)
    }
}

public enum ProcessMetricAvailability: Equatable, Sendable {
    case available
    case stale(message: String)
    case unavailable(message: String)

    public var hasDisplayableMetrics: Bool {
        switch self {
        case .available, .stale: true
        case .unavailable: false
        }
    }

    public var isFresh: Bool {
        self == .available
    }
}

public struct DashboardSnapshot: Equatable, Sendable {
    public var taskResources: [TaskResourceSample] = []
    public var taskAttributionDiagnostic: String? = nil
    public let timestamp: Date
    public let isAvailable: Bool
    public let health: SystemHealthSnapshot
    public let processes: [ClassifiedProcess]
    public let groups: [AppGroup]
    public let summary: ResourceSummary
    public let coreUsage: [CoreUsage]
    public let gpuTelemetry: GpuTelemetry
    public let history: [HistorySample]
    public let processNameByPID: [Int: String]
    public let diagnostics: [SamplingDiagnostic]
    /// AI process CPU normalized to a 0...100 percentage of the whole Mac.
    public let aiCPUPercent: Double
    /// Sum of `ps` per-process CPU percentages, where one saturated core is 100%.
    public let aiSummedCPUPercent: Double
    public let aiMemoryBytes: Int64
    public let leadingAIApplicationName: String?
    public let hasActiveLocalModel: Bool
    public let localBackendStates: [LocalBackendState]
    public let activities: [WorkloadActivity]
    public let sourceAvailability: [String: SourceAvailability]
    public let localAIActivityState: LocalAIActivitySourceState
    public let aiActivityState: AIActivitySourceState
    public let processMetricAvailability: ProcessMetricAvailability
    public let processMetricsSampledAt: Date?

    public init(
        timestamp: Date = .now,
        isAvailable: Bool,
        health: SystemHealthSnapshot,
        aiCPUPercent: Double,
        aiSummedCPUPercent: Double? = nil,
        aiMemoryBytes: Int64,
        leadingAIApplicationName: String?,
        hasActiveLocalModel: Bool,
        localBackendStates: [LocalBackendState] = [],
        processes: [ClassifiedProcess] = [],
        groups: [AppGroup] = [],
        summary: ResourceSummary? = nil,
        coreUsage: [CoreUsage] = [],
        gpuTelemetry: GpuTelemetry = .unavailable("GPU telemetry has not been sampled."),
        history: [HistorySample] = [],
        processNameByPID: [Int: String] = [:],
        diagnostics: [SamplingDiagnostic] = [],
        activities: [WorkloadActivity] = [],
        sourceAvailability: [String: SourceAvailability] = [:],
        localAIActivityState: LocalAIActivitySourceState = .notConfigured,
        aiActivityState: AIActivitySourceState = .notConfigured,
        processMetricAvailability: ProcessMetricAvailability = .available,
        processMetricsSampledAt: Date? = nil
    ) {
        self.timestamp = timestamp
        self.isAvailable = isAvailable
        self.health = health
        self.processes = processes
        self.groups = groups
        self.summary = summary ?? ResourceSummary(processes: processes)
        self.coreUsage = coreUsage
        self.gpuTelemetry = gpuTelemetry
        self.history = history
        self.processNameByPID = processNameByPID
        self.diagnostics = diagnostics
        self.aiCPUPercent = aiCPUPercent
        self.aiSummedCPUPercent = aiSummedCPUPercent ?? aiCPUPercent
        self.aiMemoryBytes = aiMemoryBytes
        self.leadingAIApplicationName = leadingAIApplicationName
        self.hasActiveLocalModel = hasActiveLocalModel
        self.localBackendStates = localBackendStates
        self.activities = activities
        self.sourceAvailability = sourceAvailability
        self.localAIActivityState = localAIActivityState
        self.aiActivityState = aiActivityState
        self.processMetricAvailability = processMetricAvailability
        self.processMetricsSampledAt = processMetricsSampledAt
    }

    public static let unavailable = DashboardSnapshot(
        timestamp: .distantPast,
        isAvailable: false,
        health: SystemHealthSnapshot(
            timestamp: .distantPast,
            systemCPUPercent: nil,
            perCoreCPUPercent: nil,
            availableMemoryBytes: nil,
            memoryPressure: .unavailable,
            swapUsedBytes: nil,
            thermalState: .unavailable,
            powerSource: .unknown,
            isLowPowerModeEnabled: false,
            batteryChargePercent: nil
        ),
        aiCPUPercent: 0,
        aiMemoryBytes: 0,
        leadingAIApplicationName: nil,
        hasActiveLocalModel: false,
        processMetricAvailability: .unavailable(message: "Process metrics have not been sampled.")
    )

    public func replacing(history: [HistorySample]) -> DashboardSnapshot {
        var copy = DashboardSnapshot(
            timestamp: timestamp,
            isAvailable: isAvailable,
            health: health,
            aiCPUPercent: aiCPUPercent,
            aiSummedCPUPercent: aiSummedCPUPercent,
            aiMemoryBytes: aiMemoryBytes,
            leadingAIApplicationName: leadingAIApplicationName,
            hasActiveLocalModel: hasActiveLocalModel,
            localBackendStates: localBackendStates,
            processes: processes,
            groups: groups,
            summary: summary,
            coreUsage: coreUsage,
            gpuTelemetry: gpuTelemetry,
            history: history,
            processNameByPID: processNameByPID,
            diagnostics: diagnostics,
            activities: activities,
            sourceAvailability: sourceAvailability,
            localAIActivityState: localAIActivityState,
            aiActivityState: aiActivityState,
            processMetricAvailability: processMetricAvailability,
            processMetricsSampledAt: processMetricsSampledAt
        )
        copy.taskResources = taskResources
        copy.taskAttributionDiagnostic = taskAttributionDiagnostic
        return copy
    }
}
