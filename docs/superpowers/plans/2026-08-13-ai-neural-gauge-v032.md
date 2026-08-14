# AI Neural Gauge v0.3.2 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Ship AI Neural Gauge v0.3.2 with truthful About/version information, recoverable notification permissions, privacy-safe diagnostics, alert presets, Setup & Diagnostics, backend troubleshooting, stronger empty states, and signed accessibility acceptance.

**Architecture:** Add small support models for bundle metadata, diagnostics, notification authorization, presets, and setup status; keep AppModel as the coordination boundary; and build reusable About, Settings, and Setup views over those models. Preserve the existing loopback-only monitoring pipeline and inject deterministic service fixtures for unit and signed UI tests instead of automating real system permission dialogs.

**Tech Stack:** Swift 6, SwiftUI, AppKit, UserNotifications, Combine, XCTest/XCUI, Xcode 27 beta 4, shell release tooling, Developer ID signing and Apple notarization.

**Spec:** `docs/superpowers/specs/2026-08-13-ai-neural-gauge-v032-design.md`

## Global Constraints

- Target marketing version `0.3.2`, build `5`, artifact `0.3.2-beta.1`.
- Apple silicon only; minimum macOS 13.0; preserve `LSUIElement` silent menu-bar launch.
- Do not open onboarding, Settings, About, Setup, or the dashboard automatically.
- Do not add background update checks, analytics, telemetry, crash upload, or non-loopback discovery.
- Backend requests remain numeric-loopback-only, proxy/PAC-disabled, short-timeout, response-capped, redirect-rejecting, and coalesced.
- Diagnostics exclude prompts, completions, filenames, browser titles/URLs, process arguments, credentials, raw logs, raw response bodies, filesystem paths, and model names.
- Treat missing values as unavailable, never numeric zero.
- A loaded model is not proof of active inference.
- The system notification authorization and app delivery preference remain distinct.
- Use `/Users/scott/Downloads/Xcode-beta.app/Contents/Developer` for required test and archive evidence unless Scott explicitly selects another toolchain.
- Do not build a distributable package until the complete signed unit and UI scheme is green.

---

## File and Responsibility Map

### New production files

- `AI Neural Gauge/Support/AppMetadata.swift` — injectable bundle and system identity values used by About and diagnostics.
- `AI Neural Gauge/Support/DiagnosticsReport.swift` — strict allowlist serializer for copyable diagnostics.
- `AI Neural Gauge/Alerts/AlertPreset.swift` — deterministic preset calculations and matching.
- `AI Neural Gauge/Diagnostics/SetupDiagnostics.swift` — normalized core/backend/setup status models and safe wording.
- `AI Neural Gauge/Diagnostics/BackendConnectionController.swift` — per-backend coalesced explicit connection tests.
- `AI Neural Gauge/Diagnostics/SetupDiagnosticsView.swift` — on-demand setup and troubleshooting interface.
- `AI Neural Gauge/Support/AboutView.swift` — product identity, links, version/build, and Copy Diagnostics.
- `AI Neural Gauge/Settings/GeneralSettingsView.swift` — menu-bar and launch-at-login controls.
- `AI Neural Gauge/Settings/MonitoringSettingsView.swift` — cadence and setup summary.
- `AI Neural Gauge/Settings/AlertSettingsView.swift` — authorization recovery, test delivery, presets, thresholds, and mutes.
- `AI Neural Gauge/Settings/AboutSettingsView.swift` — reusable About content in Settings.

### Existing production files modified

- `AI Neural Gauge/App/AINeuralGaugeApp.swift` — inject UI fixtures, add About/Setup windows, observe app activation, preserve silent launch.
- `AI Neural Gauge/App/AppModel.swift` — coordinate effective notification delivery, setup refresh, presets, and safe diagnostics.
- `AI Neural Gauge/Alerts/NotificationController.swift` — authorization state machine, test delivery, recovery errors.
- `AI Neural Gauge/Settings/AppSettings.swift` — app delivery preference and atomic preset application.
- `AI Neural Gauge/Settings/SettingsView.swift` — four-section Settings shell.
- `AI Neural Gauge/MenuBar/MenuBarContentView.swift` — About and Setup actions.
- `AI Neural Gauge/Permissions/PermissionSettingsLink.swift` — Notifications Settings deep link plus fallback.
- `AI Neural Gauge/Monitoring/MonitoringService.swift` — expose safe setup state and retain forced-refresh coalescing.
- `AI Neural Gauge/Monitoring/Models.swift` — safe backend diagnostic categories without raw failure text.
- `AI Neural Gauge/Dashboard/AdvancedDiagnosticsView.swift` and `DashboardView.swift` — consistent empty/unavailable wording.
- `AI Neural Gauge.xcodeproj/project.pbxproj` — add new sources/tests and set version/build.

### New tests

- `AI Neural GaugeTests/AppMetadataTests.swift`
- `AI Neural GaugeTests/DiagnosticsReportTests.swift`
- `AI Neural GaugeTests/AlertPresetTests.swift`
- `AI Neural GaugeTests/SetupDiagnosticsTests.swift`
- `AI Neural GaugeTests/BackendConnectionControllerTests.swift`

### Existing tests modified

- `AI Neural GaugeTests/NotificationControllerTests.swift`
- `AI Neural GaugeTests/AppSettingsTests.swift`
- `AI Neural GaugeTests/AppShellTests.swift`
- `AI Neural GaugeTests/MonitoringServiceTests.swift`
- `AI Neural GaugeTests/SourceAvailabilityTests.swift`
- `AI Neural GaugeUITests/AINeuralGaugeUITests.swift`
- release shell tests and documentation listed in Task 8.

---

### Task 1: Runtime Metadata and Privacy-Safe Diagnostics

**Files:**
- Create: `AI Neural Gauge/Support/AppMetadata.swift`
- Create: `AI Neural Gauge/Support/DiagnosticsReport.swift`
- Create: `AI Neural GaugeTests/AppMetadataTests.swift`
- Create: `AI Neural GaugeTests/DiagnosticsReportTests.swift`
- Modify: `AI Neural Gauge.xcodeproj/project.pbxproj`

**Interfaces:**
- Produces: `AppMetadata`, `AppMetadataProviding`, `SystemAppMetadataProvider`, `DiagnosticsContext`, and `DiagnosticsReport.render(context:) -> String`.
- Consumes: `MenuBarDisplayMode`, `MenuBarMetric`, `LocalBackendKind`, and normalized safe backend categories from existing models.

- [ ] **Step 1: Add failing metadata tests**

```swift
func testMetadataFormatsInstalledVersionAndBuild() {
    let metadata = AppMetadata(
        version: "0.3.2", build: "5", macOSVersion: "27.0",
        macOSBuild: "26A000", modelIdentifier: "Mac17,3", architecture: "arm64"
    )
    XCTAssertEqual(metadata.versionDisplay, "Version 0.3.2 (5)")
}

func testMissingBundleMetadataIsUnavailable() {
    let provider = SystemAppMetadataProvider(
        infoDictionary: [:], processInfo: .processInfo,
        modelIdentifier: { "Mac17,3" }, architecture: { "arm64" }
    )
    XCTAssertEqual(provider.metadata.versionDisplay, "Version unavailable")
}
```

- [ ] **Step 2: Add failing diagnostics allowlist tests**

```swift
func testDiagnosticsContainOnlyApprovedFields() {
    let report = DiagnosticsReport.render(context: .fixture)
    XCTAssertTrue(report.contains("AI Neural Gauge: 0.3.2 (5)"))
    XCTAssertTrue(report.contains("Notification authorization: blocked"))
    XCTAssertFalse(report.contains("qwen-secret-model"))
    XCTAssertFalse(report.contains("/Users/scott"))
    XCTAssertFalse(report.contains("https://"))
    XCTAssertTrue(report.hasSuffix("Review this text before sharing it."))
}
```

- [ ] **Step 3: Run the focused tests and verify RED**

Run:

```bash
DEVELOPER_DIR=/Users/scott/Downloads/Xcode-beta.app/Contents/Developer \
xcodebuild test -project "AI Neural Gauge.xcodeproj" -scheme "AI Neural Gauge" \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ai-neural-gauge-v032-task1-red \
  -only-testing:'AI Neural GaugeTests/AppMetadataTests' \
  -only-testing:'AI Neural GaugeTests/DiagnosticsReportTests'
```

Expected: compile failure because the metadata and diagnostics types do not exist.

- [ ] **Step 4: Implement the metadata interfaces**

```swift
struct AppMetadata: Equatable, Sendable {
    let version: String?
    let build: String?
    let macOSVersion: String
    let macOSBuild: String
    let modelIdentifier: String
    let architecture: String

    var versionDisplay: String {
        guard let version, let build else { return "Version unavailable" }
        return "Version \(version) (\(build))"
    }
}

protocol AppMetadataProviding: Sendable {
    var metadata: AppMetadata { get }
}
```

`SystemAppMetadataProvider` reads `CFBundleShortVersionString` and `CFBundleVersion` from the injected dictionary, reads macOS version/build from `ProcessInfo`, and uses injected closures for model identifier and architecture so tests never shell out.

- [ ] **Step 5: Implement the allowlist diagnostics serializer**

```swift
struct DiagnosticsContext: Equatable, Sendable {
    let metadata: AppMetadata
    let displayMode: MenuBarDisplayMode
    let compactMetric: MenuBarMetric
    let monitoringState: String
    let processSampleState: String
    let notificationAuthorization: String
    let notificationPreferenceEnabled: Bool
    let backendStates: [LocalBackendKind: String]
}

enum DiagnosticsReport {
    static func render(context: DiagnosticsContext) -> String {
        [
            "AI Neural Gauge: \(context.metadata.version ?? "unavailable") (\(context.metadata.build ?? "unavailable"))",
            "macOS: \(context.metadata.macOSVersion) (\(context.metadata.macOSBuild))",
            "Mac model: \(context.metadata.modelIdentifier)",
            "Architecture: \(context.metadata.architecture)",
            "Menu-bar mode: \(context.displayMode.title)",
            "Compact metric: \(context.compactMetric.title)",
            "Monitoring: \(context.monitoringState)",
            "Process sample: \(context.processSampleState)",
            "Notification authorization: \(context.notificationAuthorization)",
            "App notifications: \(context.notificationPreferenceEnabled ? "enabled" : "disabled")",
            "Ollama: \(context.backendStates[.ollama] ?? "unavailable")",
            "LM Studio: \(context.backendStates[.lmStudio] ?? "unavailable")",
            "Review this text before sharing it."
        ].joined(separator: "\n")
    }
}
```

- [ ] **Step 6: Add files to the app/test targets and run GREEN**

Update `project.pbxproj` with file references, Support groups, test-group entries, and Sources build-phase entries. Run the Task 1 focused command with derived data `/tmp/ai-neural-gauge-v032-task1-green`.

Expected: both test classes pass with zero failures.

- [ ] **Step 7: Commit Task 1**

```bash
git add "AI Neural Gauge/Support" "AI Neural GaugeTests/AppMetadataTests.swift" \
  "AI Neural GaugeTests/DiagnosticsReportTests.swift" "AI Neural Gauge.xcodeproj/project.pbxproj"
git commit -m "feat: add privacy-safe app diagnostics"
```

---

### Task 2: Notification Authorization Recovery and Test Delivery

**Files:**
- Modify: `AI Neural Gauge/Alerts/NotificationController.swift`
- Modify: `AI Neural Gauge/App/AppModel.swift`
- Modify: `AI Neural Gauge/Permissions/PermissionSettingsLink.swift`
- Modify: `AI Neural GaugeTests/NotificationControllerTests.swift`
- Modify: `AI Neural GaugeTests/AppShellTests.swift`

**Interfaces:**
- Produces: `NotificationAuthorizationPresentation`, `NotificationController.isSystemAuthorized`, `requestAuthorization()`, `sendTestNotification()`, and `AppModel.effectiveNotificationDelivery`.
- Produces: `PermissionSettingsLink.openNotifications() -> Bool` with `openSystemSettings()` fallback.
- Consumes: persisted `AppSettings.notificationsEnabled` as app intent, not system authorization.

- [ ] **Step 1: Expand the test service before production changes**

```swift
@MainActor
private final class TestNotificationService: NotificationServicing {
    var status: UNAuthorizationStatus
    var requestResult: Bool
    var requestError: Error?
    var sendError: Error?
    private(set) var authorizationRequestCount = 0
    private(set) var sentAlerts: [GaugeAlert] = []
    private(set) var testNotificationCount = 0

    func sendTestNotification() async throws {
        if let sendError { throw sendError }
        testNotificationCount += 1
    }
}
```

- [ ] **Step 2: Add RED tests for not-requested, blocked, authorized, and test isolation**

```swift
func testDeniedStatusPresentsRecoveryInsteadOfEnableToggle() async {
    let controller = NotificationController(service: TestNotificationService(status: .denied))
    await controller.refreshAuthorizationStatus()
    XCTAssertEqual(controller.presentation, .blocked)
    XCTAssertFalse(controller.isSystemAuthorized)
}

func testAllowRequestsOnceAndReportsAuthorized() async {
    let service = TestNotificationService(status: .notDetermined, requestResult: true)
    service.statusAfterRequest = .authorized
    let controller = NotificationController(service: service)
    XCTAssertTrue(await controller.requestAuthorization())
    XCTAssertEqual(service.authorizationRequestCount, 1)
    XCTAssertEqual(controller.presentation, .authorized)
}

func testTestNotificationUsesDedicatedPath() async {
    let service = TestNotificationService(status: .authorized)
    let controller = NotificationController(service: service)
    XCTAssertTrue(await controller.sendTestNotification())
    XCTAssertEqual(service.testNotificationCount, 1)
    XCTAssertTrue(service.sentAlerts.isEmpty)
}
```

- [ ] **Step 3: Run focused notification/AppShell tests and verify RED**

Use the Task 1 `xcodebuild test` shape with derived data `/tmp/ai-neural-gauge-v032-task2-red` and:

```text
-only-testing:AI Neural GaugeTests/NotificationControllerTests
-only-testing:AI Neural GaugeTests/AppShellTests
```

Expected: compile failures for `presentation`, `requestAuthorization`, `sendTestNotification`, and effective delivery.

- [ ] **Step 4: Implement the notification state model**

```swift
enum NotificationAuthorizationPresentation: Equatable, Sendable {
    case notRequested
    case blocked
    case authorized
    case unavailable
}

extension NotificationController {
    var presentation: NotificationAuthorizationPresentation {
        switch authorizationStatus {
        case .notDetermined: .notRequested
        case .denied: .blocked
        case .authorized, .provisional, .ephemeral: .authorized
        @unknown default: .unavailable
        }
    }

    var isSystemAuthorized: Bool { presentation == .authorized }
}
```

Change `NotificationServicing` to add `sendTestNotification() async throws`. Production test content is exactly title `AI Neural Gauge`, body `Notifications are working.`, sound `.default`, and identifier prefix `gauge-test-`.

- [ ] **Step 5: Implement request and delivery behavior**

`requestAuthorization()` refreshes first, requests only from `.notDetermined`, refreshes again, and returns `isSystemAuthorized`. It returns false with the blocked message when status is `.denied`. `sendTestNotification()` refreshes authorization, rejects nonauthorized states with a recovery message, and never touches alert state.

In `AppModel` add:

```swift
var effectiveNotificationDelivery: Bool {
    settings.notificationsEnabled && notificationController.isSystemAuthorized
}

func requestNotificationAuthorization() async {
    let allowed = await notificationController.requestAuthorization()
    if allowed { settings.notificationsEnabled = true }
}

func setNotificationDeliveryEnabled(_ enabled: Bool) {
    settings.notificationsEnabled = enabled
}

func refreshNotificationAuthorization() async {
    await notificationController.refreshAuthorizationStatus()
}
```

Pass `effectiveNotificationDelivery` into `AlertEvaluator.evaluateSnapshot`. Do not overwrite the stored app preference merely because system authorization is later revoked.

- [ ] **Step 6: Implement Notifications Settings recovery**

```swift
static func openNotifications() -> Bool {
    guard let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") else { return false }
    return NSWorkspace.shared.open(url) || openSystemSettings()
}
```

Inject an opener closure into the view-facing action in tests so no unit test opens System Settings.

- [ ] **Step 7: Run focused tests GREEN and run alert regressions**

Run Task 2 focused suites, then add:

```text
-only-testing:AI Neural GaugeTests/AlertEvaluatorTests
-only-testing:AI Neural GaugeTests/AppSettingsTests
```

Expected: all focused tests pass; test delivery does not update cooldowns, inline alerts, or mute storage.

- [ ] **Step 8: Commit Task 2**

```bash
git add "AI Neural Gauge/Alerts/NotificationController.swift" \
  "AI Neural Gauge/App/AppModel.swift" \
  "AI Neural Gauge/Permissions/PermissionSettingsLink.swift" \
  "AI Neural GaugeTests/NotificationControllerTests.swift" \
  "AI Neural GaugeTests/AppShellTests.swift"
git commit -m "fix: add recoverable notification authorization"
```

---

### Task 3: Deterministic Alert Presets and Atomic Application

**Files:**
- Create: `AI Neural Gauge/Alerts/AlertPreset.swift`
- Create: `AI Neural GaugeTests/AlertPresetTests.swift`
- Modify: `AI Neural Gauge/Settings/AppSettings.swift`
- Modify: `AI Neural GaugeTests/AppSettingsTests.swift`
- Modify: `AI Neural Gauge.xcodeproj/project.pbxproj`

**Interfaces:**
- Produces: `AlertPreset`, `AlertPresetValues`, `AlertPresetCalculator.values(for:physicalMemoryBytes:)`, `matching(thresholds:physicalMemoryBytes:)`, and `AppSettings.apply(_:physicalMemoryBytes:)`.
- Consumes: existing `AlertThresholds` and does not persist a separate preset name; matching is derived from live values.

- [ ] **Step 1: Add RED table tests for every supported memory size**

```swift
func testBalancedScalesMemoryAndKeepsDocumentedValues() {
    let values = AlertPresetCalculator.values(for: .balanced, physicalMemoryBytes: 16_000_000_000)
    XCTAssertEqual(values.cpuPercent, 80)
    XCTAssertEqual(values.memoryBytes, 4_000_000_000)
    XCTAssertEqual(values.cpuSustainedSeconds, 60)
    XCTAssertEqual(values.memorySustainedSeconds, 60)
    XCTAssertEqual(values.cooldownSeconds, 900)
}

func testPresetMemoryTable() {
    let sizes: [Int64] = [8, 16, 24, 32, 64, 128].map { $0 * 1_000_000_000 }
    XCTAssertEqual(sizes.map { AlertPresetCalculator.values(for: .sensitive, physicalMemoryBytes: $0).memoryBytes / 1_000_000_000 }, [2, 4, 5, 7, 13, 26])
    XCTAssertEqual(sizes.map { AlertPresetCalculator.values(for: .balanced, physicalMemoryBytes: $0).memoryBytes / 1_000_000_000 }, [4, 4, 6, 8, 16, 32])
    XCTAssertEqual(sizes.map { AlertPresetCalculator.values(for: .quiet, physicalMemoryBytes: $0).memoryBytes / 1_000_000_000 }, [6, 7, 10, 13, 26, 52])
}
```

- [ ] **Step 2: Add RED tests for matching, Custom, and atomic reset**

```swift
func testEditingOneBalancedValueBecomesCustom() {
    var thresholds = AlertPresetCalculator.values(for: .balanced, physicalMemoryBytes: 16_000_000_000).thresholds
    thresholds = AlertThresholds(aiCPUPercent: 85, aiMemoryBytes: thresholds.aiMemoryBytes)
    XCTAssertEqual(AlertPresetCalculator.matching(thresholds: thresholds, physicalMemoryBytes: 16_000_000_000), .custom)
}

func testApplyPresetPersistsEveryControlledFieldAndPreservesMutes() {
    let settings = AppSettings(store: TestDefaults())
    settings.muteAlert(.aiCPU, until: .distantFuture)
    settings.apply(.quiet, physicalMemoryBytes: 16_000_000_000)
    XCTAssertEqual(settings.alertThresholds.cooldownSeconds, 1_800)
    XCTAssertTrue(settings.isAlertSuppressed(.aiCPU, at: .now))
}
```

- [ ] **Step 3: Run AlertPreset/AppSettings tests and verify RED**

Expected: compile failures because preset types and atomic apply do not exist.

- [ ] **Step 4: Implement preset calculations**

```swift
enum AlertPreset: String, CaseIterable, Equatable, Sendable {
    case quiet, balanced, sensitive, custom
}

struct AlertPresetValues: Equatable, Sendable {
    let cpuPercent: Double
    let memoryBytes: Int64
    let cpuSustainedSeconds: Int
    let memorySustainedSeconds: Int
    let notifySeriousThermal: Bool
    let notifyCriticalMemoryPressure: Bool
    let cooldownSeconds: Int
    var thresholds: AlertThresholds {
        AlertThresholds(
            aiCPUPercent: cpuPercent,
            aiMemoryBytes: memoryBytes,
            aiCPUSustainedSeconds: TimeInterval(cpuSustainedSeconds),
            aiMemorySustainedSeconds: TimeInterval(memorySustainedSeconds),
            notifySeriousThermal: notifySeriousThermal,
            notifyCriticalMemoryPressure: notifyCriticalMemoryPressure,
            cooldownSeconds: TimeInterval(cooldownSeconds)
        )
    }
}
```

Use decimal GB. Compute `ceil(physicalGB * fraction)`, apply minimum 2/4/6 GB for Sensitive/Balanced/Quiet, and cap at physical GB. Use the exact CPU/duration/cooldown values from the spec.

- [ ] **Step 5: Implement atomic AppSettings application**

Add `apply(_ preset: AlertPreset, physicalMemoryBytes: Int64)`. Reject `.custom`. Calculate values first, then assign all controlled properties in one main-actor method. Leave notification authorization, notification preference, monitoring cadence, and mutes untouched.

- [ ] **Step 6: Run focused tests GREEN and verify health evaluation regressions**

Run `AlertPresetTests`, `AppSettingsTests`, `AlertEvaluatorTests`, and `HealthEvaluatorTests` with fresh derived data.

- [ ] **Step 7: Commit Task 3**

```bash
git add "AI Neural Gauge/Alerts/AlertPreset.swift" \
  "AI Neural Gauge/Settings/AppSettings.swift" \
  "AI Neural GaugeTests/AlertPresetTests.swift" \
  "AI Neural GaugeTests/AppSettingsTests.swift" \
  "AI Neural Gauge.xcodeproj/project.pbxproj"
git commit -m "feat: add adaptive alert presets"
```

---

### Task 4: Setup Diagnostics and Coalesced Backend Tests

**Files:**
- Create: `AI Neural Gauge/Diagnostics/SetupDiagnostics.swift`
- Create: `AI Neural Gauge/Diagnostics/BackendConnectionController.swift`
- Create: `AI Neural GaugeTests/SetupDiagnosticsTests.swift`
- Create: `AI Neural GaugeTests/BackendConnectionControllerTests.swift`
- Modify: `AI Neural Gauge/Monitoring/Models.swift`
- Modify: `AI Neural Gauge/Monitoring/MonitoringService.swift`
- Modify: `AI Neural Gauge/App/AppModel.swift`
- Modify: `AI Neural GaugeTests/MonitoringServiceTests.swift`
- Modify: `AI Neural GaugeTests/SourceAvailabilityTests.swift`
- Modify: `AI Neural Gauge.xcodeproj/project.pbxproj`

**Interfaces:**
- Produces: `SetupDiagnosticState`, `CoreMonitoringDiagnostic`, `BackendDiagnostic`, `BackendFailureCategory`, and `BackendConnectionController.test(_:) async -> BackendDiagnostic`.
- Consumes: `DashboardSnapshot`, `MonitoringService`, `OllamaStatusClient`, and `LMStudioStatusClient` through injected closures.

- [ ] **Step 1: Add RED normalization tests**

```swift
func testLoadedNeverClaimsActiveInference() {
    let diagnostic = BackendDiagnostic(state: .loaded, sampledAt: fixtureDate, failure: nil)
    XCTAssertEqual(diagnostic.title, "Loaded")
    XCTAssertEqual(diagnostic.detail, "A model is resident; active inference is not proven.")
}

func testFailureMessageIsReducedToSafeCategory() {
    let state = LocalBackendState(
        backend: .ollama, status: .disconnected, model: nil,
        provenance: .backendReported, sampledAt: fixtureDate, isStale: false,
        failureMessage: "GET http://127.0.0.1:11434/private/path failed"
    )
    XCTAssertEqual(BackendDiagnostic(state: state).failure, .connectionFailed)
    XCTAssertFalse(BackendDiagnostic(state: state).detail.contains("http"))
}
```

- [ ] **Step 2: Add RED coalescing tests**

```swift
func testConcurrentTestsForSameBackendShareOneRequest() async {
    let probe = BlockingBackendProbe(result: .fixtureActive)
    let controller = BackendConnectionController(ollamaProbe: probe.call, lmStudioProbe: probe.call)
    async let first = controller.test(.ollama)
    async let second = controller.test(.ollama)
    await probe.release()
    _ = await (first, second)
    XCTAssertEqual(await probe.callCount, 1)
}
```

- [ ] **Step 3: Run SetupDiagnostics/backend controller tests and verify RED**

Expected: compile failures for the new diagnostic types and controller.

- [ ] **Step 4: Implement safe diagnostic categories**

```swift
enum BackendFailureCategory: String, Equatable, Sendable {
    case notRunning = "not running"
    case connectionFailed = "connection failed"
    case responseInvalid = "response invalid"
    case timedOut = "timed out"
    case activityUnavailable = "activity unavailable"
}

struct BackendDiagnostic: Equatable, Sendable, Identifiable {
    let backend: LocalBackendKind
    let state: LocalBackendStatus
    let sampledAt: Date?
    let failure: BackendFailureCategory?
    var id: LocalBackendKind { backend }
}
```

Map only known transport/source conditions to safe categories. Never pass `failureMessage`, model, URL, or response payload into user-copyable diagnostics.

- [ ] **Step 5: Implement the actor-based backend controller**

```swift
actor BackendConnectionController {
    typealias Probe = @Sendable () async -> LocalModelSourceSample
    private var inFlight: [LocalBackendKind: Task<BackendDiagnostic, Never>] = [:]
    private let probes: [LocalBackendKind: Probe]

    func test(_ backend: LocalBackendKind) async -> BackendDiagnostic {
        if let current = inFlight[backend] { return await current.value }
        let task = Task { BackendDiagnostic(sample: await probes[backend]!()) }
        inFlight[backend] = task
        let result = await task.value
        inFlight[backend] = nil
        return result
    }
}
```

Production probes call the existing local clients off the main actor. Do not create a repeating timer. Preserve the existing hardened transport behavior.

- [ ] **Step 6: Add AppModel setup state and Refresh All**

Expose a derived `SetupDiagnosticState` from the latest snapshot, pause state, notification controller, and launch-at-login controller. `refreshSetupDiagnostics()` calls `monitoringService.refreshNow()` and refreshes notification authorization; `testBackend(_:)` updates only that backend's explicit test result.

- [ ] **Step 7: Run focused diagnostics plus transport regression suites**

Run:

```text
SetupDiagnosticsTests
BackendConnectionControllerTests
MonitoringServiceTests
SourceAvailabilityTests
WorkloadActivityTests
SnapshotCollectorTests
```

Expected: all pass; redirect rejection, proxy disablement, deadline cancellation, response cap, 15-second floor, forced refresh, and coalescing remain covered.

- [ ] **Step 8: Commit Task 4**

```bash
git add "AI Neural Gauge/Diagnostics" "AI Neural Gauge/Monitoring/Models.swift" \
  "AI Neural Gauge/Monitoring/MonitoringService.swift" "AI Neural Gauge/App/AppModel.swift" \
  "AI Neural GaugeTests/SetupDiagnosticsTests.swift" \
  "AI Neural GaugeTests/BackendConnectionControllerTests.swift" \
  "AI Neural GaugeTests/MonitoringServiceTests.swift" \
  "AI Neural GaugeTests/SourceAvailabilityTests.swift" \
  "AI Neural Gauge.xcodeproj/project.pbxproj"
git commit -m "feat: add local setup diagnostics"
```

---

### Task 5: About, Four-Section Settings, and Notification UX

**Files:**
- Create: `AI Neural Gauge/Support/AboutView.swift`
- Create: `AI Neural Gauge/Settings/GeneralSettingsView.swift`
- Create: `AI Neural Gauge/Settings/MonitoringSettingsView.swift`
- Create: `AI Neural Gauge/Settings/AlertSettingsView.swift`
- Create: `AI Neural Gauge/Settings/AboutSettingsView.swift`
- Modify: `AI Neural Gauge/Settings/SettingsView.swift`
- Modify: `AI Neural Gauge/MenuBar/MenuBarContentView.swift`
- Modify: `AI Neural Gauge/App/AINeuralGaugeApp.swift`
- Modify: `AI Neural Gauge/App/AppModel.swift`
- Modify: `AI Neural GaugeTests/AppShellTests.swift`
- Modify: `AI Neural Gauge.xcodeproj/project.pbxproj`

**Interfaces:**
- Consumes Tasks 1–4 interfaces.
- Produces stable IDs `menu.openSetup`, `menu.about`, `settings.general`, `settings.monitoring`, `settings.alerts`, `settings.about`, `about.version`, `about.copyDiagnostics`, `notifications.allow`, `notifications.openSettings`, `notifications.enable`, `notifications.test`, `alerts.preset`, and `alerts.reset`.

- [ ] **Step 1: Add AppShell tests for view-state contracts**

Test pure presentation helpers rather than rendering SwiftUI internals:

```swift
func testBlockedNotificationActionsExposeOnlyRecovery() {
    let state = NotificationSettingsPresentation(authorization: .blocked, preferenceEnabled: true)
    XCTAssertEqual(state.primaryAction, .openSystemSettings)
    XCTAssertFalse(state.showsDeliveryToggle)
    XCTAssertFalse(state.showsTestAction)
}

func testAuthorizedEnabledShowsToggleAndTest() {
    let state = NotificationSettingsPresentation(authorization: .authorized, preferenceEnabled: true)
    XCTAssertTrue(state.showsDeliveryToggle)
    XCTAssertTrue(state.showsTestAction)
}
```

- [ ] **Step 2: Run AppShell tests and verify RED**

Expected: compile failure because `NotificationSettingsPresentation` and action types do not exist.

- [ ] **Step 3: Split Settings into four native sections**

Use a `TabView` with labels and stable identifiers:

```swift
TabView {
    GeneralSettingsView(model: model)
        .tabItem { Label("General", systemImage: "gearshape") }
    MonitoringSettingsView(model: model)
        .tabItem { Label("Monitoring", systemImage: "waveform.path.ecg") }
    AlertSettingsView(model: model)
        .tabItem { Label("Alerts", systemImage: "bell") }
    AboutSettingsView(model: model)
        .tabItem { Label("About", systemImage: "info.circle") }
}
.frame(width: 560, minHeight: 520)
```

Move existing controls without changing their persisted keys. Keep mutes in Alerts. Parent identifiers go on section headings or root containers that do not combine/replace child accessibility IDs.

- [ ] **Step 4: Implement notification action presentation**

`AlertSettingsView` switches on `notificationController.presentation`:

- `.notRequested`: status plus `Allow Notifications`.
- `.blocked`: warning plus `Open Notification Settings`.
- `.authorized`: app preference toggle; `Send Test Notification` only when preference is on.
- `.unavailable`: status plus Refresh.

Use `Task` only at button boundaries. Disable the pressed action while its request is in flight. Show controller errors in the Alerts section.

- [ ] **Step 5: Implement preset confirmation and Custom matching**

The preset picker binds to the calculated matching preset. Selecting Quiet/Balanced/Sensitive sets a pending value and presents a confirmation showing the exact CPU, memory, sustained duration, and cooldown. Confirm calls `settings.apply`; Cancel clears pending state. Reset uses Balanced confirmation. Clear All Mutes is a separate confirmation.

- [ ] **Step 6: Implement About content and safe clipboard write**

`AboutView` receives `AppMetadata` and a diagnostics closure. The copy action builds the complete allowlisted string before calling:

```swift
let pasteboard = NSPasteboard.general
pasteboard.clearContents()
guard pasteboard.setString(report, forType: .string) else {
    copyStatus = .failed("Diagnostics could not be copied.")
    return
}
copyStatus = .copied
```

Use fixed HTTPS constants for release, issue 2, and repository privacy document. Links open only on user action.

- [ ] **Step 7: Add explicit About and Setup windows/menu actions**

Add Window scenes with IDs `about` and `setup`. Add menu buttons that call `openWindow(id:)` and activate the app. Do not add launch arguments or startup code that opens either window in production.

- [ ] **Step 8: Refresh authorization on app activation**

Observe SwiftUI `scenePhase` in the app scene. When it changes to `.active`, call `model.refreshNotificationAuthorization()` without opening a window or requesting permission.

- [ ] **Step 9: Run AppShell, notification, settings, and diagnostics tests GREEN**

Expected: all focused tests pass and current silent-launch unit contracts remain unchanged.

- [ ] **Step 10: Commit Task 5**

```bash
git add "AI Neural Gauge/Support/AboutView.swift" "AI Neural Gauge/Settings" \
  "AI Neural Gauge/MenuBar/MenuBarContentView.swift" "AI Neural Gauge/App" \
  "AI Neural GaugeTests/AppShellTests.swift" "AI Neural Gauge.xcodeproj/project.pbxproj"
git commit -m "feat: add About and recovery-focused settings"
```

---

### Task 6: Setup UI, Backend Help, and Truthful Empty States

**Files:**
- Create: `AI Neural Gauge/Diagnostics/SetupDiagnosticsView.swift`
- Modify: `AI Neural Gauge/Settings/MonitoringSettingsView.swift`
- Modify: `AI Neural Gauge/Dashboard/AdvancedDiagnosticsView.swift`
- Modify: `AI Neural Gauge/Dashboard/DashboardView.swift`
- Modify: `AI Neural Gauge/MenuBar/CompactStatusView.swift`
- Modify: `AI Neural GaugeTests/AppShellTests.swift`
- Modify: `AI Neural GaugeTests/SourceAvailabilityTests.swift`
- Modify: `AI Neural Gauge.xcodeproj/project.pbxproj`

**Interfaces:**
- Consumes `SetupDiagnosticState` and `BackendConnectionController` from Task 4.
- Produces stable IDs `setup.core`, `setup.backend.Ollama`, `setup.backend.LM Studio`, `setup.notifications`, `setup.launchAtLogin`, `setup.refreshAll`, `setup.test.Ollama`, `setup.test.LM Studio`, and `setup.help.<backend>`.

- [ ] **Step 1: Add RED wording tests for optional and required states**

```swift
func testAbsentOptionalBackendIsNeutral() {
    let item = SetupDiagnosticItem.backend(.ollama, diagnostic: .notRunning)
    XCTAssertEqual(item.severity, .neutral)
    XCTAssertEqual(item.detail, "Ollama is not running. Core monitoring still works.")
}

func testUnavailableCoreMonitoringRequiresAttentionWithoutZeroValues() {
    let item = SetupDiagnosticItem.core(.unavailable)
    XCTAssertEqual(item.severity, .attention)
    XCTAssertFalse(item.detail.contains("0%"))
}
```

- [ ] **Step 2: Run focused AppShell/SourceAvailability tests and verify RED**

Expected: failure because setup item presentation does not exist.

- [ ] **Step 3: Implement SetupDiagnosticsView**

Render one row each for core monitoring, Ollama, LM Studio, notifications, and launch at login. Show a neutral check, neutral optional state, warning, or unavailable icon derived from the model; never infer a failure from optional disabled state.

`Refresh All` calls `model.refreshSetupDiagnostics()`. Each backend row has a `Test Connection` button that calls `model.testBackend`. Disable only the backend currently testing. Show latest safe result while testing.

- [ ] **Step 4: Add bundled local troubleshooting guidance**

The help popover text is fixed in app source:

```text
Ollama: Start Ollama, then confirm its local service is available on 127.0.0.1. AI Neural Gauge never searches the network.
LM Studio: Start LM Studio's local server. A loaded model may still report activity unavailable.
```

Do not open backend-provided links or expose a raw endpoint.

- [ ] **Step 5: Unify dashboard/menu empty states**

Replace raw failure messages with safe categories and the exact approved phrases:

- `No supported local backend detected. Core AI process and system-health monitoring remain available.`
- `A model is loaded; active inference is not proven.`
- `macOS process metrics are unavailable for this sample.`
- `Monitoring is paused. Values are from the last completed sample.`

Keep source provenance visible and do not render unavailable metrics as zero.

- [ ] **Step 6: Add accessibility IDs without parent propagation**

Apply IDs to each row/action, not a combining parent. Where a row combines children, set one explicit accessibility element and safe AXValue; leave action buttons separate.

- [ ] **Step 7: Run setup, source, formatting, and AppShell suites GREEN**

Include `GaugeFormatterTests` to prove unavailable values are unchanged.

- [ ] **Step 8: Commit Task 6**

```bash
git add "AI Neural Gauge/Diagnostics/SetupDiagnosticsView.swift" \
  "AI Neural Gauge/Settings/MonitoringSettingsView.swift" \
  "AI Neural Gauge/Dashboard" "AI Neural Gauge/MenuBar/CompactStatusView.swift" \
  "AI Neural GaugeTests/AppShellTests.swift" \
  "AI Neural GaugeTests/SourceAvailabilityTests.swift" \
  "AI Neural Gauge.xcodeproj/project.pbxproj"
git commit -m "feat: add guided local setup diagnostics"
```

---

### Task 7: Deterministic Signed UI Acceptance

**Files:**
- Modify: `AI Neural Gauge/App/AINeuralGaugeApp.swift`
- Modify: `AI Neural Gauge/Settings/AppSettings.swift`
- Modify: `AI Neural Gauge/Alerts/NotificationController.swift`
- Modify: `AI Neural GaugeUITests/AINeuralGaugeUITests.swift`
- Modify: `AI Neural GaugeTests/AppShellTests.swift`

**Interfaces:**
- Adds launch-only fixtures `--ui-test-notification-status <notDetermined|denied|authorized>`, `--ui-test-open-about`, `--ui-test-open-setup`, and deterministic backend/setup fixtures.
- Retains `--ui-test-settings-suite` isolation; production launches continue to use `UserDefaults.standard`.

- [ ] **Step 1: Add signed UI tests before fixtures**

Add tests for:

```swift
func testAboutShowsVersionAndCopiesSafeDiagnostics() async
func testDeniedNotificationsOfferSystemSettingsRecoveryWithoutToggle() async
func testAuthorizedNotificationsExposePreferenceAndTestAction() async
func testPresetConfirmationAppliesBalancedValues() async
func testSetupShowsNeutralAbsentBackendAndRefreshActions() async
```

Use stable identifiers and assert platform-correct `title`, `value`, or `label` based on the actual AX surface. Diagnostics test reads the fixture-visible preview text, not the system clipboard.

- [ ] **Step 2: Run the five new UI tests signed and verify RED**

Run with a fresh derived data directory and `CODE_SIGNING_ALLOWED=YES`. Expected: tests fail because fixture arguments and required elements do not exist. Record the result bundle path.

- [ ] **Step 3: Implement launch-only notification fixtures**

Parse the exact status values only when `--ui-test-notification-status` is present. Inject a `UITestNotificationService`; never write fixture status into production preferences. Unknown fixture values fail safe to `.notDetermined`.

- [ ] **Step 4: Implement About/Setup fixture opening**

Follow the existing `--ui-test-open-dashboard` pattern: explicit fixture arguments may request a window after launch, while default launch remains silent. Add deterministic backend states without network requests.

- [ ] **Step 5: Run each new signed UI test individually GREEN**

Use a fresh derived data path per test. Confirm no external Codex or login shield window interrupts the app before treating a UI failure as product evidence.

- [ ] **Step 6: Run all UI tests together GREEN**

Expected: existing six tests plus all new tests pass, with zero skipped. Do not add retry loops or arbitrary sleeps; use condition-based `waitForExistence` and stable fixtures.

- [ ] **Step 7: Run the full signed scheme GREEN**

```bash
DEVELOPER_DIR=/Users/scott/Downloads/Xcode-beta.app/Contents/Developer \
xcodebuild test -project "AI Neural Gauge.xcodeproj" -scheme "AI Neural Gauge" \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ai-neural-gauge-v032-full-signed
```

Expected: all unit and UI tests pass, zero skipped. Inspect the `.xcresult` independently with `xcresulttool` and record exact counts.

- [ ] **Step 8: Commit Task 7**

```bash
git add "AI Neural Gauge/App/AINeuralGaugeApp.swift" \
  "AI Neural Gauge/Settings/AppSettings.swift" \
  "AI Neural Gauge/Alerts/NotificationController.swift" \
  "AI Neural GaugeUITests/AINeuralGaugeUITests.swift" \
  "AI Neural GaugeTests/AppShellTests.swift"
git commit -m "test: cover v0.3.2 signed acceptance"
```

---

### Task 8: Documentation, Versioning, and Release Gates

**Files:**
- Modify: `AI Neural Gauge.xcodeproj/project.pbxproj`
- Verify unchanged: `AI Neural Gauge Sandbox Probe/Resources/Info.plist` already derives its version/build from `$(MARKETING_VERSION)` and `$(CURRENT_PROJECT_VERSION)`.
- Modify: `README.md`
- Modify: `PRIVACY.md`
- Modify: `ROADMAP.md`
- Create: `docs/releases/v0.3.2-beta.1.md`
- Update: `docs/images/dashboard.png` and add final About/Setup screenshots after installed acceptance
- Modify: `scripts/build-release.sh`
- Modify: `scripts/verify-release.sh`
- Modify: `scripts/release-artifacts-tests.sh`
- Verify unchanged: `scripts/release-toolchain-tests.sh` checks the selected Xcode toolchain and has no artifact-version expectation.

**Interfaces:**
- Produces artifact `dist/AI-Neural-Gauge-0.3.2-beta.1.zip` and matching `.zip.sha256`.
- Consumes all prior tasks and requires a green complete signed scheme before packaging.

- [ ] **Step 1: Set exact version/build in both app and sandbox-probe configurations**

Set `MARKETING_VERSION = 0.3.2` and `CURRENT_PROJECT_VERSION = 5` for Debug and Release. Keep minimum macOS 13.0, arm64, hardened runtime, Developer Team, bundle IDs, and LSUIElement unchanged.

- [ ] **Step 2: Update verifier and release-script tests RED first**

Change shell-test expectations to artifact `0.3.2-beta.1`, marketing version `0.3.2`, and build `5`; run:

```bash
bash -n scripts/*.sh
shellcheck scripts/*.sh
bash scripts/release-toolchain-tests.sh
bash scripts/release-artifacts-tests.sh
```

Expected before production-script updates: tests fail on old `0.3.1`/build `4` expectations.

- [ ] **Step 3: Update release scripts GREEN**

Set:

```bash
readonly MARKETING_VERSION="0.3.2"
readonly ARTIFACT_VERSION="0.3.2-beta.1"
readonly EXPECTED_VERSION="0.3.2"
readonly EXPECTED_BUILD="5"
```

Retain stale-checksum clearing, atomic checksum creation, interruption cleanup, File Provider-safe `/tmp` staging, Developer ID exact-identity support, hardened runtime, timestamping, and strict extracted-app verification.

- [ ] **Step 4: Update docs with exact privacy and behavior claims**

README and release notes document About, safe diagnostics allowlist, system authorization versus app preference, notification recovery/test, alert presets, setup/backend states, silent launch, local-only status, manual release links, and out-of-scope history/export/Pro. PRIVACY explicitly states that Copy Diagnostics is user-initiated and never uploaded. ROADMAP moves these items to Shipped in v0.3.2 and retains history/export under v0.4.

- [ ] **Step 5: Run full signed scheme again from clean derived data**

Do not reuse Task 7 derived data. Record exact unit/UI counts, skipped count, result bundle, toolchain version, and signing identity.

- [ ] **Step 6: Build and verify a local Release archive**

Archive using the exact Xcode beta developer directory and a fresh `/tmp` archive/derived-data root. Verify bundle ID, display name, version/build, minimum macOS, arm64, icon, LSUIElement, hardened runtime, signature, and absence of personal build paths.

- [ ] **Step 7: Run the packaging script and independent extraction verification**

Run `scripts/build-release.sh` only after Step 5 is green. Verify the final checksum, extract the ZIP to a separate fresh `/tmp` directory, and run `scripts/verify-release.sh` against that independently extracted app. Negative-test build, minimum-macOS, and hardened-runtime tampering.

- [ ] **Step 8: Perform installed acceptance on the MBA**

Install the verified candidate recoverably beside a preserved v0.3.1 backup. Validate silent launch, menu-bar modes, four Settings sections, About version/build, Copy Diagnostics content review, Setup diagnostics, alert preset confirmation/cancel, real Notification prompt on a clean authorization state, blocked recovery through System Settings, test notification, dashboard, and clean quit.

- [ ] **Step 9: Smoke-test MBP and Mac mini when reachable**

Transfer the already verified ZIP/checksum, verify again remotely, install recoverably, launch, and confirm version/build, Gatekeeper, and process. Do not treat an offline target as a product failure.

- [ ] **Step 10: Capture final screenshots and finish release notes**

Use the installed candidate for About, Setup, Alerts, and dashboard screenshots. Ensure screenshots contain no private model names, paths, prompts, or unrelated windows.

- [ ] **Step 11: Commit Task 8**

```bash
git add "AI Neural Gauge.xcodeproj/project.pbxproj" \
  README.md PRIVACY.md ROADMAP.md docs/releases docs/images scripts
git commit -m "chore: prepare AI Neural Gauge v0.3.2 beta"
```

- [ ] **Step 12: Final branch verification and handoff**

Run `git diff --check`, confirm the tracked worktree is clean, review every commit since `origin/main`, and request a final code review. Do not publish a GitHub release, submit notarization, replace installed public builds, or post campaign content without Scott's explicit approval at that later gate.
