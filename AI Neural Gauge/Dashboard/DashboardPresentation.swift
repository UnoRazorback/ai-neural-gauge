import Foundation

typealias ObservationProvenance = MetricProvenance

struct DashboardPresentation: Equatable {
    let systemHealth: SystemHealthPresentation
    let allocation: AllocationPresentation
    let primaryWorkload: PrimaryWorkloadPresentation
    let recentActivity: [RecentActivityPresentation]
    let inactiveBackends: [LocalBackendState]
    let appGroups: [AppGroup]

    static func make(snapshot: DashboardSnapshot, now: Date) -> Self {
        let localActivities = snapshot.activities.filter {
            ($0.kind == .localAIActivity || $0.kind == .aiActivity) && $0.provenance == .appReported
        }
        let activeActivities = localActivities.filter(isActiveLease).sorted(by: latestFirst)
        let recentActivities = localActivities.filter { !isActiveLease($0) }.sorted(by: latestFirst)

        return Self(
            systemHealth: SystemHealthPresentation.make(snapshot: snapshot),
            allocation: AllocationPresentation(snapshot: snapshot),
            primaryWorkload: primaryWorkload(
                snapshot: snapshot,
                activeActivities: activeActivities,
                recentActivities: recentActivities
            ),
            recentActivity: recentActivities.map(RecentActivityPresentation.init(activity:)),
            inactiveBackends: snapshot.localBackendStates.filter { !isQualifiedLoadedBackend($0) },
            appGroups: canonicalGroups(from: snapshot.groups)
        )
    }

    private static func primaryWorkload(
        snapshot: DashboardSnapshot,
        activeActivities: [WorkloadActivity],
        recentActivities: [WorkloadActivity]
    ) -> PrimaryWorkloadPresentation {
        if let active = activeActivities.first {
            return PrimaryWorkloadPresentation.active(activity: active)
        }
        if let recent = recentActivities.first {
            return PrimaryWorkloadPresentation.recent(activity: recent, now: snapshot.timestamp)
        }
        if let backend = snapshot.localBackendStates
            .filter(isQualifiedLoadedBackend)
            .sorted(by: backendFirst)
            .first {
            return PrimaryWorkloadPresentation.loaded(backend: backend)
        }
        return PrimaryWorkloadPresentation.empty(
            isSnapshotAvailable: snapshot.isAvailable,
            localAIActivityState: snapshot.localAIActivityState,
            aiActivityState: snapshot.aiActivityState
        )
    }

    private static func isActiveLease(_ activity: WorkloadActivity) -> Bool {
        activity.lifecycle == .active
    }

    private static func latestFirst(_ lhs: WorkloadActivity, _ rhs: WorkloadActivity) -> Bool {
        let lhsDate = lhs.lastActivity ?? .distantPast
        let rhsDate = rhs.lastActivity ?? .distantPast
        if lhsDate != rhsDate { return lhsDate > rhsDate }
        return lhs.id < rhs.id
    }

    private static func backendFirst(_ lhs: LocalBackendState, _ rhs: LocalBackendState) -> Bool {
        if lhs.sampledAt != rhs.sampledAt { return lhs.sampledAt > rhs.sampledAt }
        return lhs.backend.rawValue < rhs.backend.rawValue
    }

    private static func isQualifiedLoadedBackend(_ backend: LocalBackendState) -> Bool {
        backend.status == .loaded && !backend.isStale && backend.failureMessage == nil
    }

    private static func canonicalGroups(from groups: [AppGroup]) -> [AppGroup] {
        var groupsByIdentity: [String: AppGroup] = [:]
        for group in groups {
            guard let existing = groupsByIdentity[group.id] else {
                groupsByIdentity[group.id] = group
                continue
            }
            if group.totalCPUPercent > existing.totalCPUPercent ||
                (group.totalCPUPercent == existing.totalCPUPercent && group.totalMemoryBytes > existing.totalMemoryBytes) {
                groupsByIdentity[group.id] = group
            }
        }
        return groupsByIdentity.values.sorted {
            if $0.totalCPUPercent != $1.totalCPUPercent {
                return $0.totalCPUPercent > $1.totalCPUPercent
            }
            return $0.id < $1.id
        }
    }
}

struct SystemHealthPresentation: Equatable {
    let title: String
    let memoryPressure: MemoryPressureLevel
    let thermalState: ThermalState

    var explanation: String {
        "Estimated memory pressure: \(memoryPressure.rawValue). Thermal: \(thermalState.displayTitle)."
    }

    static func make(snapshot: DashboardSnapshot) -> Self {
        let title: String
        // Missing telemetry must not suppress an independently observed warning.
        if snapshot.health.memoryPressure == .critical {
            title = "Estimated memory pressure critical"
        } else if snapshot.health.thermalState == .serious || snapshot.health.thermalState == .critical {
            title = "Thermal pressure high"
        } else if snapshot.health.memoryPressure == .warning || snapshot.health.thermalState == .fair {
            title = "System pressure elevated"
        } else if !snapshot.isAvailable || snapshot.health.memoryPressure == .unavailable || snapshot.health.thermalState == .unavailable {
            title = "System health unavailable"
        } else {
            title = "System healthy"
        }
        return Self(
            title: title,
            memoryPressure: snapshot.health.memoryPressure,
            thermalState: snapshot.health.thermalState
        )
    }
}

struct AllocationPresentation: Equatable {
    let wholeMacCPULabel: String
    let wholeMacCPUPercent: Double
    let summedProcessCPULabel: String
    let summedProcessCPUPercent: Double
    let aiMemoryLabel: String
    let aiMemoryBytes: Int64
    let scopeDisclosure: String

    init(snapshot: DashboardSnapshot) {
        wholeMacCPULabel = "AI CPU — whole Mac"
        wholeMacCPUPercent = snapshot.aiCPUPercent
        summedProcessCPULabel = "AI process CPU — core-equivalents"
        summedProcessCPUPercent = snapshot.aiSummedCPUPercent
        aiMemoryLabel = "Aggregate AI process RSS"
        aiMemoryBytes = snapshot.aiMemoryBytes
        scopeDisclosure = "Aggregate detected AI processes. CPU is averaged over up to a minute. RSS may count shared memory more than once. Task attribution is shown separately."
    }
}

enum PrimaryWorkloadState: Equatable {
    case running
    case completed
    case failed
    case interrupted
    case reportingExpired
    case unknown
    case loadedIdle
    case unavailable
    case unverified
}

struct PrimaryWorkloadPresentation: Equatable {
    let state: PrimaryWorkloadState
    let sectionTitle: String
    let title: String
    let statusDetail: String?
    let operation: String?
    let route: String?
    let model: String?
    let modelQualification: String
    let provenance: ObservationProvenance
    let completionDisclosure: String?
    let role: String?

    var stateTitle: String {
        switch state {
        case .running: "Running"
        case .completed: "Completed successfully"
        case .failed: "Failed"
        case .interrupted: "Interrupted"
        case .reportingExpired: "Reporting expired"
        case .unknown: "Status unknown"
        case .loadedIdle: "Loaded / idle"
        case .unavailable: "Unavailable"
        case .unverified: "Unverified"
        }
    }

    fileprivate static func active(activity: WorkloadActivity) -> Self {
        return Self(
            state: .running,
            sectionTitle: "Current workload",
            title: activity.title,
            statusDetail: nil,
            operation: activity.operation,
            route: activity.routeDetail ?? activity.route.rawValue,
            model: activity.model,
            modelQualification: activity.model == nil ? "Model identity not reported" : "Reported runtime identity",
            provenance: activity.provenance,
            completionDisclosure: nil,
            role: activity.role
        )
    }

    fileprivate static func recent(activity: WorkloadActivity, now: Date) -> Self {
        let state: PrimaryWorkloadState
        let sectionTitle: String
        let statusDetail: String?
        switch activity.lifecycle {
        case .completed(.success):
            state = .completed
            sectionTitle = "Last completed workload"
            statusDetail = activityAgeTitle(prefix: "Completed", activity.lastActivity, now: now)
        case .completed(.failure):
            state = .failed
            sectionTitle = "Last completed workload"
            statusDetail = activityAgeTitle(prefix: "Ended", activity.lastActivity, now: now)
        case .completed(.interrupted):
            state = .interrupted
            sectionTitle = "Last completed workload"
            statusDetail = activityAgeTitle(prefix: "Ended", activity.lastActivity, now: now)
        case .reportingExpired:
            state = .reportingExpired
            sectionTitle = "Recent activity"
            statusDetail = activityAgeTitle(prefix: "Last report", activity.lastActivity, now: now)
        case .active:
            return active(activity: activity)
        case .unknown, .none:
            state = .unknown
            sectionTitle = "Recent activity"
            statusDetail = activityAgeTitle(prefix: "Last activity", activity.lastActivity, now: now)
        }
        return Self(
            state: state,
            sectionTitle: sectionTitle,
            title: activity.title,
            statusDetail: statusDetail,
            operation: activity.operation,
            route: activity.routeDetail ?? activity.route.rawValue,
            model: activity.model,
            modelQualification: activity.model == nil ? "Model identity not reported" : "Reported runtime identity",
            provenance: activity.provenance,
            completionDisclosure: DashboardActivityDisclosure.forCompletedActivity(activity),
            role: activity.role
        )
    }

    fileprivate static func loaded(backend: LocalBackendState) -> Self {
        let model = displaySafeModelIdentity(backend)
        return Self(
            state: .loadedIdle,
            sectionTitle: "Loaded model",
            title: backend.backend.rawValue,
            statusDetail: nil,
            operation: "Loaded / idle",
            route: WorkloadRoute.local.rawValue,
            model: model,
            modelQualification: model == nil ? "Model unavailable" : "Backend-reported model",
            provenance: backend.provenance,
            completionDisclosure: nil,
            role: nil
        )
    }

    // Backend IDs are arbitrary input: a syntactically tidy string can still be a
    // private filename, hash, or user-chosen alias. Only reviewed public spellings
    // are displayable. Never normalize a path or extract a basename here.
    private static let displaySafeModelAliases = [
        "gpt-oss", "gemma", "qwen", "qwen2.5-14b", "llama3.2:latest", "phi-4"
    ]

    private static func displaySafeModelIdentity(_ backend: LocalBackendState) -> String? {
        guard backend.provenance == .backendReported, let identity = backend.model else { return nil }
        // Return the catalog literal, not text assembled from backend input.
        return displaySafeModelAliases.first { $0 == identity }
    }

    fileprivate static func empty(
        isSnapshotAvailable: Bool,
        localAIActivityState: LocalAIActivitySourceState,
        aiActivityState: AIActivitySourceState
    ) -> Self {
        let isConfigured: Bool
        if case .available = localAIActivityState {
            isConfigured = true
        } else if case .available = aiActivityState {
            isConfigured = true
        } else {
            isConfigured = false
        }
        if isSnapshotAvailable && isConfigured {
            return Self(
                state: .unverified,
                sectionTitle: "Workload status",
                title: "Unverified",
                statusDetail: nil,
                operation: nil,
                route: nil,
                model: nil,
                modelQualification: "Qualification unavailable",
                provenance: .appReported,
                completionDisclosure: nil,
                role: nil
            )
        }
        return Self(
            state: .unavailable,
            sectionTitle: "Workload status",
            title: "Unavailable",
            statusDetail: nil,
            operation: nil,
            route: nil,
            model: nil,
            modelQualification: "Qualification unavailable",
            provenance: .estimated,
            completionDisclosure: nil,
            role: nil
        )
    }

    private static func activityAgeTitle(prefix: String, _ date: Date?, now: Date) -> String? {
        guard let date else { return nil }
        let seconds = max(0, Int(now.timeIntervalSince(date)))
        if seconds < 60 { return "\(prefix) just now" }
        if seconds < 3_600 {
            let minutes = seconds / 60
            return "\(prefix) \(minutes) minute\(minutes == 1 ? "" : "s") ago"
        }
        let hours = seconds / 3_600
        return "\(prefix) \(hours) hour\(hours == 1 ? "" : "s") ago"
    }
}

private enum DashboardActivityDisclosure {
    static let completion = "Completion reports execution, not answer correctness."

    static func forCompletedActivity(_ activity: WorkloadActivity) -> String? {
        guard activity.lifecycle == .completed(.success) else { return nil }
        return completion
    }
}

struct RecentActivityPresentation: Equatable {
    let title: String
    let detail: String?
    let provenance: ObservationProvenance
    let completionDisclosure: String?

    init(activity: WorkloadActivity) {
        title = activity.title
        detail = activity.detailNote
        provenance = activity.provenance
        completionDisclosure = DashboardActivityDisclosure.forCompletedActivity(activity)
    }
}
