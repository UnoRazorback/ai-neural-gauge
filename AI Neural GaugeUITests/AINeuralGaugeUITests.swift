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
        app.launchArguments += ["--ui-test-menu-fixture", "--ui-test-open-dashboard"]
        app.launch()

        let statusItem = app.menuBars.statusItems["menu.statusItem"]
        XCTAssertTrue(statusItem.waitForExistence(timeout: 5))
        XCTAssertTrue(
            app.descendants(matching: .any).matching(identifier: "dashboard.healthSummary").firstMatch
                .waitForExistence(timeout: 10)
        )
        app.typeKey(",", modifierFlags: .command)

        let generalTab = app.buttons["General"]
        XCTAssertTrue(generalTab.waitForExistence(timeout: 10))
        generalTab.click()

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

    func testDashboardOperatorConsoleHierarchyAndDisclosures() async {
        await Self.assertDashboardOperatorConsoleHierarchyAndDisclosures()
    }

    func testDashboardTruthfulActivityScenarios() async {
        await Self.assertDashboardTruthfulActivityScenarios()
    }

    @MainActor
    private static func assertDashboardOperatorConsoleHierarchyAndDisclosures() {
        let app = makeApplication(settingsSuiteName: freshSettingsSuiteName())
        app.launchArguments += ["--ui-test-dashboard-fixture", "--ui-test-open-dashboard"]
        app.launch()

        let identifiers = [
            "dashboard.systemHealth", "dashboard.activeWorkload", "dashboard.allocation",
            "dashboard.recentActivity", "dashboard.disclosure.appMemory",
            "dashboard.disclosure.inactiveBackends", "dashboard.disclosure.hardware",
            "dashboard.advancedDiagnostics"
        ]
        for identifier in identifiers {
            XCTAssertTrue(
                app.descendants(matching: .any).matching(identifier: identifier).firstMatch
                    .waitForExistence(timeout: 5),
                "Missing operator console section: \(identifier)"
            )
        }
        let tree = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier IN %@", ["dashboard.activeWorkload", "dashboard.recentActivity"]))
            .allElementsBoundByIndex.map(\.identifier)
        guard let activeIndex = tree.firstIndex(of: "dashboard.activeWorkload"),
              let recentIndex = tree.firstIndex(of: "dashboard.recentActivity") else {
            XCTFail("The accessibility tree must contain both the active workload and recent activity.")
            return
        }
        XCTAssertLessThan(activeIndex, recentIndex)
        let cpu = app.descendants(matching: .any).matching(identifier: "dashboard.metric.AI CPU").firstMatch
        XCTAssertTrue(accessibilityText(of: cpu).contains("AI CPU, whole Mac"))

        let inactive = app.descendants(matching: .any)
            .matching(identifier: "dashboard.disclosure.inactiveBackends").firstMatch
        let details = app.staticTexts.matching(
            NSPredicate(format: "value == %@", "No inactive backend observations.")
        ).firstMatch
        XCTAssertEqual(inactive.value as? Int, 0, "Inactive backends must initially be collapsed.")
        XCTAssertFalse(details.exists)
        expandDisclosure(inactive)
        XCTAssertTrue(waitForValue(1, of: inactive, timeout: 5))
        XCTAssertTrue(details.waitForExistence(timeout: 5))
        XCTAssertFalse(details.frame.isEmpty)
        XCTAssertTrue(app.windows["dashboard"].frame.contains(details.frame), "Expanded details must be visible in the dashboard.")
    }

    @MainActor
    private static func assertDashboardTruthfulActivityScenarios() {
        let activeLocal = makeApplication(settingsSuiteName: freshSettingsSuiteName())
        activeLocal.launchArguments += [
            "--ui-test-dashboard-scenario", "active-local",
            "--ui-test-open-dashboard"
        ]
        activeLocal.launch()

        let activeSection = activeLocal.descendants(matching: .any)
            .matching(identifier: "dashboard.activeWorkload")
            .firstMatch
        XCTAssertTrue(activeSection.waitForExistence(timeout: 10))
        guard let activeWorkload = activeLocal.descendants(matching: .any)
            .allElementsBoundByIndex.first(where: { $0.identifier == "dashboard.workloadSummary" }) else {
            XCTFail("Missing active workload summary.")
            return
        }
        let activeText = accessibilityText(of: activeWorkload)
        XCTAssertTrue(activeText.contains("Generating"))
        XCTAssertTrue(activeText.contains("Summarizing"))
        XCTAssertTrue(activeText.contains("On device"))
        XCTAssertTrue(activeText.contains("Reported by a participating app"))
        XCTAssertTrue(activeText.contains("Model unavailable"))
        XCTAssertFalse(activeText.contains("Backend-reported model"))
        assertDashboardAccessibilityContentDoesNotContainPrivateRuntime(
            activeLocal,
            summaries: [activeWorkload]
        )
        activeLocal.terminate()

        let loadedIdle = makeApplication(settingsSuiteName: freshSettingsSuiteName())
        loadedIdle.launchArguments += [
            "--ui-test-dashboard-scenario", "loaded-idle",
            "--ui-test-open-dashboard"
        ]
        loadedIdle.launch()

        let loadedSection = loadedIdle.descendants(matching: .any)
            .matching(identifier: "dashboard.activeWorkload")
            .firstMatch
        XCTAssertTrue(loadedSection.waitForExistence(timeout: 10))
        guard let loadedWorkload = loadedIdle.descendants(matching: .any)
            .allElementsBoundByIndex.first(where: { $0.identifier == "dashboard.backend.llama.cpp" }) else {
            XCTFail("Missing loaded backend summary.")
            return
        }
        let loadedText = accessibilityText(of: loadedWorkload)
        XCTAssertTrue(loadedText.contains("Loaded / idle"))
        XCTAssertFalse(loadedText.contains("Generating"))
        assertDashboardAccessibilityContentDoesNotContainPrivateRuntime(
            loadedIdle,
            summaries: [loadedWorkload]
        )
        loadedIdle.terminate()

        let unavailable = makeApplication(settingsSuiteName: freshSettingsSuiteName())
        unavailable.launchArguments += [
            "--ui-test-dashboard-scenario", "unavailable",
            "--ui-test-open-dashboard"
        ]
        unavailable.launch()

        let unavailableSection = unavailable.descendants(matching: .any)
            .matching(identifier: "dashboard.activeWorkload")
            .firstMatch
        XCTAssertTrue(unavailableSection.waitForExistence(timeout: 10))
        guard let unavailableWorkload = unavailable.descendants(matching: .any)
            .allElementsBoundByIndex.first(where: { $0.identifier == "dashboard.workloadSummary" }) else {
            XCTFail("Missing unavailable workload summary.")
            return
        }
        let unavailableText = accessibilityText(of: unavailableWorkload)
        XCTAssertTrue(unavailableText.contains("Unavailable"))
        XCTAssertFalse(unavailableText.contains("0"))
        XCTAssertFalse(unavailableText.contains("Idle"))
        XCTAssertFalse(unavailableText.contains("No AI use"))
        assertDashboardAccessibilityContentDoesNotContainPrivateRuntime(
            unavailable,
            summaries: [unavailableWorkload]
        )

        unavailable.terminate()

        let completed = makeApplication(settingsSuiteName: freshSettingsSuiteName())
        completed.launchArguments += [
            "--ui-test-dashboard-scenario", "active-local",
            "--ui-test-open-dashboard"
        ]
        completed.launch()

        XCTAssertTrue(
            completed.staticTexts
                .matching(NSPredicate(format: "value CONTAINS %@", "Completed"))
                .firstMatch
                .waitForExistence(timeout: 10)
        )
        XCTAssertTrue(
            completed.staticTexts
                .matching(NSPredicate(format: "value CONTAINS %@", "Completion reports execution, not answer correctness."))
                .firstMatch
                .waitForExistence(timeout: 5)
        )
        assertDashboardAccessibilityContentDoesNotContainPrivateRuntime(completed, summaries: [])
    }

    func testLocalAIActivityProvenanceAndEmptyStates() async {
        await Self.assertLocalAIActivityProvenanceAndEmptyStates()
    }

    @MainActor
    private static func assertLocalAIActivityProvenanceAndEmptyStates() {
        let populatedApp = makeApplication(settingsSuiteName: freshSettingsSuiteName())
        populatedApp.launchArguments += [
            "--ui-test-dashboard-fixture",
            "--ui-test-open-dashboard",
            "--ui-test-local-ai-activity-fixture",
            "--ui-test-local-ai-activity-state", "populated"
        ]
        populatedApp.launch()

        XCTAssertTrue(
            populatedApp.descendants(matching: .any)
                .matching(identifier: "diagnostics.localAIActivitySource")
                .firstMatch
                .waitForExistence(timeout: 5)
        )

        let activeText = "Apple Foundation Models, LocalOCR Studio, Summarizing, On device, Active, App reported"
        let recentText = "Apple Foundation Models, LocalOCR MCP, Extracting, On device, Completed 12 minutes ago, App reported"
        let dashboardLocalAIActivity = populatedApp.descendants(matching: .any)
            .matching(identifier: "dashboard.localAIActivity")
            .firstMatch
        XCTAssertTrue(dashboardLocalAIActivity.waitForExistence(timeout: 5))
        XCTAssertTrue(
            populatedApp.descendants(matching: .any)
                .matching(NSPredicate(format: "value == %@", activeText))
                .firstMatch
                .waitForExistence(timeout: 5)
        )
        XCTAssertTrue(
            populatedApp.descendants(matching: .any)
                .matching(NSPredicate(format: "value == %@", recentText))
                .firstMatch
                .waitForExistence(timeout: 5)
        )
        XCTAssertTrue(populatedApp.staticTexts["Neural Engine utilization is unavailable"].waitForExistence(timeout: 5))

        let statusItem = populatedApp.menuBars.statusItems["menu.statusItem"]
        XCTAssertTrue(statusItem.waitForExistence(timeout: 5))
        statusItem.click()
        let menuLocalAIActivity = populatedApp.descendants(matching: .any)
            .matching(identifier: "menu.localAIActivity")
            .firstMatch
        XCTAssertTrue(menuLocalAIActivity.waitForExistence(timeout: 5))
        XCTAssertTrue(
            populatedApp.descendants(matching: .any)
                .matching(NSPredicate(format: "value == %@", activeText))
                .firstMatch
                .waitForExistence(timeout: 5)
        )
        populatedApp.terminate()

        let states = [
            (argument: "notConfigured", text: "Activity source not configured"),
            (argument: "unavailable", text: "Activity sharing unavailable"),
            (argument: "disabled", text: "Activity sharing disabled"),
            (argument: "empty", text: "No recent app report")
        ]
        for state in states {
            let app = makeApplication(settingsSuiteName: freshSettingsSuiteName())
            app.launchArguments += [
                "--ui-test-dashboard-fixture",
                "--ui-test-open-dashboard",
                "--ui-test-local-ai-activity-fixture",
                "--ui-test-local-ai-activity-state", state.argument
            ]
            app.launch()

            let localAIActivity = app.descendants(matching: .any)
                .matching(identifier: "dashboard.localAIActivity")
                .firstMatch
            XCTAssertTrue(localAIActivity.waitForExistence(timeout: 10), "Missing fixture for \(state.argument)")
            XCTAssertTrue(
                app.descendants(matching: .any)
                    .matching(NSPredicate(format: "value == %@", state.text))
                    .firstMatch
                    .waitForExistence(timeout: 5),
                "Missing truthful state \(state.text) for \(state.argument)"
            )
            XCTAssertFalse(
                app.descendants(matching: .any)
                    .matching(NSPredicate(format: "value == %@", "Idle"))
                    .firstMatch.exists
            )
            XCTAssertFalse(
                app.descendants(matching: .any)
                    .matching(NSPredicate(format: "value == %@", "0"))
                    .firstMatch.exists
            )
            app.terminate()
        }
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

    func testAboutShowsVersionAndCopiesSafeDiagnostics() async {
        await Self.assertAboutShowsVersionAndCopiesSafeDiagnostics()
    }

    @MainActor
    private static func assertAboutShowsVersionAndCopiesSafeDiagnostics() {
        let app = makeApplication(settingsSuiteName: freshSettingsSuiteName())
        app.launchArguments += ["--ui-test-open-about"]
        app.launch()

        let version = app.descendants(matching: .any)
            .matching(identifier: "about.version")
            .firstMatch
        XCTAssertTrue(version.waitForExistence(timeout: 10))
        let versionText = accessibilityText(of: version)
        XCTAssertNotNil(
            versionText.range(of: #"^Version [0-9]+\.[0-9]+\.[0-9]+ \([0-9]+\)$"#, options: .regularExpression),
            "About version must expose the bundle-derived version and build. AX: \(accessibilityDescription(of: version))"
        )

        let copyButton = app.buttons["about.copyDiagnostics"]
        XCTAssertTrue(copyButton.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["about.diagnosticsPreview"].exists)
        copyButton.click()

        let preview = app.staticTexts["about.diagnosticsPreview"]
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        let report = accessibilityText(of: preview)
        let lines = report.components(separatedBy: "\n")
        let exactPrefixes = [
            "AI Neural Gauge: ",
            "macOS: ",
            "Mac model: ",
            "Architecture: ",
            "Menu-bar mode: ",
            "Compact metric: ",
            "Monitoring: ",
            "Process sample: ",
            "Notification authorization: ",
            "App notifications: ",
            "Ollama: ",
            "LM Studio: ",
            "Local AI Activity: "
        ]
        XCTAssertEqual(lines.count, 14, "Diagnostics preview must contain only the 14 allowlisted lines: \(report)")
        for (line, prefix) in zip(lines.dropLast(), exactPrefixes) {
            XCTAssertTrue(line.hasPrefix(prefix), "Expected diagnostics prefix \(prefix.debugDescription), got \(line.debugDescription)")
            XCTAssertGreaterThan(line.count, prefix.count, "Allowlisted diagnostics field must have a value: \(line)")
        }
        XCTAssertNotNil(
            lines[0].range(
                of: #"^AI Neural Gauge: [0-9]+\.[0-9]+\.[0-9]+ \([0-9]+\)$"#,
                options: .regularExpression
            ),
            "Diagnostics version/build must be runtime bundle-derived semantic metadata: \(lines[0])"
        )
        XCTAssertEqual(lines[3], "Architecture: arm64")
        XCTAssertEqual(lines[13], "Review this text before sharing it.")
    }

    func testDeniedNotificationsOfferSystemSettingsRecoveryWithoutToggle() async {
        await Self.assertDeniedNotificationsOfferSystemSettingsRecoveryWithoutToggle()
    }

    @MainActor
    private static func assertDeniedNotificationsOfferSystemSettingsRecoveryWithoutToggle() {
        let app = makeApplication(settingsSuiteName: freshSettingsSuiteName())
        app.launchArguments += ["--ui-test-notification-status", "denied"]
        app.launch()
        openAlertSettings(in: app)

        XCTAssertTrue(app.staticTexts["Notifications are denied in System Settings."].waitForExistence(timeout: 5))
        XCTAssertFalse(app.switches["notifications.enable"].exists)
        XCTAssertFalse(app.buttons["notifications.test"].exists)

        let recovery = app.buttons["notifications.openSettings"]
        XCTAssertTrue(recovery.waitForExistence(timeout: 5))
        recovery.click()
        let result = app.staticTexts["notifications.actionResult"]
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertEqual(accessibilityText(of: result), "Notification Settings opening was handled by the UI test fixture.")
    }

    func testAuthorizedNotificationsExposePreferenceAndTestAction() async {
        await Self.assertAuthorizedNotificationsExposePreferenceAndTestAction()
    }

    @MainActor
    private static func assertAuthorizedNotificationsExposePreferenceAndTestAction() {
        let app = makeApplication(settingsSuiteName: freshSettingsSuiteName())
        app.launchArguments += ["--ui-test-notification-status", "authorized"]
        app.launch()
        openAlertSettings(in: app)

        XCTAssertTrue(app.staticTexts["Authorized"].waitForExistence(timeout: 5))
        let preference = app.switches["notifications.enable"]
        XCTAssertTrue(preference.waitForExistence(timeout: 5))
        XCTAssertEqual(preference.value as? Int, 0)
        XCTAssertFalse(app.buttons["notifications.test"].exists)

        preference.click()
        XCTAssertTrue(waitForValue(1, of: preference, timeout: 5))

        let testButton = app.buttons["notifications.test"]
        XCTAssertTrue(testButton.waitForExistence(timeout: 5))
        testButton.click()
        let result = app.staticTexts["notifications.actionResult"]
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertEqual(accessibilityText(of: result), "Test notification was handled by the UI test fixture.")
    }

    func testPresetConfirmationAppliesBalancedValues() async {
        await Self.assertPresetConfirmationAppliesBalancedValues()
    }

    @MainActor
    private static func assertPresetConfirmationAppliesBalancedValues() {
        let app = makeApplication(settingsSuiteName: freshSettingsSuiteName())
        app.launchArguments += ["--ui-test-notification-status", "authorized"]
        app.launch()
        openAlertSettings(in: app)

        assertBalancedAlertValues(in: app)
        choosePreset("Quiet", in: app)
        let cancel = app.sheets.firstMatch.buttons["Cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        cancel.click()
        assertBalancedAlertValues(in: app)

        choosePreset("Quiet", in: app)
        assertConfirmationText(
            "AI CPU: 90%\nAI memory: 7 GB\nAI CPU sustained for: 5 minutes\nAI memory sustained for: 5 minutes\nNotify for serious thermal state: On\nNotify for critical memory pressure: On\nCooldown: 30 minutes",
            in: app
        )
        let applyQuiet = app.sheets.firstMatch.buttons["Apply Quiet"]
        XCTAssertTrue(applyQuiet.waitForExistence(timeout: 5))
        applyQuiet.click()
        assertStepperValue(90, displayedText: "AI CPU threshold: 90%", identifier: "alerts.cpuThreshold", in: app)
        assertStepperValue(7, displayedText: "AI memory threshold: 7 GB", identifier: "alerts.memoryThreshold", in: app)
        XCTAssertEqual(app.popUpButtons["alerts.cpuDuration"].value as? String, "5 minutes")
        XCTAssertEqual(app.popUpButtons["alerts.memoryDuration"].value as? String, "5 minutes")
        XCTAssertEqual(app.popUpButtons["alerts.cooldown"].value as? String, "30 minutes")

        let reset = app.buttons["alerts.reset"]
        XCTAssertTrue(reset.waitForExistence(timeout: 5))
        reset.click()
        assertConfirmationText(
            "AI CPU: 80%\nAI memory: 4 GB\nAI CPU sustained for: 1 minute\nAI memory sustained for: 1 minute\nNotify for serious thermal state: On\nNotify for critical memory pressure: On\nCooldown: 15 minutes",
            in: app
        )
        let applyReset = app.sheets.firstMatch.buttons["Reset to Balanced"]
        XCTAssertTrue(applyReset.waitForExistence(timeout: 5))
        applyReset.click()
        assertBalancedAlertValues(in: app)
    }

    func testSetupShowsNeutralAbsentBackendAndRefreshActions() async {
        await Self.assertSetupShowsNeutralAbsentBackendAndRefreshActions()
    }

    @MainActor
    private static func assertSetupShowsNeutralAbsentBackendAndRefreshActions() {
        let app = makeApplication(settingsSuiteName: freshSettingsSuiteName())
        app.launchArguments += [
            "--ui-test-open-setup",
            "--ui-test-notification-status", "notDetermined"
        ]
        app.launch()

        let rowIdentifiers = [
            "setup.core",
            "setup.backend.Ollama",
            "setup.backend.LM Studio",
            "setup.notifications",
            "setup.launchAtLogin"
        ]
        for identifier in rowIdentifiers {
            XCTAssertTrue(
                app.descendants(matching: .any).matching(identifier: identifier).firstMatch
                    .waitForExistence(timeout: 10),
                "Missing setup row \(identifier)"
            )
        }
        XCTAssertEqual(
            app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'setup.'")).allElementsBoundByIndex
                .filter { rowIdentifiers.contains($0.identifier) }.count,
            5
        )

        let ollama = app.descendants(matching: .any).matching(identifier: "setup.backend.Ollama").firstMatch
        let lmStudio = app.descendants(matching: .any).matching(identifier: "setup.backend.LM Studio").firstMatch
        XCTAssertEqual(
            ollama.label,
            "Ollama, Not detected. Ollama is not running. Core monitoring still works. Reported by the local AI backend"
        )
        XCTAssertEqual(
            lmStudio.label,
            "LM Studio, Not detected. LM Studio is not running. Core monitoring still works. Reported by the local AI backend"
        )

        let refresh = app.buttons["setup.refreshAll"]
        XCTAssertTrue(refresh.waitForExistence(timeout: 5))
        refresh.click()
        let core = app.descendants(matching: .any).matching(identifier: "setup.core").firstMatch
        XCTAssertTrue(
            waitForLabel(
                "Core monitoring, Available. Core monitoring has a current local macOS sample. Sampled locally from macOS",
                of: core,
                timeout: 5
            )
        )

        let ollamaTest = app.buttons["setup.test.Ollama"]
        XCTAssertTrue(ollamaTest.waitForExistence(timeout: 5))
        ollamaTest.click()
        XCTAssertTrue(
            waitForLabel(
                "Ollama, Idle. Ollama is available and reports no active work. Reported by the local AI backend",
                of: ollama,
                timeout: 5
            )
        )

        let lmStudioTest = app.buttons["setup.test.LM Studio"]
        XCTAssertTrue(lmStudioTest.waitForExistence(timeout: 5))
        lmStudioTest.click()
        XCTAssertTrue(
            waitForLabel(
                "LM Studio, Idle. LM Studio is available and reports no active work. Reported by the local AI backend",
                of: lmStudio,
                timeout: 5
            )
        )

        let help = app.buttons["setup.help.Ollama"]
        XCTAssertTrue(help.waitForExistence(timeout: 5))
        help.click()
        XCTAssertTrue(
            waitForStaticTextValue(
                "Ollama: Start Ollama, then confirm its local service is available on 127.0.0.1. AI Neural Gauge never searches the network.",
                in: app,
                timeout: 5
            )
        )
    }

    @MainActor
    private static func assertAdjustSettingsAndMuteActionsAreWired() {
        let adjustApp = makeApplication(settingsSuiteName: freshSettingsSuiteName())
        adjustApp.launchArguments += ["--ui-test-alert-fixture"]
        adjustApp.launch()

        let adjustButton = adjustApp.buttons["alert.adjustSettings"]
        XCTAssertTrue(adjustButton.waitForExistence(timeout: 5))
        adjustButton.click()

        let alertsTab = adjustApp.buttons["Alerts"]
        XCTAssertTrue(alertsTab.waitForExistence(timeout: 10))
        alertsTab.click()
        XCTAssertTrue(
            adjustApp.descendants(matching: .any)
                .matching(identifier: "settings.alerts")
                .firstMatch
                .waitForExistence(timeout: 10)
        )
        adjustApp.terminate()

        let muteApp = makeApplication(settingsSuiteName: freshSettingsSuiteName())
        muteApp.launchArguments += ["--ui-test-alert-fixture"]
        muteApp.launch()

        let muteButton = muteApp.buttons["alert.muteOneHour"]
        XCTAssertTrue(muteButton.waitForExistence(timeout: 5))
        muteButton.click()
        XCTAssertFalse(muteButton.waitForExistence(timeout: 1))

        openAlertSettings(in: muteApp)
        let suppressions = muteApp.descendants(matching: .any)
            .matching(identifier: "settings.alertSuppressions")
            .firstMatch
        XCTAssertTrue(suppressions.waitForExistence(timeout: 10))
        XCTAssertTrue(muteApp.staticTexts["Memory pressure"].waitForExistence(timeout: 5))
    }

    @MainActor
    private static func openAlertSettings(in app: XCUIApplication) {
        app.typeKey(",", modifierFlags: .command)
        let alertsTab = app.buttons["Alerts"]
        XCTAssertTrue(alertsTab.waitForExistence(timeout: 10))
        alertsTab.click()
        XCTAssertTrue(
            app.descendants(matching: .any).matching(identifier: "settings.alerts").firstMatch
                .waitForExistence(timeout: 5)
        )
    }

    @MainActor
    private static func choosePreset(_ title: String, in app: XCUIApplication) {
        let preset = app.popUpButtons["alerts.preset"]
        XCTAssertTrue(preset.waitForExistence(timeout: 5))
        preset.click()
        let choice = app.menuItems[title]
        XCTAssertTrue(choice.waitForExistence(timeout: 5))
        choice.click()
    }

    @MainActor
    private static func assertBalancedAlertValues(in app: XCUIApplication) {
        assertStepperValue(80, displayedText: "AI CPU threshold: 80%", identifier: "alerts.cpuThreshold", in: app)
        assertStepperValue(4, displayedText: "AI memory threshold: 4 GB", identifier: "alerts.memoryThreshold", in: app)
        XCTAssertEqual(app.popUpButtons["alerts.cpuDuration"].value as? String, "1 minute")
        XCTAssertEqual(app.popUpButtons["alerts.memoryDuration"].value as? String, "1 minute")
        XCTAssertEqual(app.popUpButtons["alerts.cooldown"].value as? String, "15 minutes")
        XCTAssertEqual(app.switches["alerts.seriousThermal"].value as? Int, 1)
        XCTAssertEqual(app.switches["alerts.criticalMemoryPressure"].value as? Int, 1)
    }

    @MainActor
    private static func assertStepperValue(
        _ expectedValue: Int,
        displayedText: String,
        identifier: String,
        in app: XCUIApplication
    ) {
        let stepper = app.steppers[identifier]
        XCTAssertTrue(stepper.waitForExistence(timeout: 5))
        XCTAssertEqual(stepper.value as? Int, expectedValue)
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "value == %@", displayedText)).firstMatch
                .waitForExistence(timeout: 5)
        )
    }

    @MainActor
    private static func assertConfirmationText(_ expected: String, in app: XCUIApplication) {
        let firstLine = expected.components(separatedBy: "\n")[0]
        let message = app.staticTexts.matching(
            NSPredicate(format: "value CONTAINS %@", firstLine)
        ).firstMatch
        XCTAssertTrue(message.waitForExistence(timeout: 5))
        XCTAssertEqual(message.value as? String, expected)
    }

    @MainActor
    private static func expandDisclosure(_ disclosure: XCUIElement) {
        XCTAssertTrue(disclosure.waitForExistence(timeout: 5))
        // Native macOS AX includes the row's leading indentation in the disclosure frame.
        disclosure.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5))
            .withOffset(CGVector(dx: 25, dy: 0)).click()
    }

    @MainActor
    private static func accessibilityText(of element: XCUIElement) -> String {
        if let value = element.value as? String, !value.isEmpty { return value }
        if !element.label.isEmpty { return element.label }
        return element.title
    }

    @MainActor
    private static func assertDashboardAccessibilityContentDoesNotContainPrivateRuntime(
        _ app: XCUIApplication,
        summaries: [XCUIElement]
    ) {
        let forbiddenRuntime = "SystemLanguageModel.default"
        let renderedText = app.windows["dashboard"].staticTexts.allElementsBoundByIndex
            .map(accessibilityText(of:))
        let content = (summaries.map(accessibilityText(of:)) + renderedText).joined(separator: "\n")
        XCTAssertFalse(content.contains(forbiddenRuntime))
    }

    @MainActor
    private static func accessibilityDescription(of element: XCUIElement) -> String {
        "title=\(element.title.debugDescription), label=\(element.label.debugDescription), value=\(String(describing: element.value))"
    }

    @MainActor
    private static func waitForValue(_ value: Int, of element: XCUIElement, timeout: TimeInterval) -> Bool {
        XCTWaiter.wait(
            for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %d", value), object: element)],
            timeout: timeout
        ) == .completed
    }

    @MainActor
    private static func waitForStaticTextValue(
        _ value: String,
        in app: XCUIApplication,
        timeout: TimeInterval
    ) -> Bool {
        app.staticTexts.matching(NSPredicate(format: "value == %@", value)).firstMatch
            .waitForExistence(timeout: timeout)
    }

    @MainActor
    private static func waitForLabel(_ label: String, of element: XCUIElement, timeout: TimeInterval) -> Bool {
        XCTWaiter.wait(
            for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", label), object: element)],
            timeout: timeout
        ) == .completed
    }

    @MainActor
    private static func waitForText(_ text: String, inValueOf element: XCUIElement, timeout: TimeInterval) -> Bool {
        XCTWaiter.wait(
            for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "value CONTAINS %@", text), object: element)],
            timeout: timeout
        ) == .completed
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
