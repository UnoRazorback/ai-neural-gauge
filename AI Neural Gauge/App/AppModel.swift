import Combine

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

    func requestDashboard() {
        isDashboardRequested = true
    }
}
