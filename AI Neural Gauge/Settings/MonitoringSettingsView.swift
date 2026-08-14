import SwiftUI

struct MonitoringSettingsView: View {
    @ObservedObject var model: AppModel
    @ObservedObject private var settings: AppSettings
    @ObservedObject private var monitoringService: MonitoringService

    init(model: AppModel) {
        self.model = model
        _settings = ObservedObject(wrappedValue: model.settings)
        _monitoringService = ObservedObject(wrappedValue: model.monitoringService)
    }

    var body: some View {
        Form {
            Section {
                Picker("AC refresh", selection: binding(\.acRefreshSeconds)) {
                    refreshIntervals
                }
                Picker("Battery refresh", selection: binding(\.batteryRefreshSeconds)) {
                    refreshIntervals
                }
                Toggle("Use battery refresh while unplugged", isOn: binding(\.adaptOnBattery))
                Toggle("Use battery refresh in Low Power Mode", isOn: binding(\.adaptForLowPowerMode))
            } header: {
                Text("Monitoring")
                    .accessibilityIdentifier("settings.monitoring")
            }

            Section("Current status") {
                LabeledContent("Core monitoring", value: model.setupDiagnostics.core.title)
                LabeledContent("Monitoring schedule", value: monitoringService.isPaused ? "Paused" : "Active")
                if let lastRefresh = monitoringService.lastRefresh {
                    LabeledContent("Last refresh", value: lastRefresh.formatted(date: .omitted, time: .standard))
                } else {
                    LabeledContent("Last refresh", value: "Waiting for first sample")
                }

                Button("Refresh Now") {
                    Task { await model.refreshNow() }
                }
            }

            Section("Local backend checks") {
                Text("Scheduled Ollama and LM Studio checks have a 15-second minimum interval. Refresh Now requests an immediate loopback-only sample.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    @ViewBuilder
    private var refreshIntervals: some View {
        Text("5 seconds").tag(5)
        Text("15 seconds").tag(15)
        Text("30 seconds").tag(30)
    }

    private func binding<Value>(_ keyPath: ReferenceWritableKeyPath<AppSettings, Value>) -> Binding<Value> {
        Binding(
            get: { settings[keyPath: keyPath] },
            set: { settings[keyPath: keyPath] = $0 }
        )
    }
}
