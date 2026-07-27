import SwiftUI

struct MenuBarContentView: View {
    @ObservedObject var model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Text("AI Neural Gauge")

        Divider()

        Text("Monitoring unavailable")
            .foregroundStyle(.secondary)

        Button("Open Dashboard") {
            model.requestDashboard()
            openWindow(id: "dashboard")
        }

        Divider()

        Button("Quit AI Neural Gauge") {
            NSApplication.shared.terminate(nil)
        }
    }
}
