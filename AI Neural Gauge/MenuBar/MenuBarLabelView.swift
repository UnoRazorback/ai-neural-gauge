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
            Image(systemName: "cpu")
                .overlay {
                    Image(systemName: "waveform.path.ecg")
                        .font(.system(size: 7, weight: .bold))
                }
            Text(title)
                .monospacedDigit()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("AI Neural Gauge, \(title)")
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

    private func openDashboard() {
        model.requestDashboard()
        openWindow(id: "dashboard")
        NSApplication.shared.activate(ignoringOtherApps: true)
    }
}
