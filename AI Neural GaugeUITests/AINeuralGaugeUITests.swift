import XCTest

@MainActor
final class AINeuralGaugeUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testDefaultLaunchDoesNotOpenDashboard() {
        let app = makeApplication()
        app.launch()

        XCTAssertFalse(
            app.descendants(matching: .any)
                .matching(identifier: "dashboard.healthSummary")
                .firstMatch
                .waitForExistence(timeout: 1),
            "The production default must remain a silent menu-bar launch."
        )
    }

    func testDashboardActionMakesHealthSummaryVisible() {
        let app = makeApplication()
        app.launchArguments.append("--ui-test-open-dashboard")
        app.launch()

        let healthSummary = app.descendants(matching: .any)
            .matching(identifier: "dashboard.healthSummary")
            .firstMatch
        XCTAssertTrue(
            healthSummary.waitForExistence(timeout: 10),
            "The explicit dashboard action should reveal the decision-first health summary."
        )
    }

    private func makeApplication() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-ApplePersistenceIgnoreState", "YES"]
        return app
    }
}
