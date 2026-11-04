import XCTest
@testable import AI_Neural_Gauge

final class DashboardPresentationTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 2_000_000_000)

    func testKnownThermalPressureIsNotHiddenByUnavailableMemory() {
        for thermal: ThermalState in [.serious, .critical] {
            let health = healthPresentation(memory: .unavailable, thermal: thermal)
            XCTAssertEqual(health.title, "Thermal pressure high")
            XCTAssertEqual(health.memoryPressure, .unavailable)
            XCTAssertEqual(health.thermalState, thermal)
            XCTAssertTrue(health.explanation.contains("Estimated memory pressure: unavailable."))
        }
    }

    func testKnownMemoryPressureIsNotHiddenByUnavailableThermals() {
        for (memory, title): (MemoryPressureLevel, String) in [
            (.warning, "System pressure elevated"), (.critical, "Estimated memory pressure critical")
        ] {
            let health = healthPresentation(memory: memory, thermal: .unavailable)
            XCTAssertEqual(health.title, title)
            XCTAssertEqual(health.memoryPressure, memory)
            XCTAssertEqual(health.thermalState, .unavailable)
            XCTAssertTrue(health.explanation.contains("Thermal: Thermal unknown."))
        }
    }

    func testSystemHealthyRequiresBothHealthyObservations() {
        XCTAssertEqual(healthPresentation(memory: .normal, thermal: .nominal).title, "System healthy")
        for (memory, thermal): (MemoryPressureLevel, ThermalState) in [
            (.unavailable, .unavailable), (.normal, .unavailable), (.unavailable, .nominal)
        ] {
            XCTAssertEqual(healthPresentation(memory: memory, thermal: thermal).title, "System health unavailable")
        }
        XCTAssertEqual(DashboardPresentation.make(snapshot: .unavailable, now: now).systemHealth.title, "System health unavailable")
    }

    private func healthPresentation(memory: MemoryPressureLevel, thermal: ThermalState) -> SystemHealthPresentation {
        let health = SystemHealthSnapshot(
            timestamp: now, systemCPUPercent: nil, perCoreCPUPercent: nil,
            availableMemoryBytes: nil, memoryPressure: memory, swapUsedBytes: nil,
            thermalState: thermal, powerSource: .ac, isLowPowerModeEnabled: false,
            batteryChargePercent: nil
        )
        return DashboardPresentation.make(snapshot: snapshot(health: health), now: now).systemHealth
    }

    func testNormalMacHealthRemainsSystemHealthyWithLargeAIAllocation() {
        let presentation = DashboardPresentation.make(
            snapshot: snapshot(
                aiCPUPercent: 82,
                aiSummedCPUPercent: 385,
                aiMemoryBytes: 72_000_000_000
            ),
            now: now
        )

        XCTAssertEqual(presentation.systemHealth.title, "System healthy")
        XCTAssertEqual(presentation.systemHealth.memoryPressure, .normal)
        XCTAssertEqual(presentation.systemHealth.thermalState, .nominal)
        XCTAssertEqual(presentation.allocation.aiMemoryBytes, 72_000_000_000)
    }

    func testActiveAppReportedLeaseIsRunningWithoutModelIdentity() {
        let active = WorkloadActivity(
            kind: .localAIActivity,
            title: "Apple Foundation Models · LocalOCR Studio",
            operation: "Summarizing",
            lifecycle: .active,
            route: .local,
            routeDetail: "On device",
            lastActivity: now,
            detailNote: "Summarizing · On device · Active",
            sourceID: "active-lease",
            provenance: .appReported
        )

        let presentation = DashboardPresentation.make(snapshot: snapshot(activities: [active]), now: now)

        XCTAssertEqual(presentation.primaryWorkload.state, .running)
        XCTAssertEqual(presentation.primaryWorkload.sectionTitle, "Current workload")
        XCTAssertEqual(presentation.primaryWorkload.stateTitle, "Running")
        XCTAssertEqual(presentation.primaryWorkload.title, active.title)
        XCTAssertEqual(presentation.primaryWorkload.operation, "Summarizing")
        XCTAssertEqual(presentation.primaryWorkload.route, "On device")
        XCTAssertNil(presentation.primaryWorkload.model)
        XCTAssertEqual(presentation.primaryWorkload.modelQualification, "Model identity not reported")
        XCTAssertEqual(presentation.primaryWorkload.provenance, .appReported)
    }

    func testRoundtableActivityShowsParticipantRolePhaseStageRouteAndProvenance() {
        let activity = WorkloadActivity(
            kind: .aiActivity, title: "Fable", model: "Claude Fable 5.1",
            role: "Independent reviewer", operation: "Critique · Generating", lifecycle: .active,
            route: .cloud, lastActivity: now,
            detailNote: "Independent reviewer · Critique · Generating · Cloud · Active",
            sourceID: "roundtable-active", provenance: .appReported
        )

        let presentation = DashboardPresentation.make(
            snapshot: snapshot(activities: [activity], aiActivityState: .available(activeCount: 1, recentCount: 0, rejectedCount: 0)),
            now: now
        )

        XCTAssertEqual(presentation.primaryWorkload.state, .running)
        XCTAssertEqual(presentation.primaryWorkload.title, "Fable")
        XCTAssertEqual(presentation.primaryWorkload.operation, "Critique · Generating")
        XCTAssertEqual(presentation.primaryWorkload.route, "Cloud")
        XCTAssertEqual(presentation.primaryWorkload.role, "Independent reviewer")
        XCTAssertEqual(presentation.primaryWorkload.provenance, .appReported)
        XCTAssertEqual(presentation.primaryWorkload.model, "Claude Fable 5.1")
        XCTAssertEqual(presentation.primaryWorkload.modelQualification, "Reported runtime identity")
    }

    func testCompletedRoundtableUsesCompletedHeadingOnceAndReportedRuntimeIdentity() {
        let completed = WorkloadActivity(
            kind: .aiActivity,
            title: "Gemma",
            model: "Gemma 4 26B A4B Q8",
            role: "Strategic architect & synthesizer",
            operation: "Synthesis · Generating",
            lifecycle: .completed(.success),
            route: .local,
            lastActivity: now.addingTimeInterval(-60),
            detailNote: "Strategic architect & synthesizer · Synthesis · Generating · Completed 1 minute ago",
            sourceID: "roundtable-completed",
            provenance: .appReported
        )

        let workload = DashboardPresentation.make(
            snapshot: snapshot(activities: [completed]),
            now: now
        ).primaryWorkload

        XCTAssertEqual(workload.state, .completed)
        XCTAssertEqual(workload.sectionTitle, "Last completed workload")
        XCTAssertEqual(workload.stateTitle, "Completed successfully")
        XCTAssertEqual(workload.statusDetail, "Completed 1 minute ago")
        XCTAssertEqual(workload.operation, "Synthesis · Generating")
        XCTAssertEqual(workload.role, "Strategic architect & synthesizer")
        XCTAssertEqual(workload.model, "Gemma 4 26B A4B Q8")
        XCTAssertEqual(workload.modelQualification, "Reported runtime identity")
    }

    func testTerminalAndUncertainLifecycleStatesRemainDistinct() {
        let cases: [(WorkloadActivityLifecycle, PrimaryWorkloadState, String, String, String)] = [
            (.completed(.failure), .failed, "Last completed workload", "Failed", "Ended 1 minute ago"),
            (.completed(.interrupted), .interrupted, "Last completed workload", "Interrupted", "Ended 1 minute ago"),
            (.reportingExpired, .reportingExpired, "Recent activity", "Reporting expired", "Last report 1 minute ago"),
            (.unknown, .unknown, "Recent activity", "Status unknown", "Last activity 1 minute ago")
        ]

        for (lifecycle, state, sectionTitle, stateTitle, statusDetail) in cases {
            let activity = WorkloadActivity(
                kind: .aiActivity,
                title: "Gemma",
                model: "Gemma 4 26B A4B Q8",
                role: "Strategic architect & synthesizer",
                operation: "Synthesis · Generating",
                lifecycle: lifecycle,
                route: .local,
                lastActivity: now.addingTimeInterval(-60),
                sourceID: UUID().uuidString,
                provenance: .appReported
            )

            let workload = DashboardPresentation.make(
                snapshot: snapshot(activities: [activity]),
                now: now
            ).primaryWorkload

            XCTAssertEqual(workload.state, state)
            XCTAssertEqual(workload.sectionTitle, sectionTitle)
            XCTAssertEqual(workload.stateTitle, stateTitle)
            XCTAssertEqual(workload.statusDetail, statusDetail)
            XCTAssertNil(workload.completionDisclosure)
        }
    }

    func testBackendLoadedModelIsLoadedIdleNotGenerating() {
        let backend = LocalBackendState(
            backend: .llamaCpp,
            status: .loaded,
            model: "gpt-oss",
            provenance: .backendReported,
            sampledAt: now,
            isStale: false,
            failureMessage: nil
        )

        let presentation = DashboardPresentation.make(snapshot: snapshot(localBackendStates: [backend]), now: now)

        XCTAssertEqual(presentation.primaryWorkload.state, .loadedIdle)
        XCTAssertEqual(presentation.primaryWorkload.title, "llama.cpp")
        XCTAssertEqual(presentation.primaryWorkload.operation, "Loaded / idle")
        XCTAssertEqual(presentation.primaryWorkload.model, "gpt-oss")
        XCTAssertEqual(presentation.primaryWorkload.provenance, .backendReported)
    }

    func testStaleLoadedBackendWithConnectionFailureStaysInDisclosure() {
        let staleLoaded = LocalBackendState(
            backend: .llamaCpp,
            status: .loaded,
            model: "gpt-oss",
            provenance: .backendReported,
            sampledAt: now.addingTimeInterval(-30),
            isStale: true,
            failureMessage: "Local endpoint could not be reached."
        )

        let presentation = DashboardPresentation.make(
            snapshot: snapshot(localBackendStates: [staleLoaded]),
            now: now
        )

        XCTAssertNotEqual(presentation.primaryWorkload.state, .loadedIdle)
        XCTAssertNil(presentation.primaryWorkload.model)
        XCTAssertEqual(presentation.inactiveBackends, [staleLoaded])
    }

    func testLoadedBackendRejectsPrivateOrUnvalidatedModelIdentities() {
        let rejectedIdentities: [String?] = [
            nil, "", "/private/customer-project/model.gguf", "customer-project/model",
            #"C:\private\customer-project\model.gguf"#, "private-client-finetune.gguf",
            "gemma.gguf", "/private/models/gpt-oss", "customer-project:gpt-oss",
            "private-model-name", "gpt-oss-private-client",
            "abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789",
            "sha256:abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789",
            "gpt-oss\n/private/customer", " gpt-oss", "gpt-oss\u{202E}private"
        ]
        for identity in rejectedIdentities {
            let backend = LocalBackendState(
                backend: .lmStudio, status: .loaded, model: identity,
                provenance: .backendReported, sampledAt: now, isStale: false, failureMessage: nil
            )
            let workload = DashboardPresentation.make(
                snapshot: snapshot(localBackendStates: [backend]), now: now
            ).primaryWorkload

            XCTAssertEqual(workload.state, .loadedIdle)
            XCTAssertNil(workload.model, "Unvalidated model identity must not reach visual or accessibility consumers.")
            XCTAssertEqual(workload.modelQualification, "Model unavailable")
        }
    }

    func testLoadedBackendPreservesKnownDisplaySafeAliasesOnlyWithBackendProvenance() {
        let aliases = ["gpt-oss", "gemma", "qwen", "qwen2.5-14b", "llama3.2:latest", "phi-4"]
        for alias in aliases {
            let backend = LocalBackendState(
                backend: .lmStudio, status: .loaded, model: alias,
                provenance: .backendReported, sampledAt: now, isStale: false, failureMessage: nil
            )
            let workload = DashboardPresentation.make(
                snapshot: snapshot(localBackendStates: [backend]), now: now
            ).primaryWorkload
            XCTAssertEqual(workload.model, alias)
            XCTAssertEqual(workload.modelQualification, "Backend-reported model")
        }
        for provenance: MetricProvenance in [.estimated, .appReported, .macOSSampled] {
            let backend = LocalBackendState(
                backend: .lmStudio, status: .loaded, model: "gpt-oss",
                provenance: provenance, sampledAt: now, isStale: false, failureMessage: nil
            )
            let workload = DashboardPresentation.make(
                snapshot: snapshot(localBackendStates: [backend]), now: now
            ).primaryWorkload
            XCTAssertNil(workload.model)
            XCTAssertEqual(workload.modelQualification, "Model unavailable")
        }
    }

    func testActiveAppActivityWinsOverRecentActivityAndLoadedBackendWithoutBorrowingModel() {
        let active = WorkloadActivity(
            kind: .localAIActivity,
            title: "Apple Foundation Models · LocalOCR Studio",
            operation: "Summarizing",
            lifecycle: .active,
            route: .local,
            lastActivity: now,
            detailNote: "Summarizing · On device · Active",
            sourceID: "active-lease",
            provenance: .appReported
        )
        let recent = WorkloadActivity(
            kind: .localAIActivity,
            title: "Core ML · LocalOCR Studio",
            operation: "Extracting",
            lifecycle: .completed(.success),
            route: .local,
            lastActivity: now.addingTimeInterval(-60),
            detailNote: "Extracting · On device · Completed 1 minute ago",
            sourceID: "recent-lease",
            provenance: .appReported
        )
        let loadedBackend = LocalBackendState(
            backend: .llamaCpp,
            status: .loaded,
            model: "gpt-oss",
            provenance: .backendReported,
            sampledAt: now,
            isStale: false,
            failureMessage: nil
        )

        let presentation = DashboardPresentation.make(
            snapshot: snapshot(
                localBackendStates: [loadedBackend],
                activities: [recent, active]
            ),
            now: now
        )

        XCTAssertEqual(presentation.primaryWorkload.state, .running)
        XCTAssertEqual(presentation.primaryWorkload.sectionTitle, "Current workload")
        XCTAssertEqual(presentation.primaryWorkload.title, active.title)
        XCTAssertEqual(presentation.primaryWorkload.operation, "Summarizing")
        XCTAssertEqual(presentation.primaryWorkload.provenance, .appReported)
        XCTAssertNil(presentation.primaryWorkload.model)
        XCTAssertEqual(presentation.recentActivity.map(\.title), [recent.title])
    }

    func testRecentAppReportCarriesSharedExecutionDisclosureWithoutChangingAdapterDetail() throws {
        let recent = WorkloadActivity(
            kind: .localAIActivity,
            title: "Apple Foundation Models · LocalOCR Studio",
            operation: "Summarizing",
            lifecycle: .completed(.success),
            route: .local,
            lastActivity: now.addingTimeInterval(-60),
            detailNote: "Summarizing · On device · Completed 1 minute ago",
            sourceID: "recent-lease",
            provenance: .appReported
        )

        let presentation = DashboardPresentation.make(snapshot: snapshot(activities: [recent]), now: now)
        let recentActivity = try XCTUnwrap(presentation.recentActivity.first)
        let recentCopy = try XCTUnwrap(recentActivity.detail)

        XCTAssertEqual(presentation.primaryWorkload.state, .completed)
        XCTAssertEqual(presentation.primaryWorkload.sectionTitle, "Last completed workload")
        XCTAssertEqual(recentCopy, recent.detailNote)
        XCTAssertEqual(
            presentation.primaryWorkload.completionDisclosure,
            "Completion reports execution, not answer correctness."
        )
        XCTAssertEqual(
            recentActivity.completionDisclosure,
            "Completion reports execution, not answer correctness."
        )
    }

    func testRecentActivityWithoutSafeDetailDoesNotInventCompletion() throws {
        let recent = WorkloadActivity(
            kind: .localAIActivity,
            title: "Apple Foundation Models · LocalOCR Studio",
            lifecycle: .unknown,
            route: .local,
            lastActivity: now.addingTimeInterval(-60),
            detailNote: nil,
            sourceID: "reduced-recent-lease",
            provenance: .appReported
        )

        let presentation = DashboardPresentation.make(snapshot: snapshot(activities: [recent]), now: now)

        XCTAssertEqual(presentation.primaryWorkload.state, .unknown)
        XCTAssertEqual(presentation.primaryWorkload.sectionTitle, "Recent activity")
        XCTAssertNil(try XCTUnwrap(presentation.recentActivity.first).detail)
        XCTAssertNil(presentation.primaryWorkload.completionDisclosure)
        XCTAssertNil(try XCTUnwrap(presentation.recentActivity.first).completionDisclosure)
    }

    func testConfiguredSourceWithoutActivityIsUnverifiedAndUnavailableSourceIsUnavailable() {
        let configured = DashboardPresentation.make(
            snapshot: snapshot(localAIActivityState: .available(activeCount: 0, recentCount: 0, rejectedCount: 0)),
            now: now
        )
        let unavailable = DashboardPresentation.make(
            snapshot: snapshot(localAIActivityState: .unavailable),
            now: now
        )

        XCTAssertEqual(configured.primaryWorkload.state, .unverified)
        XCTAssertEqual(configured.primaryWorkload.title, "Unverified")
        XCTAssertEqual(unavailable.primaryWorkload.state, .unavailable)
        XCTAssertEqual(unavailable.primaryWorkload.title, "Unavailable")
    }

    func testInactiveAndDisconnectedBackendsRemainDisclosureData() {
        let idle = LocalBackendState(
            backend: .ollama,
            status: .idle,
            model: nil,
            provenance: .backendReported,
            sampledAt: now,
            isStale: false,
            failureMessage: nil
        )
        let disconnected = LocalBackendState(
            backend: .lmStudio,
            status: .disconnected,
            model: nil,
            provenance: .backendReported,
            sampledAt: now,
            isStale: false,
            failureMessage: "Local endpoint could not be reached."
        )

        let presentation = DashboardPresentation.make(
            snapshot: snapshot(localBackendStates: [idle, disconnected]),
            now: now
        )

        XCTAssertEqual(presentation.inactiveBackends, [idle, disconnected])
        XCTAssertNotEqual(presentation.primaryWorkload.title, idle.backend.rawValue)
        XCTAssertNotEqual(presentation.primaryWorkload.title, disconnected.backend.rawValue)
    }

    func testAppGroupsUseCanonicalIdentityWithoutDuplicatesAndSortByCPUImpact() {
        let duplicateLowerImpact = group(name: "Codex", cpuPercent: 12, pid: 1)
        let duplicateHigherImpact = group(name: "Codex", cpuPercent: 37, pid: 2)
        let highestImpact = group(name: "llama.cpp", cpuPercent: 65, pid: 3)

        let presentation = DashboardPresentation.make(
            snapshot: snapshot(groups: [duplicateLowerImpact, duplicateHigherImpact, highestImpact]),
            now: now
        )

        XCTAssertEqual(presentation.appGroups.map(\.id), ["llama.cpp", "Codex"])
        XCTAssertEqual(presentation.appGroups.map(\.totalCPUPercent), [65, 37])
        XCTAssertEqual(Set(presentation.appGroups.map(\.id)).count, presentation.appGroups.count)
    }

    func testWholeMacAndSummedProcessCPULabelsAreExplicitlyDifferent() {
        let presentation = DashboardPresentation.make(
            snapshot: snapshot(aiCPUPercent: 24, aiSummedCPUPercent: 192),
            now: now
        )

        XCTAssertEqual(presentation.allocation.wholeMacCPULabel, "AI CPU — whole Mac")
        XCTAssertEqual(presentation.allocation.summedProcessCPULabel, "AI process CPU — core-equivalents")
        XCTAssertEqual(presentation.allocation.aiMemoryLabel, "Aggregate AI process RSS")
        XCTAssertEqual(
            presentation.allocation.scopeDisclosure,
            "Aggregate detected AI processes. CPU is averaged over up to a minute. RSS may count shared memory more than once. Task attribution is shown separately."
        )
        XCTAssertNotEqual(presentation.allocation.wholeMacCPULabel, presentation.allocation.summedProcessCPULabel)
    }

    private func snapshot(
        isAvailable: Bool = true,
        health: SystemHealthSnapshot? = nil,
        aiCPUPercent: Double = 0,
        aiSummedCPUPercent: Double = 0,
        aiMemoryBytes: Int64 = 0,
        localBackendStates: [LocalBackendState] = [],
        activities: [WorkloadActivity] = [],
        groups: [AppGroup] = [],
        localAIActivityState: LocalAIActivitySourceState = .notConfigured,
        aiActivityState: AIActivitySourceState = .notConfigured
    ) -> DashboardSnapshot {
        DashboardSnapshot(
            timestamp: now,
            isAvailable: isAvailable,
            health: health ?? SystemHealthSnapshot(
                timestamp: now,
                systemCPUPercent: 17,
                perCoreCPUPercent: [],
                availableMemoryBytes: 29_000_000_000,
                memoryPressure: .normal,
                swapUsedBytes: 0,
                thermalState: .nominal,
                powerSource: .ac,
                isLowPowerModeEnabled: false,
                batteryChargePercent: nil
            ),
            aiCPUPercent: aiCPUPercent,
            aiSummedCPUPercent: aiSummedCPUPercent,
            aiMemoryBytes: aiMemoryBytes,
            leadingAIApplicationName: nil,
            hasActiveLocalModel: false,
            localBackendStates: localBackendStates,
            groups: groups,
            activities: activities,
            localAIActivityState: localAIActivityState,
            aiActivityState: aiActivityState
        )
    }

    private func group(name: String, cpuPercent: Double, pid: Int) -> AppGroup {
        AppGroup(
            name: name,
            processes: [
                ClassifiedProcess(
                    record: ProcessRecord(
                        pid: pid,
                        ppid: 1,
                        cpuPercent: cpuPercent,
                        memoryPercent: 0,
                        rssKilobytes: 0,
                        commandName: name,
                        arguments: name
                    ),
                    confidence: .knownAI,
                    reason: "test",
                    rootName: name
                )
            ]
        )
    }
}
