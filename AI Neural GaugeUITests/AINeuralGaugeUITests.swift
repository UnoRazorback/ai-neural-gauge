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

    func testSettingsWireMinimalAndCompactCPUAndMemoryChoices() async {
        await Self.assertSettingsWireMinimalAndCompactCPUAndMemoryChoices()
    }

    @MainActor
    private static func assertSettingsWireMinimalAndCompactCPUAndMemoryChoices() {
        let app = makeApplication(settingsSuiteName: freshSettingsSuiteName())
        app.launchArguments += ["--ui-test-menu-fixture"]
        app.launch()

        let statusItem = app.menuBars.statusItems["menu.statusItem"]
        XCTAssertTrue(statusItem.waitForExistence(timeout: 5))
        statusItem.click()

        let settingsButton = app.buttons["menu.settings"]
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 5))
        settingsButton.click()

        XCTAssertTrue(
            app.descendants(matching: .any)
                .matching(identifier: "settings.general")
                .firstMatch
                .waitForExistence(timeout: 10)
        )

        let detailPicker = app.popUpButtons["settings.menuBarDisplayMode"]
        XCTAssertTrue(detailPicker.waitForExistence(timeout: 5))
        detailPicker.click()
        app.menuItems["Minimal"].click()
        XCTAssertTrue(statusItem.title.contains("menu-bar mode Minimal"))
        XCTAssertTrue(statusItem.title.contains("rendered text none"))

        detailPicker.click()
        app.menuItems["Compact"].click()
        let metricPicker = app.popUpButtons["settings.compactMetric"]
        XCTAssertTrue(metricPicker.waitForExistence(timeout: 5))

        metricPicker.click()
        app.menuItems["AI CPU"].click()
        XCTAssertTrue(statusItem.title.contains("menu-bar mode Compact"))
        XCTAssertTrue(statusItem.title.contains("selected value 18%"))

        metricPicker.click()
        app.menuItems["AI memory"].click()
        XCTAssertTrue(statusItem.title.contains("selected value 3.2 GB"))
    }

    func testDashboardExposesAccessibleProvenanceAndBackendState() async {
        await Self.assertDashboardExposesAccessibleProvenanceAndBackendState()
    }

    @MainActor
    private static func assertDashboardExposesAccessibleProvenanceAndBackendState() {
        let app = makeApplication(settingsSuiteName: freshSettingsSuiteName())
        app.launchArguments += [
            "--ui-test-dashboard-fixture",
            "--ui-test-open-dashboard"
        ]
        app.launch()

        let provenance = app.descendants(matching: .any)
            .matching(identifier: "dashboard.metric.AI CPU")
            .firstMatch
        XCTAssertTrue(provenance.waitForExistence(timeout: 10))
        XCTAssertTrue(
            (provenance.value as? String)?.contains("Sampled locally from macOS") == true,
            "Metric AX attributes: title=\(provenance.title.debugDescription), label=\(provenance.label.debugDescription), value=\(String(describing: provenance.value))"
        )

        let backend = app.descendants(matching: .any)
            .matching(identifier: "dashboard.backend.Ollama")
            .firstMatch
        XCTAssertTrue(backend.waitForExistence(timeout: 10))
        let backendAccessibilityValue = backend.value as? String
        XCTAssertTrue(
            backendAccessibilityValue?.contains("Loaded") == true,
            "Backend AX attributes: title=\(backend.title.debugDescription), label=\(backend.label.debugDescription), value=\(String(describing: backend.value))"
        )
        XCTAssertTrue(
            backendAccessibilityValue?.contains("Reported by the local AI backend") == true,
            "Backend AX attributes: title=\(backend.title.debugDescription), label=\(backend.label.debugDescription), value=\(String(describing: backend.value))"
        )
    }

    func testAdjustSettingsAndMuteActionsAreWired() async {
        await Self.assertAdjustSettingsAndMuteActionsAreWired()
    }

    @MainActor
    private static func assertAdjustSettingsAndMuteActionsAreWired() {
        let adjustApp = makeApplication(settingsSuiteName: freshSettingsSuiteName())
        adjustApp.launchArguments += ["--ui-test-alert-fixture"]
        adjustApp.launch()

        let adjustStatusItem = adjustApp.menuBars.statusItems["menu.statusItem"]
        XCTAssertTrue(adjustStatusItem.waitForExistence(timeout: 5))
        adjustStatusItem.click()
        let adjustButton = adjustApp.buttons["alert.adjustSettings"]
        XCTAssertTrue(adjustButton.waitForExistence(timeout: 5))
        adjustButton.click()
        XCTAssertTrue(
            adjustApp.descendants(matching: .any)
                .matching(identifier: "settings.general")
                .firstMatch
                .waitForExistence(timeout: 10)
        )
        adjustApp.terminate()

        let muteApp = makeApplication(settingsSuiteName: freshSettingsSuiteName())
        muteApp.launchArguments += ["--ui-test-alert-fixture"]
        muteApp.launch()

        let muteStatusItem = muteApp.menuBars.statusItems["menu.statusItem"]
        XCTAssertTrue(muteStatusItem.waitForExistence(timeout: 5))
        muteStatusItem.click()
        let muteButton = muteApp.buttons["alert.muteOneHour"]
        XCTAssertTrue(muteButton.waitForExistence(timeout: 5))
        muteButton.click()
        XCTAssertFalse(muteButton.waitForExistence(timeout: 1))

        if !muteApp.buttons["menu.settings"].exists {
            muteStatusItem.click()
        }
        let settingsButton = muteApp.buttons["menu.settings"]
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 5))
        settingsButton.click()
        let suppressions = muteApp.descendants(matching: .any)
            .matching(identifier: "settings.alertSuppressions")
            .firstMatch
        XCTAssertTrue(suppressions.waitForExistence(timeout: 10))
        XCTAssertTrue(muteApp.staticTexts["Memory pressure"].waitForExistence(timeout: 5))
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
