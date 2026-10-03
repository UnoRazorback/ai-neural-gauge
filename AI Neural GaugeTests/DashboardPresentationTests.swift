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
            XCTAssertTrue(health.explanation.contains("Memory pressure: unavailable."))
        }
    }

    func testKnownMemoryPressureIsNotHiddenByUnavailableThermals() {
        for (memory, title): (MemoryPressureLevel, String) in [
            (.warning, "System pressure elevated"), (.critical, "Memory pressure critical")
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

    func testActiveAppReportedLeaseIsGeneratingWithoutModelIdentity() {
        let active = WorkloadActivity(
            kind: .localAIActivity,
            title: "Apple Foundation Models · LocalOCR Studio",
            route: .local,
            lastActivity: now,
            detailNote: "Summarizing · On device · Active",
            sourceID: "active-lease",
            provenance: .appReported
        )

        let presentation = DashboardPresentation.make(snapshot: snapshot(activities: [active]), now: now)

        XCTAssertEqual(presentation.primaryWorkload.state, .generating)
        XCTAssertEqual(presentation.primaryWorkload.stateTitle, "Generating")
        XCTAssertEqual(presentation.primaryWorkload.title, active.title)
        XCTAssertEqual(presentation.primaryWorkload.operation, "Summarizing")
        XCTAssertEqual(presentation.primaryWorkload.route, "On device")
        XCTAssertNil(presentation.primaryWorkload.model)
        XCTAssertEqual(presentation.primaryWorkload.modelQualification, "Model unavailable")
        XCTAssertEqual(presentation.primaryWorkload.provenance, .appReported)
    }

    func testRoundtableActivityShowsParticipantRolePhaseStageRouteAndProvenance() {
        let activity = WorkloadActivity(
            kind: .aiActivity, title: "Fable", route: .cloud, lastActivity: now,
            detailNote: "Independent reviewer · Critique · Generating · Cloud · Active",
            sourceID: "roundtable-active", provenance: .appReported
        )

        let presentation = DashboardPresentation.make(
            snapshot: snapshot(activities: [activity], aiActivityState: .available(activeCount: 1, recentCount: 0, rejectedCount: 0)),
            now: now
        )

        XCTAssertEqual(presentation.primaryWorkload.state, .generating)
        XCTAssertEqual(presentation.primaryWorkload.title, "Fable")
        XCTAssertEqual(presentation.primaryWorkload.operation, "Critique · Generating")
        XCTAssertEqual(presentation.primaryWorkload.route, "Cloud")
        XCTAssertEqual(presentation.primaryWorkload.role, "Independent reviewer")
        XCTAssertEqual(presentation.primaryWorkload.provenance, .appReported)
        XCTAssertNil(presentation.primaryWorkload.model)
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
            route: .local,
            lastActivity: now,
            detailNote: "Summarizing · On device · Active",
            sourceID: "active-lease",
            provenance: .appReported
        )
        let recent = WorkloadActivity(
            kind: .localAIActivity,
            title: "Core ML · LocalOCR Studio",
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

        XCTAssertEqual(presentation.primaryWorkload.state, .generating)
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
            route: .local,
            lastActivity: now.addingTimeInterval(-60),
            detailNote: "Summarizing · On device · Completed 1 minute ago",
            sourceID: "recent-lease",
            provenance: .appReported
        )

        let presentation = DashboardPresentation.make(snapshot: snapshot(activities: [recent]), now: now)
        let recentActivity = try XCTUnwrap(presentation.recentActivity.first)
        let recentCopy = try XCTUnwrap(recentActivity.detail)

        XCTAssertEqual(presentation.primaryWorkload.state, .recentlyActive)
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
            route: .local,
            lastActivity: now.addingTimeInterval(-60),
            detailNote: nil,
            sourceID: "reduced-recent-lease",
            provenance: .appReported
        )

        let presentation = DashboardPresentation.make(snapshot: snapshot(activities: [recent]), now: now)

        XCTAssertEqual(presentation.primaryWorkload.state, .recentlyActive)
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
