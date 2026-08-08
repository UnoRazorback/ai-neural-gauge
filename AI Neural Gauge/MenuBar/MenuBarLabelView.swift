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
        let snapshot = monitoringService.latestSnapshot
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
        let snapshot = monitoringService.latestSnapshot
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
        return "\(baseDescription), menu-bar mode \(settings.menuBarDisplayMode.title), process metrics \(freshness), \(pauseState), selected value \(selectedValue)"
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
