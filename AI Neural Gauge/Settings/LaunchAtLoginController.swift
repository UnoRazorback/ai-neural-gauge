import Foundation
import ServiceManagement

public enum LaunchAtLoginStatus: Equatable, Sendable {
    case enabled
    case disabled
    case requiresApproval
    case failed(String)

    var message: String {
        switch self {
        case .enabled: "Enabled"
        case .disabled: "Disabled"
        case .requiresApproval: "Approval is required in System Settings."
        case .failed(let message): message
        }
    }
}

@MainActor
protocol LaunchAtLoginControlling: AnyObject {
    var status: LaunchAtLoginStatus { get }
    func setEnabled(_ enabled: Bool) throws
}

@MainActor
final class LaunchAtLoginController: LaunchAtLoginControlling, ObservableObject {
    @Published private(set) var status: LaunchAtLoginStatus

    init() {
        status = Self.currentStatus
    }

    func setEnabled(_ enabled: Bool) throws {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            refreshStatus()
        } catch {
            status = .failed(error.localizedDescription)
            throw error
        }
    }

    func refreshStatus() {
        status = Self.currentStatus
    }

    private static var currentStatus: LaunchAtLoginStatus {
        switch SMAppService.mainApp.status {
        case .enabled:
            .enabled
        case .notRegistered:
            .disabled
        case .requiresApproval:
            .requiresApproval
        case .notFound:
            .failed("The app could not be found for login-item registration.")
        @unknown default:
            .failed("Launch at login returned an unknown status.")
        }
    }
}
