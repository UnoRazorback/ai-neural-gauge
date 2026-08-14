import SwiftUI

struct SettingsView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        TabView {
            GeneralSettingsView(model: model)
                .tabItem { Label("General", systemImage: "gearshape") }

            MonitoringSettingsView(model: model)
                .tabItem { Label("Monitoring", systemImage: "waveform.path.ecg") }

            AlertSettingsView(model: model)
                .tabItem { Label("Alerts", systemImage: "bell") }

            AboutSettingsView(model: model)
                .tabItem { Label("About", systemImage: "info.circle") }
        }
        .frame(minWidth: 560, maxWidth: 560, minHeight: 520)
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
