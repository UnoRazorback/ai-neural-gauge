import Combine
import Foundation

enum GaugePresentationState: Equatable, Sendable {
    case unavailable
    case normal(String)
    case elevated(String)
    case heavy(String)
    case paused
}

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var presentationState: GaugePresentationState = .unavailable
    @Published private(set) var isDashboardRequested = false
    let monitoringService: MonitoringService
    private var subscriptions = Set<AnyCancellable>()

    init(monitoringService: MonitoringService = MonitoringService()) {
        self.monitoringService = monitoringService
        monitoringService.$assessment
            .combineLatest(monitoringService.$isPaused)
            .receive(on: RunLoop.main)
            .sink { [weak self] assessment, isPaused in
                self?.presentationState = isPaused ? .paused : Self.presentation(for: assessment)
            }
            .store(in: &subscriptions)
    }

    func requestDashboard() {
        isDashboardRequested = true
    }

    func pause() { monitoringService.pause() }
    func resume() { monitoringService.resume() }
    func refreshNow() async { await monitoringService.refreshNow() }

    private static func presentation(for assessment: HealthAssessment) -> GaugePresentationState {
        switch assessment.severity {
        case .unavailable: .unavailable
        case .normal: .normal(assessment.primaryExplanation)
        case .elevated: .elevated(assessment.primaryExplanation)
        case .heavy: .heavy(assessment.primaryExplanation)
        }
    }
}
