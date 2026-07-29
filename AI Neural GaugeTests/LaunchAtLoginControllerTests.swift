import XCTest
@testable import AI_Neural_Gauge

final class LaunchAtLoginControllerTests: XCTestCase {
    func testStatusPresentationExplainsApprovalAndFailure() {
        XCTAssertEqual(LaunchAtLoginStatus.requiresApproval.message, "Approval is required in System Settings.")
        XCTAssertEqual(LaunchAtLoginStatus.failed("Service unavailable").message, "Service unavailable")
    }
}
