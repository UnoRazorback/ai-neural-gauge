import SwiftUI

@MainActor
struct LocalAIActivityAppComposition {
    let settings: AppSettings
    let localAIActivityController: LocalAIActivitySourceController
    let localAIActivityWakeObserver: LocalAIActivityWakeObserver
    let aiActivityController: AIActivitySourceController
    private let configurationEnabled: Bool

    init(
        configuration: LocalAIActivityConfiguration,
        settings: AppSettings,
        notificationCenter: any LocalAIActivityNotificationCenter,
        readerFactory: (LocalAIActivityConfiguration) -> any LocalAIActivityLedgerReading = { configuration in
            LocalAIActivityLedgerReader(
                containerLocator: ConfiguredLocalAIActivityContainer(
                    configuration: configuration,
                    fileManager: .default
                )
            )
        }
    ) {
        let reader = configuration.groupIdentifier.map { _ in readerFactory(configuration) }
        self.settings = settings
        localAIActivityController = LocalAIActivitySourceController(
            reader: reader,
            enabled: configuration.isEnabled && settings.localAIActivityEnabled
        )
        let aiReader = configuration.groupIdentifier.map { groupIdentifier in
            AIActivityLedgerReader(
                containerLocator: ConfiguredAIActivityContainer(
                    groupIdentifier: groupIdentifier,
                    fileManager: .default
                )
            )
        }
        aiActivityController = AIActivitySourceController(
            reader: aiReader,
            enabled: configuration.isEnabled
        )
        localAIActivityWakeObserver = LocalAIActivityWakeObserver(
            center: notificationCenter,
            name: configuration.wakeNotificationName
        )
        configurationEnabled = configuration.isEnabled
    }

    func makeSnapshotCollector() -> SnapshotCollector {
        SnapshotCollector(
            localAIActivityController: localAIActivityController,
            aiActivityController: aiActivityController
        )
    }

    func makeAppModel(
        monitoringService: MonitoringService,
        launchAtLoginController: any LaunchAtLoginControlling = LaunchAtLoginController(),
        notificationController: NotificationController = NotificationController(),
        backendConnectionController: BackendConnectionController = BackendConnectionController(),
        metadataProvider: any AppMetadataProviding = SystemAppMetadataProvider()
    ) -> AppModel {
        AppModel(
            monitoringService: monitoringService,
            settings: settings,
            localAIActivityController: localAIActivityController,
            localAIActivityWakeObserver: localAIActivityWakeObserver,
            localAIActivityConfigurationEnabled: configurationEnabled,
            launchAtLoginController: launchAtLoginController,
            notificationController: notificationController,
            backendConnectionController: backendConnectionController,
            metadataProvider: metadataProvider
        )
    }
}

@main
struct AINeuralGaugeApp: App {
    @StateObject private var model: AppModel
    @Environment(\.scenePhase) private var scenePhase

    @MainActor
    init() {
        let arguments = ProcessInfo.processInfo.arguments
        let windowRequest = UITestWindowRequest(arguments: arguments)
        let notificationStatus = NotificationController.uiTestAuthorizationStatus(arguments: arguments)
#if DEBUG
        let dashboardScenario = DashboardUITestScenario(arguments: arguments)
#endif
        let settings = AppSettings()
        let localAIActivityConfiguration = LocalAIActivityConfiguration(bundle: .main)
        let localAIActivityComposition = LocalAIActivityAppComposition(
            configuration: localAIActivityConfiguration,
            settings: settings,
            notificationCenter: DistributedLocalAIActivityNotificationCenter()
        )
        let monitoringService: MonitoringService
#if DEBUG
        if arguments.contains("--ui-test-alert-fixture") {
            monitoringService = MonitoringService(
                collector: UITestSnapshotCollector(snapshot: Self.alertFixture()),
                automaticallyStarts: false
            )
        } else if let dashboardScenario {
            monitoringService = MonitoringService(
                collector: UITestDashboardScenarioCollector(
                    snapshot: Self.dashboardScenarioFixture(dashboardScenario),
                    delayFixture: arguments.contains("--ui-test-dashboard-delay-fixture"),
                    withholdFixture: arguments.contains("--ui-test-dashboard-withhold-fixture")
                ),
                automaticallyStarts: true
            )
        } else if arguments.contains("--ui-test-dashboard-fixture") {
            monitoringService = MonitoringService(
                collector: UITestSnapshotCollector(
                    snapshot: Self.localAIActivityDashboardFixture(
                        fixture: UITestLocalAIActivityFixture(arguments: arguments) ?? .notConfigured
                    )
                ),
                automaticallyStarts: true
            )
        } else if windowRequest == .about || windowRequest == .setup || notificationStatus != nil {
            monitoringService = MonitoringService(
                collector: UITestSnapshotCollector(snapshot: Self.setupFixture()),
                automaticallyStarts: false
            )
        } else {
            monitoringService = MonitoringService(
                collector: localAIActivityComposition.makeSnapshotCollector()
            )
        }
#else
        if arguments.contains("--ui-test-alert-fixture") {
            monitoringService = MonitoringService(
                collector: UITestSnapshotCollector(snapshot: Self.alertFixture()),
                automaticallyStarts: false
            )
        } else if arguments.contains("--ui-test-dashboard-fixture") {
            monitoringService = MonitoringService(
                collector: UITestSnapshotCollector(snapshot: Self.dashboardFixture()),
                automaticallyStarts: true
            )
        } else if windowRequest == .about || windowRequest == .setup || notificationStatus != nil {
            monitoringService = MonitoringService(
                collector: UITestSnapshotCollector(snapshot: Self.setupFixture()),
                automaticallyStarts: false
            )
        } else {
            monitoringService = MonitoringService(
                collector: localAIActivityComposition.makeSnapshotCollector()
            )
        }
#endif

        let notificationController: NotificationController
        if let notificationStatus {
            notificationController = NotificationController(
                service: UITestNotificationService(status: notificationStatus),
                openNotificationSettings: { true },
                fixtureMessages: NotificationFixtureMessages(
                    openedSettings: "Notification Settings opening was handled by the UI test fixture.",
                    sentTestNotification: "Test notification was handled by the UI test fixture."
                )
            )
        } else {
            notificationController = NotificationController()
        }

        let backendConnectionController: BackendConnectionController
        let launchAtLoginController: any LaunchAtLoginControlling
        if windowRequest == .setup {
            backendConnectionController = BackendConnectionController(
                ollamaProbe: { Self.backendFixture(.ollama) },
                lmStudioProbe: { Self.backendFixture(.lmStudio) }
            )
            launchAtLoginController = UITestLaunchAtLoginController()
        } else {
            backendConnectionController = BackendConnectionController()
            launchAtLoginController = LaunchAtLoginController()
        }

        let appModel = localAIActivityComposition.makeAppModel(
            monitoringService: monitoringService,
            launchAtLoginController: launchAtLoginController,
            notificationController: notificationController,
            backendConnectionController: backendConnectionController
        )
        if arguments.contains("--ui-test-alert-fixture") {
            appModel.evaluateAlert(after: Self.alertFixture())
        }
        _model = StateObject(wrappedValue: appModel)
    }

    var body: some Scene {
        MenuBarExtra {
            MenuBarContentView(model: model)
        } label: {
            MenuBarLabelView(model: model)
                .background(UITestLaunchWindowOpener(model: model))
        }
        .menuBarExtraStyle(.window)
        .onChange(of: scenePhase) { phase in
            guard phase == .active else { return }
            Task { await model.refreshNotificationAuthorization() }
        }

        Window("AI Neural Gauge Dashboard", id: "dashboard") {
#if DEBUG
            if UITestWindowRequest(arguments: ProcessInfo.processInfo.arguments) == .alertFixture {
                MenuBarContentView(model: model)
            } else if ProcessInfo.processInfo.arguments.contains("--ui-test-local-ai-activity-fixture") {
                UITestLocalAIActivityDiagnosticsView(model: model)
            } else {
                DashboardView(model: model)
                    .modifier(UITestDashboardEnvironment())
            }
#else
            if UITestWindowRequest(arguments: ProcessInfo.processInfo.arguments) == .alertFixture {
                MenuBarContentView(model: model)
            } else {
                DashboardView(model: model)
            }
#endif
        }
        .defaultSize(width: 920, height: 760)

        Settings {
            SettingsView(model: model)
        }

        Window("AI Neural Gauge Setup", id: "setup") {
            SetupDiagnosticsView(model: model)
                .frame(minWidth: 560, maxWidth: 560, minHeight: 520)
                .task {
                    await model.refreshNotificationAuthorization()
                }
        }
        .defaultSize(width: 560, height: 520)

        Window("About AI Neural Gauge", id: "about") {
            if UITestWindowRequest(arguments: ProcessInfo.processInfo.arguments) == .about {
                UITestAboutView(model: model)
            } else {
                AboutView(
                    metadata: model.metadata,
                    diagnostics: { model.diagnosticsReport() }
                )
            }
        }
        .defaultSize(width: 520, height: 560)

    }

    private static func dashboardFixture(
        at timestamp: Date = .now,
        activities: [WorkloadActivity] = [],
        localAIActivityState: LocalAIActivitySourceState = .notConfigured,
        aiActivityState: AIActivitySourceState = .notConfigured,
        localBackendStates: [LocalBackendState]? = nil
    ) -> DashboardSnapshot {
        let snapshot = DashboardSnapshot(
            timestamp: timestamp,
            isAvailable: true,
            health: SystemHealthSnapshot(
                timestamp: timestamp,
                systemCPUPercent: 24,
                perCoreCPUPercent: [24],
                availableMemoryBytes: 8_000_000_000,
                memoryPressure: .normal,
                swapUsedBytes: 0,
                thermalState: .nominal,
                powerSource: .ac,
                isLowPowerModeEnabled: false,
                batteryChargePercent: 100
            ),
            aiCPUPercent: 18,
            aiMemoryBytes: 3_200_000_000,
            leadingAIApplicationName: "UI test fixture",
            hasActiveLocalModel: true,
            localBackendStates: localBackendStates ?? [
                LocalBackendState(
                    backend: .ollama,
                    status: .loaded,
                    model: "qwen-ui-fixture",
                    provenance: .backendReported,
                    sampledAt: timestamp,
                    isStale: false,
                    failureMessage: nil
                )
            ],
            activities: activities,
            sourceAvailability: [LocalBackendKind.ollama.rawValue: .available],
            localAIActivityState: localAIActivityState,
            aiActivityState: aiActivityState,
            processMetricAvailability: .available,
            processMetricsSampledAt: timestamp
        )
#if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--ui-test-task-resources") {
            var copy = snapshot
            let process = ClassifiedProcess(record: ProcessRecord(pid: 1234, ppid: 1, cpuPercent: 150,
                memoryPercent: 0, rssKilobytes: 2048, commandName: "python3", arguments: "python3"),
                confidence: .likelyHelper, reason: "Verified task tree", rootName: "ChatGPT / Codex")
            copy.taskResources = [TaskResourceSample(id: UUID(), label: "Database refresh", application: "ChatGPT / Codex",
                status: "Running · verified process tree", progress: "3 / 10 units reported", processes: [process],
                history: [HistorySample(timestamp: timestamp, cpuPercent: 150, memoryBytes: 2_097_152)])]
            return copy
        }
#endif
        return snapshot
    }

#if DEBUG
    fileprivate static func dashboardScenarioFixture(
        _ scenario: DashboardUITestScenario,
        at timestamp: Date = .now
    ) -> DashboardSnapshot {
        switch scenario {
        case .activeLocal:
            return dashboardFixture(
                at: timestamp,
                activities: scenario.appReportedActivities(at: timestamp),
                localAIActivityState: .available(activeCount: 1, recentCount: 1, rejectedCount: 0),
                localBackendStates: []
            )
        case .completedRoundtable, .failedRoundtable, .interruptedRoundtable,
             .expiredRoundtable, .unknownRoundtable, .activeWithHistory:
            let activities = scenario.roundtableActivities(at: timestamp)
            return dashboardFixture(
                at: timestamp,
                activities: activities,
                aiActivityState: .available(
                    activeCount: activities.filter { $0.lifecycle == .active }.count,
                    recentCount: activities.filter { $0.lifecycle != .active }.count,
                    rejectedCount: 0
                ),
                localBackendStates: []
            )
        case .loadedIdle:
            return dashboardFixture(
                at: timestamp,
                localAIActivityState: .available(activeCount: 0, recentCount: 0, rejectedCount: 0),
                localBackendStates: [
                    LocalBackendState(
                        backend: .llamaCpp,
                        status: .loaded,
                        model: "gpt-oss",
                        provenance: .backendReported,
                        sampledAt: timestamp,
                        isStale: false,
                        failureMessage: nil
                    )
                ]
            )
        case .unavailable:
            return dashboardFixture(
                at: timestamp,
                localAIActivityState: .unavailable,
                localBackendStates: []
            )
        }
    }

    private static func localAIActivityDashboardFixture(
        at timestamp: Date = .now,
        fixture: UITestLocalAIActivityFixture
    ) -> DashboardSnapshot {
        dashboardFixture(
            at: timestamp,
            activities: fixture.activities(at: timestamp),
            localAIActivityState: fixture.sourceState
        )
    }
#endif

    private static func alertFixture(at timestamp: Date = .now) -> DashboardSnapshot {
        DashboardSnapshot(
            timestamp: timestamp,
            isAvailable: true,
            health: SystemHealthSnapshot(
                timestamp: timestamp,
                systemCPUPercent: nil,
                perCoreCPUPercent: nil,
                availableMemoryBytes: nil,
                memoryPressure: .critical,
                swapUsedBytes: nil,
                thermalState: .nominal,
                powerSource: .ac,
                isLowPowerModeEnabled: false,
                batteryChargePercent: nil
            ),
            aiCPUPercent: 0,
            aiMemoryBytes: 0,
            leadingAIApplicationName: nil,
            hasActiveLocalModel: false,
            processMetricAvailability: .unavailable(message: "UI fixture process metrics unavailable"),
            processMetricsSampledAt: nil
        )
    }

    private static func setupFixture(at timestamp: Date = .now) -> DashboardSnapshot {
        DashboardSnapshot(
            timestamp: timestamp,
            isAvailable: true,
            health: DashboardSnapshot.unavailable.health,
            aiCPUPercent: 0,
            aiMemoryBytes: 0,
            leadingAIApplicationName: nil,
            hasActiveLocalModel: false,
            localBackendStates: [],
            processMetricAvailability: .available,
            processMetricsSampledAt: timestamp
        )
    }

    nonisolated private static func backendFixture(_ backend: LocalBackendKind) -> LocalModelSourceSample {
        let timestamp = Date(timeIntervalSince1970: 1_000)
        return LocalModelSourceSample(
            activities: [],
            availability: .available,
            backendState: LocalBackendState(
                backend: backend,
                status: .idle,
                model: nil,
                provenance: .backendReported,
                sampledAt: timestamp,
                isStale: false,
                failureMessage: nil
            )
        )
    }
}

#if DEBUG
/// Emitted by the same DashboardView body that renders this snapshot, not merely
/// by the collector. It lets the capture host wait for SwiftUI to consume it.
struct UITestDashboardRenderedSnapshotKey: PreferenceKey {
    static let defaultValue: DashboardSnapshot? = nil
    static func reduce(value: inout DashboardSnapshot?, nextValue: () -> DashboardSnapshot?) {
        value = nextValue() ?? value
    }
}

private actor UITestDashboardScenarioCollector: SnapshotCollecting {
    let snapshot: DashboardSnapshot
    let delayFixture: Bool
    let withholdFixture: Bool

    init(snapshot: DashboardSnapshot, delayFixture: Bool, withholdFixture: Bool) {
        self.snapshot = snapshot
        self.delayFixture = delayFixture
        self.withholdFixture = withholdFixture
    }

    func collect(forceWorkloads: Bool) async -> DashboardSnapshot {
        if withholdFixture { return .unavailable }
        if delayFixture { try? await Task.sleep(for: .seconds(8)) }
        return snapshot
    }
}

/// Native environment and window overrides exist only in the explicit dashboard fixture.
private struct UITestDashboardEnvironment: ViewModifier {
    @Environment(\.dynamicTypeSize) private var inheritedTypeSize
    @State private var renderedSnapshot: DashboardSnapshot?

    func body(content: Content) -> some View {
        let arguments = ProcessInfo.processInfo.arguments
        let isScenario = DashboardUITestScenario(arguments: arguments) != nil
        content
            .onPreferenceChange(UITestDashboardRenderedSnapshotKey.self) { renderedSnapshot = $0 }
            .environment(\.dynamicTypeSize, isScenario && arguments.contains("--ui-test-dashboard-increased-text") ? .accessibility3 : inheritedTypeSize)
            .preferredColorScheme(isScenario ? colorScheme(arguments) : nil)
            .background {
                if let scenario = DashboardUITestScenario(arguments: arguments),
                   let index = arguments.firstIndex(of: "--ui-test-dashboard-width"),
                   arguments.indices.contains(index + 1),
                   let width = Int(arguments[index + 1]), [720, 1200].contains(width) {
                    UITestDashboardWindowSize(
                        width: CGFloat(width), screenshotURL: screenshotURL(arguments),
                        scenario: scenario, renderedSnapshot: renderedSnapshot
                    )
                }
            }
    }

    private func colorScheme(_ arguments: [String]) -> ColorScheme? {
        guard let index = arguments.firstIndex(of: "--ui-test-dashboard-appearance"),
              arguments.indices.contains(index + 1) else { return nil }
        switch arguments[index + 1] {
        case "dark": return .dark
        case "light": return .light
        default: return nil
        }
    }

    private func screenshotURL(_ arguments: [String]) -> URL? {
        guard let index = arguments.firstIndex(of: "--ui-test-dashboard-screenshot"),
              arguments.indices.contains(index + 1) else { return nil }
        let url = URL(fileURLWithPath: arguments[index + 1]).resolvingSymlinksInPath()
        let directory = url.deletingLastPathComponent()
        // XCTest's sandbox has a different temporary root from this unsandboxed
        // Debug app. This is the existing runner's output container, not an App Group.
        let runnerTemporaryRoot = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Containers/com.scottray.ai-neural-gauge.uitests.xctrunner/Data/tmp")
            .resolvingSymlinksInPath()
        guard directory.deletingLastPathComponent().path == runnerTemporaryRoot.path,
              directory.lastPathComponent.hasPrefix("ai-neural-gauge-dashboard-task4-captures-"),
              ["laptop-light.png", "wide-light.png", "laptop-dark.png", "laptop-increased-text.png"].contains(url.lastPathComponent),
              FileManager.default.fileExists(atPath: directory.path),
              !FileManager.default.fileExists(atPath: url.path),
              !FileManager.default.fileExists(atPath: url.appendingPathExtension("status").path) else { return nil }
        return url
    }
}

private struct UITestDashboardWindowSize: NSViewRepresentable {
    let width: CGFloat
    let screenshotURL: URL?
    let scenario: DashboardUITestScenario
    let renderedSnapshot: DashboardSnapshot?

    func makeNSView(context: Context) -> WindowSizeView {
        let view = WindowSizeView()
        view.requestedWidth = width
        view.screenshotURL = screenshotURL
        view.scenario = scenario
        view.renderedSnapshot = renderedSnapshot
        return view
    }

    func updateNSView(_ nsView: WindowSizeView, context: Context) {
        nsView.renderedSnapshot = renderedSnapshot
    }

    final class WindowSizeView: NSView {
        var requestedWidth: CGFloat = 720
        var screenshotURL: URL?
        var scenario: DashboardUITestScenario = .activeLocal
        var renderedSnapshot: DashboardSnapshot?
        private var captureStarted = false
        private var captureFinished = false
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else { return }
            DispatchQueue.main.async {
                var frame = window.frame
                frame.size = NSSize(width: self.requestedWidth, height: 760)
                window.setFrame(frame, display: true)
                window.center()
                if self.screenshotURL != nil, !self.captureStarted {
                    self.captureStarted = true
                    self.captureWhenReady(deadline: ProcessInfo.processInfo.systemUptime + 12)
                }
            }
        }

        private func captureWhenReady(deadline: TimeInterval, laidOutSnapshot: DashboardSnapshot? = nil) {
            guard !captureFinished else { return }
            guard ProcessInfo.processInfo.systemUptime < deadline else {
                finishCapture("failed:fixture-layout-timeout")
                return
            }
            if let window, window.isVisible, let content = window.contentView,
               abs(window.frame.width - requestedWidth) < 1,
               abs(window.frame.height - 760) < 1,
               let snapshot = renderedSnapshot,
               snapshot.replacing(history: []) == AINeuralGaugeApp.dashboardScenarioFixture(scenario, at: snapshot.timestamp) {
                content.layoutSubtreeIfNeeded()
                // A second main-run-loop pass must see the same rendered fixture
                // after native layout. No elapsed delay is treated as readiness.
                if laidOutSnapshot == snapshot, !content.needsLayout, !content.bounds.isEmpty {
                    guard let bitmap = content.bitmapImageRepForCachingDisplay(in: content.bounds) else {
                        finishCapture("failed:bitmap-unavailable")
                        return
                    }
                    window.effectiveAppearance.performAsCurrentDrawingAppearance {
                        content.displayIfNeeded()
                        content.cacheDisplay(in: content.bounds, to: bitmap)
                    }
                    guard let png = bitmap.representation(using: .png, properties: [:]), let screenshotURL else {
                        finishCapture("failed:png-unavailable")
                        return
                    }
                    do {
                        try png.write(to: screenshotURL, options: .withoutOverwriting)
                        finishCapture("captured:\(scenario.rawValue)")
                    } catch {
                        finishCapture("failed:capture-write")
                    }
                    return
                }
                DispatchQueue.main.async { [weak self] in
                    self?.captureWhenReady(deadline: deadline, laidOutSnapshot: snapshot)
                }
            } else {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
                    self?.captureWhenReady(deadline: deadline)
                }
            }
        }

        private func finishCapture(_ status: String) {
            captureFinished = true
            guard let screenshotURL else { return }
            // Fixed, content-free result beside the already-validated output;
            // preserve the same directory and no-overwrite boundaries.
            try? Data(status.utf8).write(to: screenshotURL.appendingPathExtension("status"), options: .withoutOverwriting)
        }
    }
}

private struct UITestLocalAIActivityDiagnosticsView: View {
    @ObservedObject var model: AppModel
    @ObservedObject private var monitoringService: MonitoringService

    init(model: AppModel) {
        self.model = model
        _monitoringService = ObservedObject(wrappedValue: model.monitoringService)
    }

    var body: some View {
        let snapshot = monitoringService.latestSnapshot
        AdvancedDiagnosticsView(
            sourceAvailability: snapshot.sourceAvailability,
            diagnostics: snapshot.diagnostics,
            backendStates: snapshot.localBackendStates,
            activities: snapshot.activities,
            localAIActivityState: snapshot.localAIActivityState,
            now: snapshot.timestamp,
            expandedByDefault: true
        )
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private enum UITestLocalAIActivityFixture {
    case populated
    case notConfigured
    case unavailable
    case disabled
    case empty

    init?(arguments: [String]) {
        guard let flag = arguments.firstIndex(of: "--ui-test-local-ai-activity-state") else { return nil }
        let valueIndex = arguments.index(after: flag)
        guard arguments.indices.contains(valueIndex) else { return nil }
        switch arguments[valueIndex] {
        case "populated": self = .populated
        case "notConfigured": self = .notConfigured
        case "unavailable": self = .unavailable
        case "disabled": self = .disabled
        case "empty": self = .empty
        default: return nil
        }
    }

    var sourceState: LocalAIActivitySourceState {
        switch self {
        case .populated: .available(activeCount: 1, recentCount: 1, rejectedCount: 0)
        case .notConfigured: .notConfigured
        case .unavailable: .unavailable
        case .disabled: .disabled
        case .empty: .available(activeCount: 0, recentCount: 0, rejectedCount: 0)
        }
    }

    func activities(at timestamp: Date) -> [WorkloadActivity] {
        guard self == .populated else { return [] }
        return [
            WorkloadActivity(
                kind: .localAIActivity,
                title: "Apple Foundation Models · LocalOCR Studio",
                operation: "Summarizing",
                lifecycle: .active,
                route: .local,
                lastActivity: timestamp,
                detailNote: "Summarizing · On device · Active",
                sourceID: "11111111-1111-4111-8111-111111111111",
                provenance: .appReported
            ),
            WorkloadActivity(
                kind: .localAIActivity,
                title: "Apple Foundation Models · LocalOCR MCP",
                operation: "Extracting",
                lifecycle: .completed(.success),
                route: .local,
                lastActivity: timestamp.addingTimeInterval(-720),
                detailNote: "Extracting · On device · Completed 12 minutes ago",
                sourceID: "22222222-2222-4222-8222-222222222222",
                provenance: .appReported
            )
        ]
    }
}

private enum DashboardUITestScenario: String {
    case activeLocal = "active-local"
    case completedRoundtable = "completed-roundtable"
    case failedRoundtable = "failed-roundtable"
    case interruptedRoundtable = "interrupted-roundtable"
    case expiredRoundtable = "expired-roundtable"
    case unknownRoundtable = "unknown-roundtable"
    case activeWithHistory = "active-with-history"
    case loadedIdle = "loaded-idle"
    case unavailable = "unavailable"

    init?(arguments: [String]) {
        guard let flag = arguments.firstIndex(of: "--ui-test-dashboard-scenario") else { return nil }
        let valueIndex = arguments.index(after: flag)
        guard arguments.indices.contains(valueIndex) else { return nil }
        self.init(rawValue: arguments[valueIndex])
    }

    func appReportedActivities(at timestamp: Date) -> [WorkloadActivity] {
        let records = LocalAIActivityLedgerSnapshot(
            active: [record(state: .active, timestamp: timestamp)],
            recent: [record(state: .ended, timestamp: timestamp)],
            state: .available(activeCount: 1, recentCount: 1, rejectedCount: 0),
            validationCounts: [:]
        )
        let safeActivities = LocalAIActivityPresentation.activities(from: records, now: timestamp)
        return safeActivities
    }

    func roundtableActivities(at timestamp: Date) -> [WorkloadActivity] {
        switch self {
        case .completedRoundtable:
            [roundtableActivity(title: "Gemma", lifecycle: .completed(.success), timestamp: timestamp)]
        case .failedRoundtable:
            [roundtableActivity(title: "Gemma", lifecycle: .completed(.failure), timestamp: timestamp)]
        case .interruptedRoundtable:
            [roundtableActivity(title: "Gemma", lifecycle: .completed(.interrupted), timestamp: timestamp)]
        case .expiredRoundtable:
            [roundtableActivity(title: "Gemma", lifecycle: .reportingExpired, timestamp: timestamp)]
        case .unknownRoundtable:
            [roundtableActivity(title: "Gemma", lifecycle: .unknown, timestamp: timestamp)]
        case .activeWithHistory:
            [
                WorkloadActivity(
                    kind: .aiActivity,
                    title: "GPT-OSS",
                    model: "GPT-OSS 120B MXFP4",
                    role: "Contrarian reviewer",
                    operation: "Review · Generating",
                    lifecycle: .active,
                    route: .local,
                    lastActivity: timestamp,
                    sourceID: "roundtable-current",
                    provenance: .appReported
                ),
                roundtableActivity(title: "Gemma", lifecycle: .completed(.success), timestamp: timestamp)
            ]
        case .activeLocal, .loadedIdle, .unavailable:
            []
        }
    }

    private func roundtableActivity(
        title: String,
        lifecycle: WorkloadActivityLifecycle,
        timestamp: Date
    ) -> WorkloadActivity {
        WorkloadActivity(
            kind: .aiActivity,
            title: title,
            model: "Gemma 4 26B A4B Q8",
            role: "Strategic architect & synthesizer",
            operation: "Synthesis · Generating",
            lifecycle: lifecycle,
            route: .local,
            lastActivity: timestamp.addingTimeInterval(-60),
            sourceID: "roundtable-gemma-history",
            provenance: .appReported
        )
    }

    private func record(state: LocalAIState, timestamp: Date) -> LocalAIActivityRecord {
        LocalAIActivityRecord(
            schemaVersion: 1,
            activityID: state == .active
                ? UUID(uuidString: "11111111-1111-4111-8111-111111111111")!
                : UUID(uuidString: "22222222-2222-4222-8222-222222222222")!,
            producerID: "com.rayconsulting.localocr",
            producerRole: state == .active ? .studio : .mcp,
            platform: .macos,
            runtimeFamily: .foundationModels,
            runtimeIdentifier: nil,
            route: .onDevice,
            operation: .generation,
            productTask: .summarize,
            state: state,
            startedAt: timestamp.addingTimeInterval(-120),
            heartbeatAt: timestamp,
            expiresAt: timestamp.addingTimeInterval(30),
            endedAt: state == .ended ? timestamp.addingTimeInterval(-60) : nil,
            outcome: state == .ended ? .success : nil,
            evidence: .participatingAppReported
        )
    }
}
#endif

enum UITestWindowRequest: Equatable {
    case dashboard
    case about
    case setup
    case alertFixture

    init?(arguments: [String]) {
        if arguments.contains("--ui-test-open-dashboard") {
            self = .dashboard
        } else if arguments.contains("--ui-test-open-about") {
            self = .about
        } else if arguments.contains("--ui-test-open-setup") {
            self = .setup
        } else if arguments.contains("--ui-test-alert-fixture") {
            self = .alertFixture
        } else {
            return nil
        }
    }

    var windowID: String {
        switch self {
        case .dashboard: "dashboard"
        case .about: "about"
        case .setup: "setup"
        case .alertFixture: "dashboard"
        }
    }

    static func requestedWindowID(arguments: [String]) -> String? {
        UITestWindowRequest(arguments: arguments)?.windowID
    }
}

private struct UITestLaunchWindowOpener: View {
    @ObservedObject var model: AppModel
    @Environment(\.openWindow) private var openWindow
    @State private var didOpenRequestedWindow = false

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
            .task {
                let arguments = ProcessInfo.processInfo.arguments
                guard !didOpenRequestedWindow,
                      let windowID = UITestWindowRequest.requestedWindowID(arguments: arguments)
                else { return }
                didOpenRequestedWindow = true
                if arguments.contains("--ui-test-open-dashboard") {
                    model.requestDashboard()
                }
                openWindow(id: windowID)
                NSApplication.shared.activate(ignoringOtherApps: true)
            }
    }
}

@MainActor
private final class UITestLaunchAtLoginController: LaunchAtLoginControlling {
    private(set) var status: LaunchAtLoginStatus = .disabled

    func setEnabled(_ enabled: Bool) throws {
        status = enabled ? .enabled : .disabled
    }
}

@MainActor
private final class UITestDiagnosticsPasteboard: ObservableObject, DiagnosticsPasteboard {
    @Published private(set) var preview: String?

    func snapshot() -> [ClipboardItemSnapshot]? { [] }

    func replace(with string: String) -> Bool {
        preview = string
        return true
    }

    func restore(_ snapshot: [ClipboardItemSnapshot]) -> Bool { true }
}

private struct UITestAboutView: View {
    @ObservedObject var model: AppModel
    @StateObject private var pasteboard = UITestDiagnosticsPasteboard()

    var body: some View {
        VStack(spacing: 0) {
            AboutView(
                metadata: model.metadata,
                diagnostics: { model.diagnosticsReport() },
                pasteboard: pasteboard
            )
            if let preview = pasteboard.preview {
                Divider()
                ScrollView {
                    Text(preview)
                        .font(.system(.caption, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .accessibilityIdentifier("about.diagnosticsPreview")
                }
                .frame(height: 150)
            }
        }
        .frame(minWidth: 520, maxWidth: 520, minHeight: 500)
    }
}

private actor UITestSnapshotCollector: SnapshotCollecting {
    let snapshot: DashboardSnapshot

    init(snapshot: DashboardSnapshot) {
        self.snapshot = snapshot
    }

    func collect(forceWorkloads: Bool) async -> DashboardSnapshot {
        snapshot
    }
}
