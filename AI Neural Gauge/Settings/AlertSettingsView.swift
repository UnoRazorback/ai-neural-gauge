import Foundation
import SwiftUI

enum NotificationSettingsPrimaryAction: Equatable, Sendable {
    case requestAuthorization
    case openSystemSettings
    case refresh
}

struct NotificationSettingsPresentation: Equatable, Sendable {
    let primaryAction: NotificationSettingsPrimaryAction?
    let showsDeliveryToggle: Bool
    let showsTestAction: Bool

    init(authorization: NotificationAuthorizationPresentation, preferenceEnabled: Bool) {
        switch authorization {
        case .notRequested:
            primaryAction = .requestAuthorization
            showsDeliveryToggle = false
            showsTestAction = false
        case .blocked:
            primaryAction = .openSystemSettings
            showsDeliveryToggle = false
            showsTestAction = false
        case .authorized:
            primaryAction = nil
            showsDeliveryToggle = true
            showsTestAction = preferenceEnabled
        case .unavailable:
            primaryAction = .refresh
            showsDeliveryToggle = false
            showsTestAction = false
        }
    }
}

enum AlertPresetConfirmationText {
    static func message(for values: AlertPresetValues) -> String {
        [
            "AI CPU: \(Int(values.cpuPercent))%",
            "AI memory: \(values.memoryBytes / 1_000_000_000) GB",
            "AI CPU sustained for: \(duration(values.cpuSustainedSeconds))",
            "AI memory sustained for: \(duration(values.memorySustainedSeconds))",
            "Notify for serious thermal state: \(enabledTitle(values.notifySeriousThermal))",
            "Notify for critical memory pressure: \(enabledTitle(values.notifyCriticalMemoryPressure))",
            "Cooldown: \(duration(values.cooldownSeconds))"
        ].joined(separator: "\n")
    }

    private static func duration(_ seconds: Int) -> String {
        if seconds.isMultiple(of: 60) {
            let minutes = seconds / 60
            return minutes == 1 ? "1 minute" : "\(minutes) minutes"
        }
        return seconds == 1 ? "1 second" : "\(seconds) seconds"
    }

    private static func enabledTitle(_ enabled: Bool) -> String {
        enabled ? "On" : "Off"
    }
}

struct AlertSettingsView: View {
    @ObservedObject var model: AppModel
    @ObservedObject private var settings: AppSettings
    @ObservedObject private var notificationController: NotificationController
    @State private var notificationActionInFlight = false
    @State private var confirmation: AlertSettingsConfirmation?

    private let physicalMemoryBytes: Int64

    init(model: AppModel, physicalMemoryBytes: Int64? = nil) {
        self.model = model
        self.physicalMemoryBytes = physicalMemoryBytes ?? model.settings.physicalMemoryBytes
        _settings = ObservedObject(wrappedValue: model.settings)
        _notificationController = ObservedObject(wrappedValue: model.notificationController)
    }

    var body: some View {
        Form {
            Section {
                notificationControls

                if let error = notificationController.errorMessage {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(.red)
                }

                if let confirmation = notificationController.actionConfirmationMessage {
                    Text(confirmation)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("notifications.actionResult")
                }
            } header: {
                Text("Alerts")
                    .accessibilityIdentifier("settings.alerts")
            }

            Section("Alert preset") {
                Picker("Preset", selection: presetSelection) {
                    ForEach(AlertPreset.allCases, id: \.self) { preset in
                        Text(preset.title).tag(preset)
                    }
                }
                .accessibilityIdentifier("alerts.preset")

                Text("Choose a preset to review every value before applying it. Manual threshold changes appear as Custom.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                Button("Reset to Balanced") {
                    confirmation = .preset(.balanced, isReset: true)
                }
                .accessibilityIdentifier("alerts.reset")
            }

            Section("Thresholds") {
                Stepper(
                    "AI CPU threshold: \(Int(settings.aiCPUThresholdPercent))%",
                    value: binding(\.aiCPUThresholdPercent),
                    in: 1 ... 100,
                    step: 5
                )
                .accessibilityIdentifier("alerts.cpuThreshold")
                Picker("AI CPU sustained for", selection: binding(\.cpuSustainedSeconds)) {
                    sustainedDurations
                }
                .accessibilityIdentifier("alerts.cpuDuration")
                Stepper(
                    "AI memory threshold: \(memoryThresholdGigabytes) GB",
                    value: memoryThresholdGigabytesBinding,
                    in: 1 ... 64,
                    step: 1
                )
                .accessibilityIdentifier("alerts.memoryThreshold")
                Picker("AI memory sustained for", selection: binding(\.memorySustainedSeconds)) {
                    sustainedDurations
                }
                .accessibilityIdentifier("alerts.memoryDuration")
                Toggle("Notify for serious thermal state", isOn: binding(\.notifySeriousThermal))
                    .accessibilityIdentifier("alerts.seriousThermal")
                Toggle("Notify for critical memory pressure", isOn: binding(\.notifyCriticalMemoryPressure))
                    .accessibilityIdentifier("alerts.criticalMemoryPressure")
                Picker("Cooldown", selection: binding(\.notificationCooldownSeconds)) {
                    Text("5 minutes").tag(5 * 60)
                    Text("15 minutes").tag(15 * 60)
                    Text("30 minutes").tag(30 * 60)
                }
                .accessibilityIdentifier("alerts.cooldown")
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

                    Button("Clear All Mutes", role: .destructive) {
                        confirmation = .clearMutes
                    }
                }
            } header: {
                Text("Alert mutes")
                    .accessibilityIdentifier("settings.alertSuppressions")
            }
        }
        .formStyle(.grouped)
        .task {
            await model.refreshNotificationAuthorization()
        }
        .alert(item: $confirmation) { confirmationAlert(for: $0) }
    }

    @ViewBuilder
    private var notificationControls: some View {
        let presentation = NotificationSettingsPresentation(
            authorization: notificationController.presentation,
            preferenceEnabled: settings.notificationsEnabled
        )

        HStack(alignment: .firstTextBaseline) {
            Text("Notification authorization")
            Spacer()
            Text(notificationController.authorizationMessage)
                .foregroundStyle(notificationController.presentation == .blocked ? .orange : .secondary)
        }

        if presentation.showsDeliveryToggle {
            Toggle("Deliver alert notifications", isOn: notificationDeliveryEnabled)
                .accessibilityIdentifier("notifications.enable")
        }

        switch presentation.primaryAction {
        case .requestAuthorization:
            Button("Allow Notifications") {
                performNotificationAction {
                    await model.requestNotificationAuthorization()
                }
            }
            .accessibilityIdentifier("notifications.allow")
            .disabled(notificationActionInFlight)
        case .openSystemSettings:
            Button("Open Notification Settings") {
                notificationController.openNotificationSettings()
            }
            .accessibilityIdentifier("notifications.openSettings")
        case .refresh:
            Button("Refresh Authorization") {
                performNotificationAction {
                    await model.refreshNotificationAuthorization()
                }
            }
            .disabled(notificationActionInFlight)
        case nil:
            EmptyView()
        }

        if presentation.showsTestAction {
            Button("Send Test Notification") {
                performNotificationAction {
                    _ = await notificationController.sendTestNotification()
                }
            }
            .accessibilityIdentifier("notifications.test")
            .disabled(notificationActionInFlight)
        }
    }

    @ViewBuilder
    private var sustainedDurations: some View {
        Text("30 seconds").tag(30)
        Text("1 minute").tag(60)
        Text("5 minutes").tag(5 * 60)
    }

    private var notificationDeliveryEnabled: Binding<Bool> {
        Binding(
            get: { settings.notificationsEnabled },
            set: { model.setNotificationDeliveryEnabled($0) }
        )
    }

    private var presetSelection: Binding<AlertPreset> {
        Binding(
            get: {
                AlertPresetCalculator.matching(
                    thresholds: settings.alertThresholds,
                    physicalMemoryBytes: physicalMemoryBytes
                )
            },
            set: { preset in
                guard preset != .custom else { return }
                confirmation = .preset(preset, isReset: false)
            }
        )
    }

    private var memoryThresholdGigabytes: Int {
        Int(settings.aiMemoryThresholdBytes / 1_000_000_000)
    }

    private var memoryThresholdGigabytesBinding: Binding<Int> {
        Binding(
            get: { memoryThresholdGigabytes },
            set: { settings.aiMemoryThresholdBytes = Int64($0) * 1_000_000_000 }
        )
    }

    private func binding<Value>(_ keyPath: ReferenceWritableKeyPath<AppSettings, Value>) -> Binding<Value> {
        Binding(
            get: { settings[keyPath: keyPath] },
            set: { settings[keyPath: keyPath] = $0 }
        )
    }

    private func performNotificationAction(_ action: @escaping @MainActor () async -> Void) {
        notificationActionInFlight = true
        Task {
            await action()
            notificationActionInFlight = false
        }
    }

    private func confirmationAlert(for confirmation: AlertSettingsConfirmation) -> Alert {
        switch confirmation {
        case let .preset(preset, isReset):
            let values = AlertPresetCalculator.values(for: preset, physicalMemoryBytes: physicalMemoryBytes)
            return Alert(
                title: Text(isReset ? "Reset alerts to Balanced?" : "Apply \(preset.title) preset?"),
                message: Text(AlertPresetConfirmationText.message(for: values)),
                primaryButton: .default(Text(isReset ? "Reset to Balanced" : "Apply \(preset.title)")) {
                    settings.apply(preset, physicalMemoryBytes: physicalMemoryBytes)
                },
                secondaryButton: .cancel()
            )
        case .clearMutes:
            return Alert(
                title: Text("Clear all alert mutes?"),
                message: Text("Every active alert mute will be removed immediately."),
                primaryButton: .destructive(Text("Clear All Mutes")) {
                    for suppression in settings.activeAlertSuppressions(at: Date()) {
                        settings.clearAlertSuppression(suppression.kind)
                    }
                },
                secondaryButton: .cancel()
            )
        }
    }
}

private enum AlertSettingsConfirmation: Identifiable {
    case preset(AlertPreset, isReset: Bool)
    case clearMutes

    var id: String {
        switch self {
        case let .preset(preset, isReset): "preset-\(preset.rawValue)-\(isReset)"
        case .clearMutes: "clear-mutes"
        }
    }
}

private extension AlertPreset {
    var title: String {
        switch self {
        case .quiet: "Quiet"
        case .balanced: "Balanced"
        case .sensitive: "Sensitive"
        case .custom: "Custom"
        }
    }
}
