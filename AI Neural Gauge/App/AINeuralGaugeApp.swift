import SwiftUI

@main
struct AINeuralGaugeApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        MenuBarExtra {
            MenuBarContentView(model: model)
        } label: {
            Image(systemName: "waveform.path.ecg")
                .accessibilityLabel("Pulse Chip")
        }
        .menuBarExtraStyle(.window)

        Window("AI Neural Gauge Dashboard", id: "dashboard") {
            DashboardView(model: model)
        }

        Settings {
            SettingsView(model: model)
        }
    }
}
