import XCTest

final class AINeuralGaugeUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testDefaultLaunchDoesNotOpenDashboard() async {
        await Self.assertDefaultLaunchDoesNotOpenDashboard()
    }

    @MainActor
    private static func assertDefaultLaunchDoesNotOpenDashboard() {
        let app = makeApplication(settingsSuiteName: freshSettingsSuiteName())
        app.launch()

        XCTAssertFalse(
            app.descendants(matching: .any)
                .matching(identifier: "dashboard.healthSummary")
                .firstMatch
                .waitForExistence(timeout: 1),
            "The production default must remain a silent menu-bar launch."
        )
    }

    func testDashboardActionMakesHealthSummaryVisible() async {
        await Self.assertDashboardActionMakesHealthSummaryVisible()
    }

    @MainActor
    private static func assertDashboardActionMakesHealthSummaryVisible() {
        let app = makeApplication(settingsSuiteName: freshSettingsSuiteName())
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

    func testCompactIsDefaultAndDiagnosticCanBeSelected() async {
        await Self.assertCompactIsDefaultAndDiagnosticCanBeSelected()
    }

    @MainActor
    private static func assertCompactIsDefaultAndDiagnosticCanBeSelected() {
        let defaultApp = makeApplication(settingsSuiteName: freshSettingsSuiteName())
        defaultApp.launchArguments += ["--ui-test-menu-fixture"]
        defaultApp.launch()
        let defaultStatusItem = defaultApp.menuBars.statusItems["menu.statusItem"]
        XCTAssertTrue(defaultStatusItem.waitForExistence(timeout: 5))
        XCTAssertTrue(defaultStatusItem.title.contains("menu-bar mode Compact"))
        XCTAssertTrue(defaultStatusItem.title.contains("3.2 GB"))
        XCTAssertFalse(defaultStatusItem.title.contains("18% · 3.2 GB"))
        defaultApp.terminate()

        let diagnosticApp = makeApplication(settingsSuiteName: freshSettingsSuiteName())
        diagnosticApp.launchArguments += [
            "--ui-test-menu-fixture",
            "-menuBarDisplayMode", "diagnostic"
        ]
        diagnosticApp.launch()
        let diagnosticStatusItem = diagnosticApp.menuBars.statusItems["menu.statusItem"]
        XCTAssertTrue(diagnosticStatusItem.waitForExistence(timeout: 5))
        XCTAssertTrue(diagnosticStatusItem.title.contains("menu-bar mode Diagnostic"))
        XCTAssertTrue(diagnosticStatusItem.title.contains("18% · 3.2 GB"))
    }

    @MainActor
    private static func makeApplication(settingsSuiteName: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += [
            "-ApplePersistenceIgnoreState", "YES",
            "--ui-test-settings-suite", settingsSuiteName
        ]
        return app
    }

    private static func freshSettingsSuiteName() -> String {
        "com.scottray.ai-neural-gauge.uitests.\(UUID().uuidString)"
    }
}
