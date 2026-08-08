import XCTest

final class AINeuralGaugeUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testDefaultLaunchDoesNotOpenDashboard() async {
        await Self.assertDefaultLaunchDoesNotOpenDashboard()
    }

    @MainActor
    private static func assertDefaultLaunchDoesNotOpenDashboard() async {
        let app = makeApplication(settingsSuiteName: freshSettingsSuiteName())
        app.launch()

        let stayedHidden = await waitForExistence(
            of: app.descendants(matching: .any)
                .matching(identifier: "dashboard.healthSummary")
                .firstMatch,
            expected: false,
            timeout: 1
        )
        XCTAssertTrue(
            stayedHidden,
            "The production default must remain a silent menu-bar launch."
        )
    }

    func testDashboardActionMakesHealthSummaryVisible() async {
        await Self.assertDashboardActionMakesHealthSummaryVisible()
    }

    @MainActor
    private static func assertDashboardActionMakesHealthSummaryVisible() async {
        let app = makeApplication(settingsSuiteName: freshSettingsSuiteName())
        app.launchArguments.append("--ui-test-open-dashboard")
        app.launch()

        let healthSummary = app.descendants(matching: .any)
            .matching(identifier: "dashboard.healthSummary")
            .firstMatch
        let becameVisible = await waitForExistence(of: healthSummary, expected: true, timeout: 10)
        XCTAssertTrue(
            becameVisible,
            "The explicit dashboard action should reveal the decision-first health summary."
        )
    }

    func testCompactIsDefaultAndDiagnosticCanBeSelected() async {
        await Self.assertCompactIsDefaultAndDiagnosticCanBeSelected()
    }

    @MainActor
    private static func assertCompactIsDefaultAndDiagnosticCanBeSelected() async {
        let defaultApp = makeApplication(settingsSuiteName: freshSettingsSuiteName())
        defaultApp.launchArguments += ["--ui-test-menu-fixture"]
        defaultApp.launch()
        let defaultStatusItem = defaultApp.menuBars.statusItems["menu.statusItem"]
        let defaultStatusItemExists = await waitForExistence(
            of: defaultStatusItem,
            expected: true,
            timeout: 5
        )
        XCTAssertTrue(defaultStatusItemExists)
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
        let diagnosticStatusItemExists = await waitForExistence(
            of: diagnosticStatusItem,
            expected: true,
            timeout: 5
        )
        XCTAssertTrue(diagnosticStatusItemExists)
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

    @MainActor
    private static func waitForExistence(
        of element: XCUIElement,
        expected: Bool,
        timeout: TimeInterval
    ) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            let exists = element.exists
            if expected, exists { return true }
            if !expected, exists { return false }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return element.exists == expected
    }
}
