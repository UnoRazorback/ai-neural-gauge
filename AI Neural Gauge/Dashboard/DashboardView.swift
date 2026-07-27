import SwiftUI

struct DashboardView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "waveform.path.ecg")
                .font(.largeTitle)
            Text("Monitoring unavailable")
                .font(.title2)
            Text("AI Neural Gauge has not collected a sample yet.")
                .foregroundStyle(.secondary)
        }
        .frame(minWidth: 420, minHeight: 280)
    }
}
