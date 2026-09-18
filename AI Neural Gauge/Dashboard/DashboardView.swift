import SwiftUI

struct DashboardView: View {
    @ObservedObject var model: AppModel
    @ObservedObject private var monitoringService: MonitoringService

    init(model: AppModel) {
        self.model = model
        _monitoringService = ObservedObject(wrappedValue: model.monitoringService)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HealthSummaryView(
                    health: presentation.systemHealth,
                    lastRefresh: monitoringService.lastRefresh
                )

                if let alert = model.lastAlert {
                    alertActions(for: alert)
                }
                if case .paused = model.presentationState {
                    Label(OperationalStatusPresentation.pausedMonitoring, systemImage: "pause.circle")
                        .foregroundStyle(.secondary)
                }

                OperatorConsoleView(
                    presentation: presentation,
                    snapshot: snapshot,
                    lastRefresh: monitoringService.lastRefresh,
                    processSampleDetail: OperationalStatusPresentation.processMetricsDetail(snapshot.processMetricAvailability)
                )
            }
            .padding(24)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .frame(minWidth: 520, minHeight: 600)
        .navigationTitle("AI Neural Gauge")
#if DEBUG
        .preference(key: UITestDashboardRenderedSnapshotKey.self, value: snapshot)
#endif
    }

    private var snapshot: DashboardSnapshot { monitoringService.latestSnapshot }
    private var presentation: DashboardPresentation {
        DashboardPresentation.make(snapshot: snapshot, now: snapshot.timestamp)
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
}

/// macOS semantic fonts do not automatically grow with Dynamic Type. Honor the
/// native accessibility-size environment without adding a persisted app setting.
struct DashboardSemanticFont: ViewModifier {
    let font: Font
    let fallbackPointSize: CGFloat
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func body(content: Content) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            if #available(macOS 26.0, *) {
                content.font(font.scaled(by: 1.5))
            } else {
                content.font(.system(size: fallbackPointSize * 1.5))
            }
        } else {
            content.font(font)
        }
    }
}

extension View {
    func dashboardSemanticFont(_ font: Font, fallbackPointSize: CGFloat) -> some View {
        modifier(DashboardSemanticFont(font: font, fallbackPointSize: fallbackPointSize))
    }
}

// Retained for existing consumers; operator-console selection belongs to DashboardPresentation.
enum DashboardActiveWorkloadSelection {
    static func select(from activities: [WorkloadActivity]) -> WorkloadActivity? {
        activities.first { activity in
            switch activity.kind {
            case .ollama, .lmStudio, .llamaCpp:
                false
            case .localAIActivity:
                LocalAIActivityUI.isActive(activity)
            default:
                true
            }
        }
    }
}
