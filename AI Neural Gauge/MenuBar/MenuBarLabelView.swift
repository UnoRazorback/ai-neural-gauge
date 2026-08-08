import SwiftUI

struct MenuBarLabelView: View {
    @ObservedObject private var model: AppModel
    @ObservedObject private var monitoringService: MonitoringService
    @ObservedObject private var settings: AppSettings
    @Environment(\.openWindow) private var openWindow
    @State private var handledUITestLaunch = false

    init(model: AppModel) {
        _model = ObservedObject(wrappedValue: model)
        _monitoringService = ObservedObject(wrappedValue: model.monitoringService)
        _settings = ObservedObject(wrappedValue: model.settings)
    }

    var body: some View {
        HStack(spacing: 4) {
            Image("MenuBarNeuralDial")
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: 18, height: 18)
                .foregroundStyle(statusColor)
            if !title.isEmpty {
                Text(title)
                    .monospacedDigit()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("menu.statusItem")
        .accessibilityLabel(accessibilityDescription)
        .task {
            guard !handledUITestLaunch,
                  ProcessInfo.processInfo.arguments.contains("--ui-test-open-dashboard")
            else { return }
            handledUITestLaunch = true
            openDashboard()
        }
    }

    private var title: String {
        return GaugeFormatter.menuBarTitle(
            mode: settings.menuBarDisplayMode,
            metric: settings.menuBarMetric,
            aiCPUPercent: snapshot.processMetricAvailability.hasDisplayableMetrics ? snapshot.aiCPUPercent : nil,
            aiMemoryBytes: snapshot.processMetricAvailability.hasDisplayableMetrics ? snapshot.aiMemoryBytes : nil,
            processMetricAvailability: snapshot.processMetricAvailability,
            isPaused: monitoringService.isPaused
        )
    }

    private var accessibilityDescription: String {
        let age = snapshot.processMetricsSampledAt.map {
            max(0, snapshot.timestamp.timeIntervalSince($0))
        }
        let selectedValue = GaugeFormatter.menuBarTitle(
            mode: .compact,
            metric: settings.menuBarMetric,
            aiCPUPercent: snapshot.processMetricAvailability.hasDisplayableMetrics ? snapshot.aiCPUPercent : nil,
            aiMemoryBytes: snapshot.processMetricAvailability.hasDisplayableMetrics ? snapshot.aiMemoryBytes : nil,
            processMetricAvailability: snapshot.processMetricAvailability,
            isPaused: monitoringService.isPaused
        )
        let freshness: String
        switch snapshot.processMetricAvailability {
        case .available: freshness = "fresh"
        case .stale: freshness = "stale"
        case .unavailable: freshness = "unavailable"
        }
        let pauseState = monitoringService.isPaused ? "monitoring paused" : "monitoring active"
        let baseDescription = GaugeFormatter.menuBarAccessibilityDescription(
            title: title,
            stateTitle: model.presentationState.displayTitle,
            metricAgeSeconds: age,
            provenance: .macOSSampled
        )
        let renderedText = title.isEmpty ? "none" : title
        return "\(baseDescription), menu-bar mode \(settings.menuBarDisplayMode.title), process metrics \(freshness), \(pauseState), rendered text \(renderedText), selected value \(selectedValue)"
    }

    private var snapshot: DashboardSnapshot {
        guard ProcessInfo.processInfo.arguments.contains("--ui-test-menu-fixture") else {
            return monitoringService.latestSnapshot
        }
        let timestamp = Date(timeIntervalSince1970: 1_000)
        return DashboardSnapshot(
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
            hasActiveLocalModel: false,
            processMetricAvailability: .available,
            processMetricsSampledAt: timestamp
        )
    }

    private var statusColor: Color {
        switch model.presentationState {
        case .unavailable, .paused: .secondary
        case .normal: .primary
        case .elevated: .orange
        case .heavy: .red
        }
    }

    private func openDashboard() {
        model.requestDashboard()
        openWindow(id: "dashboard")
        NSApplication.shared.activate(ignoringOtherApps: true)
    }
}
