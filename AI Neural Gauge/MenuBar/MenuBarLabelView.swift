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
            Text(title)
                .monospacedDigit()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("AI Neural Gauge, status \(statusAccessibilityLabel), \(title)")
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
            state: model.presentationState,
            metric: settings.menuBarMetric,
            aiCPUPercent: snapshot.processMetricAvailability.hasDisplayableMetrics ? snapshot.aiCPUPercent : nil,
            aiMemoryBytes: snapshot.processMetricAvailability.hasDisplayableMetrics ? snapshot.aiMemoryBytes : nil,
            processMetricAvailability: snapshot.processMetricAvailability
        )
    }

    private var statusAccessibilityLabel: String {
        switch model.presentationState {
        case .unavailable: "unavailable"
        case .normal: "normal"
        case .elevated: "elevated"
        case .heavy: "heavy"
        case .paused: "paused"
        }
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
