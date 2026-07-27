import Foundation

public protocol SnapshotCollecting: Sendable {
    func collect() async -> DashboardSnapshot
}

public actor SnapshotCollector: SnapshotCollecting {
    private let processSample: @Sendable () async -> SampleResult<[ProcessRecord]>
    private let coreSample: @Sendable () async -> SampleResult<[CoreUsage]>
    private let gpuSample: @Sendable () async -> SampleResult<GpuTelemetry>
    private let healthSample: @Sendable () async -> SystemHealthSnapshot
    private let now: @Sendable () -> Date
    private let classifier: AIProcessClassifier

    public init() {
        let processes = ProcessListSampler()
        let cores = CoreUsageSampler()
        let gpu = GpuSampler()
        let health = SystemHealthSampler()
        processSample = { await Self.offMain { processes.sampleResult() } }
        coreSample = { .success(await cores.sample()) }
        gpuSample = { await Self.offMain { gpu.sampleResult() } }
        healthSample = { await health.sample() }
        now = Date.init
        classifier = AIProcessClassifier()
    }

    public init(
        processSample: @escaping @Sendable () async -> SampleResult<[ProcessRecord]>,
        coreSample: @escaping @Sendable () async -> SampleResult<[CoreUsage]>,
        gpuSample: @escaping @Sendable () async -> SampleResult<GpuTelemetry>,
        healthSample: @escaping @Sendable () async -> SystemHealthSnapshot,
        now: @escaping @Sendable () -> Date = Date.init,
        classifier: AIProcessClassifier = AIProcessClassifier()
    ) {
        self.processSample = processSample
        self.coreSample = coreSample
        self.gpuSample = gpuSample
        self.healthSample = healthSample
        self.now = now
        self.classifier = classifier
    }

    public func collect() async -> DashboardSnapshot {
        async let processResult = processSample()
        async let coreResult = coreSample()
        async let gpuResult = gpuSample()
        async let health = healthSample()
        let (processesResult, coresResult, gpuResultValue, healthValue) = await (processResult, coreResult, gpuResult, health)
        let records = processesResult.value
        let processes = classifier.classify(records)
        let groups = ProcessGrouper.group(processes)
        let summary = ResourceSummary(processes: processes)
        let diagnostics = [processesResult.diagnostic, coresResult.diagnostic, gpuResultValue.diagnostic].compactMap { $0 }
        let leadingName = groups.first?.name
        let hasLocalModel = processes.contains { process in
            let text = "\(process.record.commandName) \(process.record.arguments)".lowercased()
            return text.contains("ollama") || text.contains("lmstudio") || text.contains("lm studio") || text.contains("llama")
        }
        return DashboardSnapshot(
            timestamp: now(), isAvailable: true, health: healthValue,
            aiCPUPercent: summary.totalCPUPercent, aiMemoryBytes: summary.totalMemoryBytes,
            leadingAIApplicationName: leadingName, hasActiveLocalModel: hasLocalModel,
            processes: processes, groups: groups, summary: summary, coreUsage: coresResult.value,
            gpuTelemetry: gpuResultValue.value,
            history: [],
            processNameByPID: Dictionary(records.map { ($0.pid, $0.commandName) }, uniquingKeysWith: { first, _ in first }),
            diagnostics: diagnostics
        )
    }

    private static func offMain<Value: Sendable>(_ operation: @escaping @Sendable () -> Value) async -> Value {
        await Task.detached(operation: operation).value
    }
}
