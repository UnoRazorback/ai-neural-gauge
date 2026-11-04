import Foundation

public protocol SnapshotCollecting: Sendable {
    func warmSystemCPU() async
    func collect(forceWorkloads: Bool) async -> DashboardSnapshot
}

public extension SnapshotCollecting {
    func warmSystemCPU() async {}
}

public actor SnapshotCollector: SnapshotCollecting {
    nonisolated let localAIActivityController: LocalAIActivitySourceController?
    nonisolated let aiActivityController: AIActivitySourceController?
    private let processSample: @Sendable () async -> SampleResult<[ProcessRecord]>
    private let coreSample: @Sendable () async -> SampleResult<[CoreUsage]>
    private let gpuSample: @Sendable () async -> SampleResult<GpuTelemetry>
    private let healthSample: @Sendable () async -> SystemHealthSnapshot
    private let workloadSample: @Sendable (Bool) async -> WorkloadSample
    private let now: @Sendable () -> Date
    private let classifier: AIProcessClassifier
    private let logicalCoreCount: Int
    private let runtimeIdentityResolver: any RuntimeProcessIdentityResolving
    private var taskHistory = TaskHistoryBuffer()
    private var lastSuccessfulProcessRecords: [ProcessRecord]?
    private var lastSuccessfulProcessSampledAt: Date?

    public init() {
        self.init(
            localAIActivityController: LocalAIActivitySourceController(
                reader: nil,
                enabled: true
            ),
            aiActivityController: AIActivitySourceController(reader: nil, enabled: true)
        )
    }

    public init(localAIActivityController: LocalAIActivitySourceController) {
        self.init(
            localAIActivityController: localAIActivityController,
            aiActivityController: AIActivitySourceController(reader: nil, enabled: true)
        )
    }

    init(
        localAIActivityController: LocalAIActivitySourceController,
        aiActivityController: AIActivitySourceController
    ) {
        let processes = ProcessListSampler()
        let cores = CoreUsageSampler()
        let gpu = GpuSampler()
        let health = SystemHealthSampler()
        self.init(
            localAIActivityController: localAIActivityController,
            aiActivityController: aiActivityController,
            processSample: { await Self.offMain { processes.sampleResult() } },
            coreSample: { await cores.sampleResult() },
            gpuSample: { await Self.offMain { gpu.sampleResult() } },
            healthSample: { await health.sample() },
            browser: BrowserActivityScanner(),
            ollamaSample: { OllamaStatusClient().sample() },
            lmStudioSample: { LMStudioStatusClient().sample() }
        )
    }

    init(
        localAIActivityController: LocalAIActivitySourceController,
        aiActivityController: AIActivitySourceController = AIActivitySourceController(reader: nil, enabled: true),
        processSample: @escaping @Sendable () async -> SampleResult<[ProcessRecord]>,
        coreSample: @escaping @Sendable () async -> SampleResult<[CoreUsage]>,
        gpuSample: @escaping @Sendable () async -> SampleResult<GpuTelemetry>,
        healthSample: @escaping @Sendable () async -> SystemHealthSnapshot,
        browser: BrowserActivityScanner,
        ollamaSample: @escaping @Sendable () -> LocalModelSourceSample,
        lmStudioSample: @escaping @Sendable () -> LocalModelSourceSample,
        now: @escaping @Sendable () -> Date = Date.init,
        classifier: AIProcessClassifier = AIProcessClassifier(),
        logicalCoreCount: Int = ProcessInfo.processInfo.activeProcessorCount
    ) {
        self.localAIActivityController = localAIActivityController
        self.aiActivityController = aiActivityController
        let workloads = WorkloadSourceSampler(
            browser: browser,
            ollamaSample: ollamaSample,
            lmStudioSample: lmStudioSample,
            localAIActivitySample: { now in
                await localAIActivityController.sample(now: now)
            },
            aiActivitySample: { now in
                await aiActivityController.sample(now: now)
            }
        )
        self.processSample = processSample
        self.coreSample = coreSample
        self.gpuSample = gpuSample
        self.healthSample = healthSample
        self.workloadSample = { forceWorkloads in
            await workloads.sample(now: now(), forceLocalModels: forceWorkloads)
        }
        self.now = now
        self.classifier = classifier
        self.logicalCoreCount = max(1, logicalCoreCount)
        runtimeIdentityResolver = SystemRuntimeProcessIdentityResolver()
    }

    public init(
        processSample: @escaping @Sendable () async -> SampleResult<[ProcessRecord]>,
        coreSample: @escaping @Sendable () async -> SampleResult<[CoreUsage]>,
        gpuSample: @escaping @Sendable () async -> SampleResult<GpuTelemetry>,
        healthSample: @escaping @Sendable () async -> SystemHealthSnapshot,
        workloadSample: @escaping @Sendable (Bool) async -> WorkloadSample = { _ in .unavailable },
        now: @escaping @Sendable () -> Date = Date.init,
        classifier: AIProcessClassifier = AIProcessClassifier(),
        logicalCoreCount: Int = ProcessInfo.processInfo.activeProcessorCount
    ) {
        self.init(
            processSample: processSample, coreSample: coreSample, gpuSample: gpuSample,
            healthSample: healthSample, workloadSample: workloadSample, now: now,
            classifier: classifier, logicalCoreCount: logicalCoreCount,
            runtimeIdentityResolver: SystemRuntimeProcessIdentityResolver()
        )
    }

    init(
        processSample: @escaping @Sendable () async -> SampleResult<[ProcessRecord]>,
        coreSample: @escaping @Sendable () async -> SampleResult<[CoreUsage]>,
        gpuSample: @escaping @Sendable () async -> SampleResult<GpuTelemetry>,
        healthSample: @escaping @Sendable () async -> SystemHealthSnapshot,
        workloadSample: @escaping @Sendable (Bool) async -> WorkloadSample = { _ in .unavailable },
        now: @escaping @Sendable () -> Date = Date.init,
        classifier: AIProcessClassifier = AIProcessClassifier(),
        logicalCoreCount: Int = ProcessInfo.processInfo.activeProcessorCount,
        runtimeIdentityResolver: any RuntimeProcessIdentityResolving
    ) {
        localAIActivityController = nil
        aiActivityController = nil
        self.processSample = processSample
        self.coreSample = coreSample
        self.gpuSample = gpuSample
        self.healthSample = healthSample
        self.workloadSample = workloadSample
        self.now = now
        self.classifier = classifier
        self.logicalCoreCount = max(1, logicalCoreCount)
        self.runtimeIdentityResolver = runtimeIdentityResolver
    }

    public func collect(forceWorkloads: Bool) async -> DashboardSnapshot {
        async let processResult = processSample()
        async let coreResult = coreSample()
        async let gpuResult = gpuSample()
        async let health = healthSample()
        async let workloads = workloadSample(forceWorkloads)
        let (processesResult, coresResult, gpuResultValue, healthValue, workloadValue) = await (processResult, coreResult, gpuResult, health, workloads)
        let collectedAt = now()
        let (records, processMetricAvailability) = processRecords(
            from: processesResult,
            sampledAt: collectedAt
        )
        let classifiedProcesses = classifier.classify(records)
        let roundtableProcesses = RoundtableProcessAttribution.relabel(
            processes: classifiedProcesses,
            records: workloadValue.activeAIActivityRecords,
            resolver: runtimeIdentityResolver
        )
        let taskMetadata = await Self.offMain { TaskRegistrationSource().read(now: collectedAt) }
        let taskResult = TaskResourceAttribution.attribute(
            records: processMetricAvailability.isFresh ? records : [], classified: roundtableProcesses,
            registrations: taskMetadata.records, resolver: runtimeIdentityResolver, now: collectedAt)
        let processes = taskResult.processes
        taskHistory.prune(now: collectedAt)
        let tasks = taskResult.tasks.map { task in
            if processMetricAvailability.isFresh && !task.processes.isEmpty {
                taskHistory.append(id: task.id, sample: HistorySample(timestamp: collectedAt, cpuPercent: task.cpuPercent, memoryBytes: task.memoryBytes))
            }
            var copy = task
            copy.history = taskHistory.samples[task.id] ?? []
            return copy
        }
        let groups = ProcessGrouper.group(processes)
        let summary = ResourceSummary(processes: processes)
        let diagnostics = [coresResult.diagnostic, gpuResultValue.diagnostic].compactMap { $0 }
        let wholeMacCPUPercent = min(
            max(summary.totalCPUPercent / Double(logicalCoreCount), 0),
            100
        )
        var sourceAvailability = workloadValue.sources
        sourceAvailability[SamplingSource.processList.rawValue] = switch processMetricAvailability {
        case .available:
            .available
        case .stale(let message):
            .failed(message: "Showing stale process metrics: \(message)")
        case .unavailable(let message):
            .failed(message: message)
        }
        let leadingName = groups.first?.name
        let hasLocalModel = workloadValue.backendStates.contains { state in
            state.status == .active
        }
        var snapshot = DashboardSnapshot(
            timestamp: collectedAt, isAvailable: true, health: healthValue,
            aiCPUPercent: wholeMacCPUPercent,
            aiSummedCPUPercent: summary.totalCPUPercent,
            aiMemoryBytes: summary.totalMemoryBytes,
            leadingAIApplicationName: leadingName, hasActiveLocalModel: hasLocalModel,
            localBackendStates: workloadValue.backendStates,
            processes: processes, groups: groups, summary: summary, coreUsage: coresResult.value,
            gpuTelemetry: gpuResultValue.value,
            history: [],
            processNameByPID: Dictionary(records.map { ($0.pid, $0.commandName) }, uniquingKeysWith: { first, _ in first }),
            diagnostics: diagnostics,
            activities: workloadValue.activities,
            sourceAvailability: sourceAvailability,
            localAIActivityState: workloadValue.localAIActivityState,
            aiActivityState: workloadValue.aiActivityState,
            processMetricAvailability: processMetricAvailability,
            processMetricsSampledAt: lastSuccessfulProcessSampledAt
        )
        snapshot.taskResources = tasks
        snapshot.taskAttributionDiagnostic = taskMetadata.diagnostic
        return snapshot
    }

    public func warmSystemCPU() async {
        _ = await healthSample()
    }

    private func processRecords(
        from result: SampleResult<[ProcessRecord]>,
        sampledAt: Date
    ) -> ([ProcessRecord], ProcessMetricAvailability) {
        switch result {
        case .success(let records):
            lastSuccessfulProcessRecords = records
            lastSuccessfulProcessSampledAt = sampledAt
            return (records, .available)
        case .failure(_, let message, let fallback):
            if let lastSuccessfulProcessRecords {
                return (lastSuccessfulProcessRecords, .stale(message: message))
            }
            if !fallback.isEmpty {
                return (fallback, .stale(message: message))
            }
            return ([], .unavailable(message: message))
        }
    }

    private static func offMain<Value: Sendable>(_ operation: @escaping @Sendable () -> Value) async -> Value {
        await Task.detached(operation: operation).value
    }
}
