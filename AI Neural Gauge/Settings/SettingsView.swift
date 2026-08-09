import SwiftUI

struct SettingsView: View {
    @ObservedObject var model: AppModel
    @ObservedObject private var settings: AppSettings
    @ObservedObject private var notificationController: NotificationController

    init(model: AppModel) {
        self.model = model
        _settings = ObservedObject(wrappedValue: model.settings)
        _notificationController = ObservedObject(wrappedValue: model.notificationController)
    }

    var body: some View {
        Form {
            Section {
                Picker("Menu-bar detail", selection: menuBarDisplayMode) {
                    ForEach(MenuBarDisplayMode.allCases, id: \.self) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .accessibilityIdentifier("settings.menuBarDisplayMode")
                Text("Minimal shows the Neural Dial only. Compact adds one selected metric. Diagnostic shows AI CPU and AI memory together.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                if settings.menuBarDisplayMode == .compact {
                    Picker("Compact metric", selection: menuBarMetric) {
                        ForEach(MenuBarMetric.allCases, id: \.self) { metric in
                            Text(metric.title).tag(metric)
                        }
                    }
                    .accessibilityIdentifier("settings.compactMetric")
                }

                Toggle("Launch at login", isOn: launchAtLoginEnabled)
                Text(model.launchAtLoginStatus.message)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                if let error = model.launchAtLoginError {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            } header: {
                Text("General")
                    .accessibilityIdentifier("settings.general")
            }

            Section("Monitoring") {
                Picker("AC refresh", selection: acRefreshSeconds) {
                    Text("5 seconds").tag(5)
                    Text("15 seconds").tag(15)
                    Text("30 seconds").tag(30)
                }
                Picker("Battery refresh", selection: batteryRefreshSeconds) {
                    Text("5 seconds").tag(5)
                    Text("15 seconds").tag(15)
                    Text("30 seconds").tag(30)
                }
                Toggle("Use battery refresh while unplugged", isOn: adaptOnBattery)
                Toggle("Use battery refresh in Low Power Mode", isOn: adaptForLowPowerMode)
                Text("Scheduled Ollama and LM Studio checks have a 15-second minimum interval. Refresh Now may request an immediate loopback-only sample.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section("Notifications") {
                Toggle("Enable notifications", isOn: notificationsEnabled)
                Text(notificationController.authorizationMessage)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                if let error = notificationController.errorMessage {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }

                Group {
                    Stepper("AI CPU threshold: \(Int(model.settings.aiCPUThresholdPercent))%", value: aiCPUThresholdPercent, in: 1...100, step: 5)
                    Picker("AI CPU sustained for", selection: cpuSustainedSeconds) {
                        Text("30 seconds").tag(30)
                        Text("1 minute").tag(60)
                        Text("5 minutes").tag(5 * 60)
                    }
                    Stepper("AI memory threshold: \(memoryThresholdGigabytes) GB", value: aiMemoryThresholdGigabytes, in: 1...64, step: 1)
                    Picker("AI memory sustained for", selection: memorySustainedSeconds) {
                        Text("30 seconds").tag(30)
                        Text("1 minute").tag(60)
                        Text("5 minutes").tag(5 * 60)
                    }
                    Toggle("Notify for serious thermal state", isOn: notifySeriousThermal)
                    Toggle("Notify for critical memory pressure", isOn: notifyCriticalMemoryPressure)
                    Picker("Cooldown", selection: notificationCooldownSeconds) {
                        Text("5 minutes").tag(5 * 60)
                        Text("15 minutes").tag(15 * 60)
                        Text("30 minutes").tag(30 * 60)
                    }
                }
                .disabled(!settings.notificationsEnabled)
            }

            Section {
                let suppressions = settings.activeAlertSuppressions(at: Date())
                if suppressions.isEmpty {
                    Text("No alert mutes are active.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(suppressions, id: \.kind) { suppression in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(suppression.kind.displayTitle)
                                Text("Muted until \(suppression.expiration.formatted(date: .abbreviated, time: .shortened))")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("Clear") {
                                settings.clearAlertSuppression(suppression.kind)
                            }
                            .accessibilityLabel("Clear \(suppression.kind.displayTitle) alert mute")
                        }
                    }
                }
            } header: {
                Text("Alert mutes")
                    .accessibilityIdentifier("settings.alertSuppressions")
            }
        }
        .padding()
        .frame(width: 460)
    }

    private var menuBarDisplayMode: Binding<MenuBarDisplayMode> { binding(\.menuBarDisplayMode) }
    private var menuBarMetric: Binding<MenuBarMetric> { binding(\.menuBarMetric) }
    private var acRefreshSeconds: Binding<Int> { binding(\.acRefreshSeconds) }
    private var batteryRefreshSeconds: Binding<Int> { binding(\.batteryRefreshSeconds) }
    private var adaptOnBattery: Binding<Bool> { binding(\.adaptOnBattery) }
    private var adaptForLowPowerMode: Binding<Bool> { binding(\.adaptForLowPowerMode) }
    private var cpuSustainedSeconds: Binding<Int> { binding(\.cpuSustainedSeconds) }
    private var memorySustainedSeconds: Binding<Int> { binding(\.memorySustainedSeconds) }
    private var notifySeriousThermal: Binding<Bool> { binding(\.notifySeriousThermal) }
    private var notifyCriticalMemoryPressure: Binding<Bool> { binding(\.notifyCriticalMemoryPressure) }
    private var notificationCooldownSeconds: Binding<Int> { binding(\.notificationCooldownSeconds) }
    private var aiCPUThresholdPercent: Binding<Double> { binding(\.aiCPUThresholdPercent) }

    private var notificationsEnabled: Binding<Bool> {
        Binding(
            get: { settings.notificationsEnabled },
            set: { enabled in
                Task { await model.setNotificationsEnabled(enabled) }
            }
        )
    }

    private var launchAtLoginEnabled: Binding<Bool> {
        Binding(
            get: { model.launchAtLoginStatus == .enabled },
            set: { model.setLaunchAtLogin(enabled: $0) }
        )
    }

    private var aiMemoryThresholdGigabytes: Binding<Int> {
        Binding(
            get: { Int(settings.aiMemoryThresholdBytes / 1_000_000_000) },
            set: { settings.aiMemoryThresholdBytes = Int64($0) * 1_000_000_000 }
        )
    }

    private var memoryThresholdGigabytes: Int {
        Int(settings.aiMemoryThresholdBytes / 1_000_000_000)
    }

    private func binding<Value>(_ keyPath: ReferenceWritableKeyPath<AppSettings, Value>) -> Binding<Value> {
        Binding(
            get: { model.settings[keyPath: keyPath] },
            set: { model.settings[keyPath: keyPath] = $0 }
        )
    }
}

@MainActor
enum SettingsWindowController {
    static func open() {
        NSApplication.shared.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    @available(macOS 14.0, *)
    static func open(using openSettings: OpenSettingsAction) {
        openSettings()
        NSApplication.shared.activate(ignoringOtherApps: true)
    }
}
