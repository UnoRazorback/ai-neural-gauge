import SwiftUI

struct MenuBarContentView: View {
    @ObservedObject var model: AppModel
    @ObservedObject private var monitoringService: MonitoringService
    @Environment(\.openWindow) private var openWindow

    init(model: AppModel) {
        self.model = model
        _monitoringService = ObservedObject(wrappedValue: model.monitoringService)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            CompactStatusView(
                state: model.presentationState,
                assessment: monitoringService.assessment,
                snapshot: monitoringService.latestSnapshot,
                lastRefresh: monitoringService.lastRefresh
            )
            .padding(16)

            if let alert = model.lastAlert {
                alertActions(for: alert)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 16)
            }

            Divider()

            VStack(spacing: 4) {
                actionButton("Open Full Dashboard", systemImage: "macwindow") {
                    openDashboard()
                }
                .accessibilityIdentifier("menu.openDashboard")
                .keyboardShortcut("d", modifiers: .command)

                HStack(spacing: 4) {
                    actionButton(
                        monitoringService.isPaused ? "Resume Monitoring" : "Pause Monitoring",
                        systemImage: monitoringService.isPaused ? "play.fill" : "pause.fill"
                    ) {
                        monitoringService.isPaused ? model.resume() : model.pause()
                    }
                    .accessibilityIdentifier("menu.pauseResume")

                    actionButton("Refresh Now", systemImage: "arrow.clockwise") {
                        Task { await model.refreshNow() }
                    }
                    .accessibilityIdentifier("menu.refresh")
                    .keyboardShortcut("r", modifiers: .command)
                }

                SettingsActionButton()

                actionButton("Open Setup", systemImage: "checklist") {
                    openAppWindow(id: "setup")
                }
                .accessibilityIdentifier("menu.openSetup")

                actionButton("About AI Neural Gauge", systemImage: "info.circle") {
                    openAppWindow(id: "about")
                }
                .accessibilityIdentifier("menu.about")

                Divider()
                    .padding(.vertical, 4)

                actionButton("Quit AI Neural Gauge", systemImage: "power") {
                    NSApplication.shared.terminate(nil)
                }
                .keyboardShortcut("q", modifiers: .command)
            }
            .padding(8)
        }
        .frame(width: 350)
    }

    private func openDashboard() {
        model.requestDashboard()
        openWindow(id: "dashboard")
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    private func openAppWindow(id: String) {
        openWindow(id: id)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    @ViewBuilder
    private func alertActions(for alert: GaugeAlert) -> some View {
        if #available(macOS 14.0, *) {
            ModernAlertActionsView(
                alert: alert,
                mute: { model.muteAlert(alert.kind, until: Date().addingTimeInterval(3_600)) }
            )
        } else {
            AlertActionsView(
                alert: alert,
                mute: { model.muteAlert(alert.kind, until: Date().addingTimeInterval(3_600)) },
                adjustSettings: { SettingsWindowController.open() }
            )
        }
    }

    private func actionButton(
        _ title: String,
        systemImage: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .padding(.horizontal, 8)
                .padding(.vertical, 7)
        }
        .buttonStyle(.plain)
    }
}

struct SettingsActionButton: View {
    var body: some View {
        if #available(macOS 14.0, *) {
            ModernSettingsActionButton()
        } else {
            Button {
                SettingsWindowController.open()
            } label: {
                Label("Settings", systemImage: "gearshape")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 7)
            }
            .buttonStyle(.plain)
            .keyboardShortcut(",", modifiers: .command)
            .accessibilityIdentifier("menu.settings")
        }
    }
}

@available(macOS 14.0, *)
private struct ModernSettingsActionButton: View {
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Button {
            SettingsWindowController.open(using: openSettings)
        } label: {
            Label("Settings", systemImage: "gearshape")
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .padding(.horizontal, 8)
                .padding(.vertical, 7)
        }
        .buttonStyle(.plain)
        .keyboardShortcut(",", modifiers: .command)
        .accessibilityIdentifier("menu.settings")
    }
}
