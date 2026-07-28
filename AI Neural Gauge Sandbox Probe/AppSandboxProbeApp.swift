import AppKit
import SwiftUI

@main
struct AppSandboxProbeApp: App {
    var body: some Scene {
        WindowGroup("AI Neural Gauge Sandbox Probe") {
            SandboxProbeView()
        }
        .windowResizability(.contentSize)
    }
}

private struct SandboxProbeView: View {
    @State private var report: SandboxProbeReport?
    @State private var reportURL: URL?
    @State private var isRunning = false
    @State private var errorMessage: String?

    private let runner = SandboxProbeRunner()

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("App Sandbox Collector Probe")
                    .font(.title2.bold())
                Text("One privacy-safe availability result per collector.")
                    .foregroundStyle(.secondary)
            }

            Group {
                if let report {
                    List(report.results, id: \.collector) { result in
                        HStack(alignment: .top, spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(result.collector)
                                    .font(.headline)
                                Text(result.detail)
                                    .font(.callout)
                                    .foregroundStyle(.secondary)
                                    .textSelection(.enabled)
                            }
                            Spacer()
                            Text(result.status.rawValue)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(statusColor(result.status))
                                .textSelection(.enabled)
                        }
                        .padding(.vertical, 3)
                    }
                    .frame(height: 520)
                } else if isRunning {
                    HStack {
                        Spacer()
                        ProgressView("Sampling collectors…")
                        Spacer()
                    }
                    .frame(height: 520)
                } else {
                    Text(errorMessage ?? "No report has been generated.")
                        .foregroundStyle(errorMessage == nil ? Color.secondary : Color.red)
                        .frame(maxWidth: .infinity, minHeight: 520)
                }
            }

            HStack {
                Button("Run Again") {
                    Task { await runProbe() }
                }
                .disabled(isRunning)

                Button("Reveal Report Location") {
                    guard let reportURL else { return }
                    NSWorkspace.shared.activateFileViewerSelecting([reportURL])
                }
                .disabled(reportURL == nil)

                Spacer()

                if let report {
                    Text(report.generatedAt, style: .time)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(20)
        .frame(width: 720)
        .task {
            guard report == nil, !isRunning else { return }
            await runProbe()
        }
    }

    @MainActor
    private func runProbe() async {
        isRunning = true
        errorMessage = nil
        defer { isRunning = false }

        do {
            let run = try await runner.run()
            report = run.report
            reportURL = run.outputURL
        } catch {
            errorMessage = "The report could not be generated inside the app container."
        }
    }

    private func statusColor(_ status: ProbeStatus) -> Color {
        switch status {
        case .supported:
            .green
        case .permissionRequired:
            .orange
        case .restricted:
            .red
        case .unavailable:
            .secondary
        }
    }
}
