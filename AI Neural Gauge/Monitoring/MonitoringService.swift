import Combine
import Foundation

public protocol MonitoringClock: Sendable {
    func now() async -> Date
    func sleep(for duration: Duration) async throws
}

public struct SystemMonitoringClock: MonitoringClock {
    public init() {}
    public func now() async -> Date { .now }
    public func sleep(for duration: Duration) async throws { try await Task.sleep(for: duration) }
}

@MainActor
public final class MonitoringService: ObservableObject {
    @Published public private(set) var latestSnapshot: DashboardSnapshot = .unavailable
    @Published public private(set) var assessment: HealthAssessment
    @Published public private(set) var isPaused = false
    @Published public private(set) var lastRefresh: Date?

    private let collector: any SnapshotCollecting
    private let clock: any MonitoringClock
    private var settings: RefreshSettings
    private var thresholds: AlertThresholds
    private var trendBuffer = TrendBuffer()
    private var cadenceHealth = DashboardSnapshot.unavailable.health
    private var scheduledTask: Task<Void, Never>?
    private var startupTask: Task<Void, Never>?
    private var refreshTask: Task<DashboardSnapshot, Never>?

    public init(
        collector: any SnapshotCollecting = SnapshotCollector(),
        settings: RefreshSettings = .defaults,
        thresholds: AlertThresholds = .defaults,
        clock: any MonitoringClock = SystemMonitoringClock(),
        automaticallyStarts: Bool = true
    ) {
        self.collector = collector
        self.settings = settings
        self.thresholds = thresholds
        self.clock = clock
        assessment = HealthEvaluator.evaluate(snapshot: .unavailable, thresholds: thresholds)
        if automaticallyStarts { start() }
    }

    public func start() {
        guard !isPaused, scheduledTask == nil, startupTask == nil else { return }
        startupTask = Task { [weak self] in
            await self?.refresh(rescheduleAfterward: true, forceWorkloads: false)
            self?.startupTask = nil
        }
    }

    public func pause() {
        isPaused = true
        scheduledTask?.cancel()
        scheduledTask = nil
    }

    public func resume() {
        guard isPaused else { return }
        isPaused = false
        start()
    }

    public func refreshNow() async {
        await refresh(rescheduleAfterward: !isPaused, forceWorkloads: true)
    }

    public func updateSettings(_ settings: RefreshSettings) {
        self.settings = settings
        replaceScheduledInterval()
    }

    public func updateThresholds(_ thresholds: AlertThresholds) {
        self.thresholds = thresholds
        assessment = HealthEvaluator.evaluate(snapshot: latestSnapshot, thresholds: thresholds)
    }

    public func updatePowerState(_ health: SystemHealthSnapshot) {
        cadenceHealth = health
        replaceScheduledInterval()
    }

    private func replaceScheduledInterval() {
        scheduledTask?.cancel()
        scheduledTask = nil
        guard !isPaused else { return }
        scheduleNextRefresh()
    }

    private func scheduleNextRefresh() {
        guard !isPaused,
              let interval = RefreshPolicy.interval(settings: settings, health: cadenceHealth, paused: isPaused)
        else { return }
        let clock = clock
        scheduledTask = Task { [weak self, clock] in
            do {
                try await clock.sleep(for: interval)
                guard !Task.isCancelled else { return }
                await self?.runScheduledRefresh()
            } catch {
                // Cancellation is the normal way pause and cadence changes stop a wait.
            }
        }
    }

    private func runScheduledRefresh() async {
        scheduledTask = nil
        await refresh(rescheduleAfterward: !isPaused, forceWorkloads: false)
    }

    private func refresh(rescheduleAfterward: Bool, forceWorkloads: Bool) async {
        if let refreshTask {
            _ = await refreshTask.value
            return
        }
        let collector = collector
        let task = Task<DashboardSnapshot, Never> {
            await collector.collect(forceWorkloads: forceWorkloads)
        }
        refreshTask = task
        let snapshot = await task.value
        refreshTask = nil
        publish(snapshot)
        if rescheduleAfterward { replaceScheduledInterval() }
    }

    private func publish(_ snapshot: DashboardSnapshot) {
        if snapshot.processMetricAvailability.isFresh {
            let sample = HistorySample(timestamp: snapshot.timestamp, cpuPercent: snapshot.aiCPUPercent, memoryBytes: snapshot.aiMemoryBytes)
            trendBuffer.append(sample, now: snapshot.timestamp)
        }
        latestSnapshot = snapshot.replacing(history: trendBuffer.samples)
        cadenceHealth = latestSnapshot.health
        assessment = HealthEvaluator.evaluate(snapshot: latestSnapshot, thresholds: thresholds)
        lastRefresh = snapshot.timestamp
    }

    deinit {
        scheduledTask?.cancel()
        startupTask?.cancel()
    }
}
