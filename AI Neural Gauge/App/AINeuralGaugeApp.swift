import SwiftUI

@main
struct AINeuralGaugeApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        MenuBarExtra {
            MenuBarContentView(model: model)
        } label: {
            MenuBarLabelView(model: model)
        }
        .menuBarExtraStyle(.window)

        Window("AI Neural Gauge Dashboard", id: "dashboard") {
            DashboardView(model: model)
        }
        .defaultSize(width: 920, height: 760)

        Settings {
            SettingsView(model: model)
        }
    }
}
