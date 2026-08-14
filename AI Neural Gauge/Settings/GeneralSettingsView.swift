import SwiftUI

struct GeneralSettingsView: View {
    @ObservedObject var model: AppModel
    @ObservedObject private var settings: AppSettings

    init(model: AppModel) {
        self.model = model
        _settings = ObservedObject(wrappedValue: model.settings)
    }

    var body: some View {
        Form {
            Section {
                Picker("Menu-bar detail", selection: binding(\.menuBarDisplayMode)) {
                    ForEach(MenuBarDisplayMode.allCases, id: \.self) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .accessibilityIdentifier("settings.menuBarDisplayMode")

                Text("Minimal shows the Pulse Chip only. Compact adds one selected metric. Diagnostic shows AI CPU and AI memory together.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                if settings.menuBarDisplayMode == .compact {
                    Picker("Compact metric", selection: binding(\.menuBarMetric)) {
                        ForEach(MenuBarMetric.allCases, id: \.self) { metric in
                            Text(metric.title).tag(metric)
                        }
                    }
                    .accessibilityIdentifier("settings.compactMetric")
                }
            } header: {
                Text("General")
                    .accessibilityIdentifier("settings.general")
            }

            Section("Startup") {
                Toggle("Launch at login", isOn: launchAtLoginEnabled)
                Text(model.launchAtLoginStatus.message)
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                if let error = model.launchAtLoginError {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }
        }
        .formStyle(.grouped)
    }

    private var launchAtLoginEnabled: Binding<Bool> {
        Binding(
            get: { model.launchAtLoginStatus == .enabled },
            set: { model.setLaunchAtLogin(enabled: $0) }
        )
    }

    private func binding<Value>(_ keyPath: ReferenceWritableKeyPath<AppSettings, Value>) -> Binding<Value> {
        Binding(
            get: { settings[keyPath: keyPath] },
            set: { settings[keyPath: keyPath] = $0 }
        )
    }
}
