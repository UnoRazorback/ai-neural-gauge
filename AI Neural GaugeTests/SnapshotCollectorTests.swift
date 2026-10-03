import XCTest
@testable import AI_Neural_Gauge

final class SnapshotCollectorTests: XCTestCase {
    func testAppReportedLeaseCreatesActivityWithoutFabricatingResourcesOrBackendState() async throws {
        let timestamp = Date(timeIntervalSince1970: 2_000_000_000)
        let activityID = UUID(uuidString: "55555555-5555-4555-8555-555555555555")!
        let appActivity = WorkloadActivity(
            kind: .localAIActivity,
            title: "Apple Foundation Models · LocalOCR Studio",
            route: .local,
            lastActivity: timestamp,
            detailNote: "Summarizing · On device · Active",
            sourceID: activityID.uuidString,
            provenance: .appReported
        )
        let state = LocalAIActivitySourceState.available(
            activeCount: 1,
            recentCount: 0,
            rejectedCount: 0
        )
        let collector = SnapshotCollector(
            processSample: { .success([]) },
            coreSample: { .success([]) },
            gpuSample: { .success(.unavailable("GPU unavailable in test")) },
            healthSample: { .fixture(timestamp: timestamp) },
            workloadSample: { _ in
                WorkloadSample(
                    activities: [appActivity],
                    sources: ["localAIActivity": .available],
                    backendStates: [],
                    localAIActivityState: state
                )
            },
            now: { timestamp }
        )

        let snapshot = await collector.collect(forceWorkloads: false)

        XCTAssertEqual(snapshot.activities, [appActivity])
        XCTAssertEqual(snapshot.localAIActivityState, state)
        XCTAssertEqual(snapshot.summary.totalCPUPercent, 0)
        XCTAssertEqual(snapshot.summary.totalMemoryBytes, 0)
        XCTAssertEqual(snapshot.aiCPUPercent, 0)
        XCTAssertEqual(snapshot.aiSummedCPUPercent, 0)
        XCTAssertEqual(snapshot.aiMemoryBytes, 0)
        XCTAssertFalse(snapshot.hasActiveLocalModel)
        XCTAssertEqual(snapshot.localBackendStates, [])
        XCTAssertNil(snapshot.leadingAIApplicationName)
    }

    func testDefaultInjectedWorkloadStateIsNotConfigured() async {
        let timestamp = Date(timeIntervalSince1970: 2_000_000_000)
        let collector = SnapshotCollector(
            processSample: { .success([]) },
            coreSample: { .success([]) },
            gpuSample: { .success(.unavailable("GPU unavailable in test")) },
            healthSample: { .fixture(timestamp: timestamp) },
            now: { timestamp }
        )

        let snapshot = await collector.collect(forceWorkloads: false)

        XCTAssertEqual(snapshot.localAIActivityState, .notConfigured)
        XCTAssertNotEqual(snapshot.sourceAvailability["localAIActivity"], .available)
    }

    func testLocalOCRClassificationAndAppleServiceProcessesNeverCreateLocalAIActivity() async {
        let timestamp = Date(timeIntervalSince1970: 2_000_000_000)
        let records = [
            ProcessRecord(
                pid: 201,
                ppid: 1,
                cpuPercent: 12,
                memoryPercent: 1,
                rssKilobytes: 100,
                commandName: "LocalOCR Studio",
                arguments: "/Applications/LocalOCR Studio.app/Contents/MacOS/LocalOCR Studio"
            ),
            ProcessRecord(
                pid: 202,
                ppid: 1,
                cpuPercent: 8,
                memoryPercent: 1,
                rssKilobytes: 100,
                commandName: "aned",
                arguments: "/usr/libexec/aned"
            ),
            ProcessRecord(
                pid: 203,
                ppid: 1,
                cpuPercent: 8,
                memoryPercent: 1,
                rssKilobytes: 100,
                commandName: "modelmanagerd",
                arguments: "/usr/libexec/modelmanagerd"
            )
        ]
        let collector = SnapshotCollector(
            processSample: { .success(records) },
            coreSample: { .success([]) },
            gpuSample: { .success(.unavailable("GPU unavailable in test")) },
            healthSample: { .fixture(timestamp: timestamp) },
            workloadSample: { _ in .unavailable },
            now: { timestamp }
        )

        let snapshot = await collector.collect(forceWorkloads: false)

        XCTAssertEqual(snapshot.processes.map(\.rootName), ["LocalOCR Studio"])
        XCTAssertFalse(snapshot.activities.contains { $0.kind == .localAIActivity })
        XCTAssertFalse(snapshot.hasActiveLocalModel)
    }

    func testCollectsClassifiedProcessesHealthAndPartialSamplerDiagnostics() async {
        let timestamp = Date(timeIntervalSince1970: 1_000)
        let health = SystemHealthSnapshot.fixture(timestamp: timestamp)
        let collector = SnapshotCollector(
            processSample: {
                .success([
                    ProcessRecord(
                        pid: 1,
                        ppid: 0,
                        cpuPercent: 12,
                        memoryPercent: 1,
                        rssKilobytes: 1_000,
                        commandName: "Claude",
                        arguments: "Claude"
                    )
                ])
            },
            coreSample: { .failure(source: .coreUsage, message: "Core ticks unavailable", fallback: []) },
            gpuSample: { .success(.unavailable("GPU unavailable in test")) },
            healthSample: { health },
            now: { timestamp },
            logicalCoreCount: 4
        )

        let snapshot = await collector.collect(forceWorkloads: false)

        XCTAssertEqual(snapshot.timestamp, timestamp)
        XCTAssertEqual(snapshot.processMetricAvailability, .available)
        XCTAssertEqual(snapshot.processes.map(\.record.pid), [1])
        XCTAssertEqual(snapshot.summary.totalCPUPercent, 12, accuracy: 0.001)
        XCTAssertEqual(snapshot.aiSummedCPUPercent, 12, accuracy: 0.001)
        XCTAssertEqual(snapshot.aiCPUPercent, 3, accuracy: 0.001)
        XCTAssertEqual(snapshot.aiMemoryBytes, 1_024_000)
        XCTAssertEqual(snapshot.health, health)
        XCTAssertEqual(snapshot.sourceAvailability[SamplingSource.processList.rawValue], .available)
        XCTAssertEqual(snapshot.diagnostics, [.init(source: .coreUsage, message: "Core ticks unavailable")])
    }

    func testProcessListFailureWithoutPriorDataIsExplicitlyUnavailable() async {
        let collector = SnapshotCollector(
            processSample: {
                .failure(source: .processList, message: "ps exited 1", fallback: [])
            },
            coreSample: { .success([]) },
            gpuSample: { .success(.unavailable("GPU unavailable in test")) },
            healthSample: { .fixture(timestamp: Date(timeIntervalSince1970: 1_000)) }
        )

        let snapshot = await collector.collect(forceWorkloads: false)

        XCTAssertEqual(snapshot.processMetricAvailability, .unavailable(message: "ps exited 1"))
        XCTAssertNil(snapshot.leadingAIApplicationName)
        XCTAssertEqual(snapshot.sourceAvailability[SamplingSource.processList.rawValue], .failed(message: "ps exited 1"))
        XCTAssertFalse(snapshot.diagnostics.contains { $0.source == .processList })
    }

    func testProcessListFailureRetainsLastGoodMetricsAsStale() async {
        let samples = ProcessSampleSequence([
            .success([.claude(cpuPercent: 160)]),
            .failure(source: .processList, message: "ps timed out", fallback: [])
        ])
        let collector = SnapshotCollector(
            processSample: { await samples.next() },
            coreSample: { .success([]) },
            gpuSample: { .success(.unavailable("GPU unavailable in test")) },
            healthSample: { .fixture(timestamp: Date(timeIntervalSince1970: 1_000)) },
            logicalCoreCount: 8
        )

        _ = await collector.collect(forceWorkloads: false)
        let stale = await collector.collect(forceWorkloads: false)

        XCTAssertEqual(stale.processMetricAvailability, .stale(message: "ps timed out"))
        XCTAssertEqual(stale.aiSummedCPUPercent, 160, accuracy: 0.001)
        XCTAssertEqual(stale.aiCPUPercent, 20, accuracy: 0.001)
        XCTAssertEqual(stale.leadingAIApplicationName, "Claude")
        XCTAssertEqual(
            stale.sourceAvailability[SamplingSource.processList.rawValue],
            .failed(message: "Showing stale process metrics: ps timed out")
        )
    }

    func testWholeMacCPUIsClampedButSummedProcessCPUIsPreserved() async {
        let collector = SnapshotCollector(
            processSample: { .success([.claude(cpuPercent: 900)]) },
            coreSample: { .success([]) },
            gpuSample: { .success(.unavailable("GPU unavailable in test")) },
            healthSample: { .fixture(timestamp: Date(timeIntervalSince1970: 1_000)) },
            logicalCoreCount: 8
        )

        let snapshot = await collector.collect(forceWorkloads: false)

        XCTAssertEqual(snapshot.aiSummedCPUPercent, 900, accuracy: 0.001)
        XCTAssertEqual(snapshot.aiCPUPercent, 100, accuracy: 0.001)
    }

    func testWorkloadSourceFailureIsNotDuplicatedAsAggregateDiagnostic() async {
        let message = "Browser activity requires Automation access."
        let collector = SnapshotCollector(
            processSample: { .success([]) },
            coreSample: { .success([]) },
            gpuSample: { .success(.unavailable("GPU unavailable in test")) },
            healthSample: { .fixture(timestamp: Date(timeIntervalSince1970: 1_000)) },
            workloadSample: { _ in
                WorkloadSample(
                    activities: [],
                    sources: ["browser": .permissionDenied(message: message)]
                )
            }
        )

        let snapshot = await collector.collect(forceWorkloads: false)

        XCTAssertEqual(snapshot.sourceAvailability["browser"], .permissionDenied(message: message))
        XCTAssertFalse(snapshot.diagnostics.contains { $0.source == .workloads && $0.message == message })
    }

    func testForcedCollectionForwardsForceWorkloadsToWorkloadSampler() async {
        let recorder = ForceWorkloadRecorder()
        let collector = SnapshotCollector(
            processSample: { .success([]) },
            coreSample: { .success([]) },
            gpuSample: { .success(.unavailable("GPU unavailable in test")) },
            healthSample: { .fixture(timestamp: Date(timeIntervalSince1970: 1_000)) },
            workloadSample: { forceWorkloads in
                await recorder.record(forceWorkloads)
                return .unavailable
            }
        )

        _ = await collector.collect(forceWorkloads: true)

        let arguments = await recorder.arguments()
        XCTAssertEqual(arguments, [true])
    }

    func testSystemCPUWarmupSamplesOnlyHealthBeforeFullCollection() async {
        let calls = SnapshotSampleRecorder()
        let healthSamples = HealthSampleSequence([
            .fixture(
                timestamp: Date(timeIntervalSince1970: 999),
                systemCPUPercent: nil
            ),
            .fixture(
                timestamp: Date(timeIntervalSince1970: 1_000),
                systemCPUPercent: 42
            )
        ])
        let collector = SnapshotCollector(
            processSample: {
                await calls.record(.process)
                return .success([])
            },
            coreSample: {
                await calls.record(.core)
                return .success([])
            },
            gpuSample: {
                await calls.record(.gpu)
                return .success(.unavailable("GPU unavailable in test"))
            },
            healthSample: {
                await calls.record(.health)
                return await healthSamples.next()
            },
            workloadSample: { _ in
                await calls.record(.workloads)
                return .unavailable
            }
        )

        await collector.warmSystemCPU()
        let snapshot = await collector.collect(forceWorkloads: true)

        XCTAssertEqual(snapshot.health.systemCPUPercent, 42)
        let counts = await calls.counts()
        XCTAssertEqual(counts[.health], 2)
        XCTAssertEqual(counts[.process], 1)
        XCTAssertEqual(counts[.core], 1)
        XCTAssertEqual(counts[.gpu], 1)
        XCTAssertEqual(counts[.workloads], 1)
    }

    func testSnapshotForwardsLoadedBackendStateWithoutInferringActiveLocalModel() async {
        let timestamp = Date(timeIntervalSince1970: 1_000)
        let backendState = LocalBackendState(
            backend: .ollama,
            status: .loaded,
            model: "qwen",
            provenance: .backendReported,
            sampledAt: timestamp,
            isStale: false,
            failureMessage: nil
        )
        let collector = SnapshotCollector(
            processSample: { .success([]) },
            coreSample: { .success([]) },
            gpuSample: { .success(.unavailable("GPU unavailable in test")) },
            healthSample: { .fixture(timestamp: timestamp) },
            workloadSample: { _ in
                WorkloadSample(
                    activities: [],
                    sources: [:],
                    backendStates: [backendState]
                )
            },
            now: { timestamp }
        )

        let snapshot = await collector.collect(forceWorkloads: false)

        XCTAssertEqual(snapshot.localBackendStates, [backendState])
        XCTAssertFalse(snapshot.hasActiveLocalModel)
    }

    func testSnapshotDerivesActiveLocalModelFromExplicitActiveBackendState() async {
        let timestamp = Date(timeIntervalSince1970: 1_000)
        let backendState = LocalBackendState(
            backend: .ollama,
            status: .active,
            model: "qwen",
            provenance: .backendReported,
            sampledAt: timestamp,
            isStale: false,
            failureMessage: nil
        )
        let collector = SnapshotCollector(
            processSample: { .success([]) },
            coreSample: { .success([]) },
            gpuSample: { .success(.unavailable("GPU unavailable in test")) },
            healthSample: { .fixture(timestamp: timestamp) },
            workloadSample: { _ in
                WorkloadSample(
                    activities: [],
                    sources: [:],
                    backendStates: [backendState]
                )
            },
            now: { timestamp }
        )

        let snapshot = await collector.collect(forceWorkloads: false)

        XCTAssertTrue(snapshot.hasActiveLocalModel)
    }

    func testCompatibilityFlagDoesNotInferActiveFromProcessName() async {
        let timestamp = Date(timeIntervalSince1970: 1_000)
        let collector = SnapshotCollector(
            processSample: {
                .success([
                    ProcessRecord(
                        pid: 2,
                        ppid: 1,
                        cpuPercent: 50,
                        memoryPercent: 1,
                        rssKilobytes: 1_000,
                        commandName: "ollama",
                        arguments: "ollama serve"
                    )
                ])
            },
            coreSample: { .success([]) },
            gpuSample: { .success(.unavailable("GPU unavailable in test")) },
            healthSample: { .fixture(timestamp: timestamp) },
            workloadSample: { _ in .unavailable },
            now: { timestamp }
        )

        let snapshot = await collector.collect(forceWorkloads: false)

        XCTAssertFalse(snapshot.hasActiveLocalModel)
    }

    func testProcessMetricSampledAtTracksFreshAndStaleEvidence() async {
        let samples = ProcessSampleSequence([
            .success([.claude(cpuPercent: 160)]),
            .failure(source: .processList, message: "ps timed out", fallback: [])
        ])
        let dates = LockedDateSequence([
            Date(timeIntervalSince1970: 100),
            Date(timeIntervalSince1970: 128)
        ])
        let collector = SnapshotCollector(
            processSample: { await samples.next() },
            coreSample: { .success([]) },
            gpuSample: { .success(.unavailable("GPU unavailable in test")) },
            healthSample: { .fixture(timestamp: Date(timeIntervalSince1970: 100)) },
            now: { dates.next() },
            logicalCoreCount: 8
        )

        let fresh = await collector.collect(forceWorkloads: false)
        let stale = await collector.collect(forceWorkloads: false)

        XCTAssertEqual(fresh.processMetricsSampledAt, Date(timeIntervalSince1970: 100))
        XCTAssertEqual(stale.processMetricsSampledAt, Date(timeIntervalSince1970: 100))
    }

    func testProcessMetricSampledAtIsNilWithoutSuccessfulSample() async {
        let collector = SnapshotCollector(
            processSample: {
                .failure(source: .processList, message: "ps exited 1", fallback: [])
            },
            coreSample: { .success([]) },
            gpuSample: { .success(.unavailable("GPU unavailable in test")) },
            healthSample: { .fixture(timestamp: Date(timeIntervalSince1970: 100)) },
            now: { Date(timeIntervalSince1970: 100) }
        )

        let snapshot = await collector.collect(forceWorkloads: false)

        XCTAssertNil(snapshot.processMetricsSampledAt)
    }

    func testActiveRoundtableRuntimeRelabelsOneSampledProcessWithoutChangingTotals() async throws {
        let timestamp = Date(timeIntervalSince1970: 2_000_000_000)
        let startedAt = Date(timeIntervalSince1970: 1_999_999_990)
        let activity = snapshotRoundtableRecord(startedAt: startedAt)
        let collector = SnapshotCollector(
            processSample: {
                .success([
                    ProcessRecord(
                        pid: 43_210, ppid: 1, cpuPercent: 37.5, memoryPercent: 2,
                        rssKilobytes: 2_048, commandName: "llama-server",
                        arguments: "/usr/local/bin/llama-server"
                    )
                ])
            },
            coreSample: { .success([]) },
            gpuSample: { .success(.unavailable("GPU unavailable in test")) },
            healthSample: { .fixture(timestamp: timestamp) },
            workloadSample: { _ in
                WorkloadSample(
                    activities: [], sources: ["aiActivity": .available],
                    aiActivityState: .available(activeCount: 1, recentCount: 0, rejectedCount: 0),
                    activeAIActivityRecords: [activity]
                )
            },
            now: { timestamp },
            logicalCoreCount: 10,
            runtimeIdentityResolver: SnapshotRuntimeIdentityResolver(
                identity: .init(executableBasename: "llama-server", startedAt: startedAt)
            )
        )

        let snapshot = await collector.collect(forceWorkloads: false)

        XCTAssertEqual(snapshot.processes.count, 1)
        XCTAssertEqual(snapshot.processes.first?.rootName, "AI Roundtable · Gemma")
        XCTAssertEqual(snapshot.summary.totalCPUPercent, 37.5, accuracy: 0.001)
        XCTAssertEqual(snapshot.summary.totalMemoryBytes, 2_097_152)
        XCTAssertEqual(snapshot.aiSummedCPUPercent, 37.5, accuracy: 0.001)
        XCTAssertEqual(snapshot.aiCPUPercent, 3.75, accuracy: 0.001)
        XCTAssertEqual(snapshot.aiActivityState, .available(activeCount: 1, recentCount: 0, rejectedCount: 0))
        XCTAssertEqual(snapshot.sourceAvailability["aiActivity"], .available)
    }
}

private struct SnapshotRuntimeIdentityResolver: RuntimeProcessIdentityResolving {
    let identity: RuntimeProcessIdentity
    func resolve(pid: pid_t) throws -> RuntimeProcessIdentity { identity }
}

private func snapshotRoundtableRecord(startedAt: Date) -> AIActivityRecord {
    let heartbeat = Date(timeIntervalSince1970: 2_000_000_000)
    return .init(
        schemaVersion: 2, activityID: UUID(), sessionID: UUID(),
        producerID: RoundtableProducerProfile.producerID, producerRole: .orchestrator,
        platform: .macos, participant: .gemma,
        participantRole: .strategicArchitectSynthesizer, phase: .answer, stage: .generation,
        runtimeFamily: .llamaCpp, runtimeIdentifier: .gemma4_26BA4BQ8,
        route: .onDeviceLoopback, runtimePID: 43_210, runtimeStartedAt: startedAt,
        state: .active, startedAt: startedAt, heartbeatAt: heartbeat,
        expiresAt: heartbeat.addingTimeInterval(45), endedAt: nil, outcome: nil,
        evidence: .participatingAppReported
    )
}

private final class LockedDateSequence: @unchecked Sendable {
    private let lock = NSLock()
    private var dates: [Date]

    init(_ dates: [Date]) {
        self.dates = dates
    }

    func next() -> Date {
        lock.lock()
        defer { lock.unlock() }
        precondition(!dates.isEmpty, "LockedDateSequence exhausted")
        return dates.removeFirst()
    }
}

private actor ProcessSampleSequence {
    private var samples: [SampleResult<[ProcessRecord]>]

    init(_ samples: [SampleResult<[ProcessRecord]>]) {
        self.samples = samples
    }

    func next() -> SampleResult<[ProcessRecord]> {
        samples.removeFirst()
    }
}

private actor ForceWorkloadRecorder {
    private var values: [Bool] = []

    func record(_ value: Bool) {
        values.append(value)
    }

    func arguments() -> [Bool] { values }
}

private actor HealthSampleSequence {
    private var samples: [SystemHealthSnapshot]

    init(_ samples: [SystemHealthSnapshot]) {
        self.samples = samples
    }

    func next() -> SystemHealthSnapshot {
        samples.removeFirst()
    }
}

private actor SnapshotSampleRecorder {
    enum Source: Hashable {
        case process
        case core
        case gpu
        case health
        case workloads
    }

    private var values: [Source: Int] = [:]

    func record(_ source: Source) {
        values[source, default: 0] += 1
    }

    func counts() -> [Source: Int] {
        values
    }
}

private extension ProcessRecord {
    static func claude(cpuPercent: Double) -> ProcessRecord {
        ProcessRecord(
            pid: 1,
            ppid: 0,
            cpuPercent: cpuPercent,
            memoryPercent: 1,
            rssKilobytes: 1_000,
            commandName: "Claude",
            arguments: "Claude"
        )
    }
}

private extension SystemHealthSnapshot {
    static func fixture(
        timestamp: Date,
        systemCPUPercent: Double? = 15
    ) -> SystemHealthSnapshot {
        SystemHealthSnapshot(
            timestamp: timestamp,
            systemCPUPercent: systemCPUPercent,
            perCoreCPUPercent: systemCPUPercent.map { [$0] },
            availableMemoryBytes: 8_000_000_000,
            memoryPressure: .normal,
            swapUsedBytes: 0,
            thermalState: .nominal,
            powerSource: .ac,
            isLowPowerModeEnabled: false,
            batteryChargePercent: 100
        )
    }
}
