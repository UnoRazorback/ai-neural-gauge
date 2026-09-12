import SwiftUI

enum LocalAIActivityClearResultPresentation {
    static func message(for result: LocalAIActivityClearResult) -> String {
        result.failedCount == 0
            ? "Cleared \(result.removedCount) recent activity records"
            : "Some recent activity could not be cleared"
    }
}

struct MonitoringSettingsView: View {
    @ObservedObject var model: AppModel
    @ObservedObject private var settings: AppSettings
    @ObservedObject private var monitoringService: MonitoringService
    @State private var localAIActivityActionResult: String?
    @State private var isClearingRecentActivity = false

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
                Text("Scheduled Ollama, LM Studio, and llama.cpp checks have a 15-second minimum interval. Refresh Now requests an immediate loopback-only sample. Use Setup for individual connection tests and local troubleshooting guidance.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section("Participating app activity") {
                Toggle(
                    "Read participating app activity",
                    isOn: Binding(
                        get: { settings.localAIActivityEnabled },
                        set: { enabled in
                            Task { await model.setLocalAIActivityEnabled(enabled) }
                        }
                    )
                )
                .accessibilityIdentifier("settings.localAIActivityEnabled")

                Text("Disabling stops ledger reads and wake observation. It does not prove that this Mac has no model activity.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                Button("Clear Recent Activity") {
                    isClearingRecentActivity = true
                    Task {
                        let result = await model.clearRecentLocalAIActivity()
                        localAIActivityActionResult = LocalAIActivityClearResultPresentation.message(for: result)
                        isClearingRecentActivity = false
                    }
                }
                .disabled(!canClearRecentActivity || isClearingRecentActivity)
                .accessibilityIdentifier("settings.clearRecentLocalAIActivity")

                if let localAIActivityActionResult {
                    Text(localAIActivityActionResult)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("settings.localAIActivityActionResult")
                }
            }
        }
        .formStyle(.grouped)
    }

    private var canClearRecentActivity: Bool {
        guard settings.localAIActivityEnabled else { return false }
        if case let .available(_, recentCount, _) = monitoringService.latestSnapshot.localAIActivityState {
            return recentCount > 0
        }
        return false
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
