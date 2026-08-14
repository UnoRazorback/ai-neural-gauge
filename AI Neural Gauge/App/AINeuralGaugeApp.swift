import SwiftUI

@main
struct AINeuralGaugeApp: App {
    @StateObject private var model: AppModel
    @Environment(\.scenePhase) private var scenePhase

    @MainActor
    init() {
        let arguments = ProcessInfo.processInfo.arguments
        let monitoringService: MonitoringService
        if arguments.contains("--ui-test-alert-fixture") {
            monitoringService = MonitoringService(
                collector: UITestSnapshotCollector(snapshot: Self.alertFixture()),
                automaticallyStarts: true
            )
        } else if arguments.contains("--ui-test-dashboard-fixture") {
            monitoringService = MonitoringService(
                collector: UITestSnapshotCollector(snapshot: Self.dashboardFixture()),
                automaticallyStarts: true
            )
        } else {
            monitoringService = MonitoringService()
        }
        _model = StateObject(wrappedValue: AppModel(monitoringService: monitoringService))
    }

    var body: some Scene {
        MenuBarExtra {
            MenuBarContentView(model: model)
        } label: {
            MenuBarLabelView(model: model)
        }
        .menuBarExtraStyle(.window)
        .onChange(of: scenePhase) { phase in
            guard phase == .active else { return }
            Task { await model.refreshNotificationAuthorization() }
        }

        Window("AI Neural Gauge Dashboard", id: "dashboard") {
            DashboardView(model: model)
        }
        .defaultSize(width: 920, height: 760)

        Settings {
            SettingsView(model: model)
        }

        Window("AI Neural Gauge Setup", id: "setup") {
            MonitoringSettingsView(model: model)
                .frame(minWidth: 560, maxWidth: 560, minHeight: 440)
                .task {
                    await model.refreshNotificationAuthorization()
                }
        }
        .defaultSize(width: 560, height: 520)

        Window("About AI Neural Gauge", id: "about") {
            AboutView(
                metadata: model.metadata,
                diagnostics: { model.diagnosticsReport() }
            )
            .frame(minWidth: 520, maxWidth: 520, minHeight: 500)
        }
        .defaultSize(width: 520, height: 560)
    }

    private static func dashboardFixture(at timestamp: Date = .now) -> DashboardSnapshot {
        DashboardSnapshot(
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
            localBackendStates: [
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
            sourceAvailability: [LocalBackendKind.ollama.rawValue: .available],
            processMetricAvailability: .available,
            processMetricsSampledAt: timestamp
        )
    }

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
