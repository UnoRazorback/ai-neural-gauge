# AI Neural Gauge v0.3 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build AI Neural Gauge 0.3.0 as a silent, battery-aware SwiftUI menu-bar monitor that explains the resource and system-health impact of AI workloads.

**Architecture:** Create a native macOS SwiftUI application with `MenuBarExtra`, Settings, and dashboard scenes. Preserve proven parsing/classification behavior from the read-only AI Resource Monitor reference, but place sampling, policy, alerts, permissions, and presentation behind focused protocols and observable services.

**Tech Stack:** Xcode 27 beta 4 (`27A5228h`), Swift 6.4, SwiftUI, AppKit interoperability, ServiceManagement, UserNotifications, XCTest, macOS system APIs and command-line samplers.

## Global Constraints

- Build with `DEVELOPER_DIR="/Users/scott/Downloads/Xcode-beta.app/Contents/Developer"`.
- Minimum deployment target is macOS 13.0.
- Supported architecture is Apple silicon (`arm64`).
- Do not require macOS 27-only APIs; guard newer APIs and retain macOS 13 paths.
- Do not add external runtime dependencies.
- Do not modify `/Users/scott/Downloads/ai-resource-monitor`.
- The app sends no telemetry and stores no persistent monitoring history.
- All new production behavior follows red-green-refactor TDD.
- Product, bundle display, and repository name is `AI Neural Gauge`; version is `0.3.0`.

---

### Task 1: Create the Xcode Project and Silent SwiftUI Shell

**Files:**
- Create: `AI Neural Gauge.xcodeproj/project.pbxproj`
- Create: `AI Neural Gauge/App/AINeuralGaugeApp.swift`
- Create: `AI Neural Gauge/App/AppModel.swift`
- Create: `AI Neural Gauge/MenuBar/MenuBarContentView.swift`
- Create: `AI Neural Gauge/Dashboard/DashboardView.swift`
- Create: `AI Neural Gauge/Settings/SettingsView.swift`
- Create: `AI Neural Gauge/Resources/Info.plist`
- Create: `AI Neural GaugeTests/AppShellTests.swift`
- Modify: `.gitignore`

**Interfaces:**
- Produces: `@main struct AINeuralGaugeApp: App`
- Produces: `@MainActor final class AppModel: ObservableObject`
- Produces: `MenuBarContentView`, `DashboardView`, and `SettingsView`
- Produces schemes for `AI Neural Gauge` and `AI Neural GaugeTests`

- [ ] **Step 1: Create the project structure and test target**

Create the Xcode project with one macOS application target and one unit-test target. Set:

```text
PRODUCT_BUNDLE_IDENTIFIER = com.scottray.ai-neural-gauge
MARKETING_VERSION = 0.3.0
CURRENT_PROJECT_VERSION = 3
MACOSX_DEPLOYMENT_TARGET = 13.0
ARCHS = arm64
SWIFT_VERSION = 6.0
SWIFT_STRICT_CONCURRENCY = complete
GENERATE_INFOPLIST_FILE = NO
INFOPLIST_FILE = AI Neural Gauge/Resources/Info.plist
```

The plist must include `LSUIElement = true`, `CFBundleDisplayName = AI Neural Gauge`, and no network or tracking usage declarations.

- [ ] **Step 2: Write the failing shell tests**

In `AppShellTests.swift`, assert the app model starts in unavailable state and that its explicitly invoked dashboard action changes the requested window state:

```swift
import XCTest
@testable import AI_Neural_Gauge

@MainActor
final class AppShellTests: XCTestCase {
    func testInitialModelIsUnavailableAndDoesNotRequestDashboard() {
        let model = AppModel()
        XCTAssertEqual(model.presentationState, .unavailable)
        XCTAssertFalse(model.isDashboardRequested)
    }

    func testRequestDashboardIsExplicit() {
        let model = AppModel()
        model.requestDashboard()
        XCTAssertTrue(model.isDashboardRequested)
    }
}
```

- [ ] **Step 3: Run the test and verify RED**

```bash
DEVELOPER_DIR="/Users/scott/Downloads/Xcode-beta.app/Contents/Developer" \
xcodebuild test \
  -project "AI Neural Gauge.xcodeproj" \
  -scheme "AI Neural Gauge" \
  -destination "platform=macOS,arch=arm64" \
  -derivedDataPath /tmp/ai-neural-gauge-derived
```

Expected: compilation fails because `AppModel` and `presentationState` do not exist.

- [ ] **Step 4: Implement the minimal shell**

Define:

```swift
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
```

Declare a `.menuBarExtraStyle(.window)` menu-bar scene, a named dashboard `Window`, and `Settings`. Do not create an automatic `WindowGroup`. Use the Pulse Chip menu-bar placeholder via an SF Symbol until Task 8 supplies the asset.

- [ ] **Step 5: Run tests and verify GREEN**

Run the Task 1 test command. Expected: all tests pass and the app target builds.

- [ ] **Step 6: Smoke-test silent launch**

```bash
DEVELOPER_DIR="/Users/scott/Downloads/Xcode-beta.app/Contents/Developer" \
xcodebuild build \
  -project "AI Neural Gauge.xcodeproj" \
  -scheme "AI Neural Gauge" \
  -configuration Debug \
  -derivedDataPath /tmp/ai-neural-gauge-derived

open "/tmp/ai-neural-gauge-derived/Build/Products/Debug/AI Neural Gauge.app"
```

Expected: a menu-bar item appears; no Dock icon or window appears.

- [ ] **Step 7: Commit**

```bash
git add ".gitignore" "AI Neural Gauge.xcodeproj" "AI Neural Gauge" "AI Neural GaugeTests"
git commit -m "feat: create silent SwiftUI menu bar shell"
```

---

### Task 2: Migrate and Verify the AI Classification Core

**Files:**
- Create: `AI Neural Gauge/Monitoring/Models.swift`
- Create: `AI Neural Gauge/Monitoring/ProcessParser.swift`
- Create: `AI Neural Gauge/Classification/AIProcessClassifier.swift`
- Create: `AI Neural Gauge/Classification/ProcessGrouping.swift`
- Create: `AI Neural Gauge/Monitoring/ResourceSummary.swift`
- Create: `AI Neural GaugeTests/ProcessParserTests.swift`
- Create: `AI Neural GaugeTests/AIProcessClassifierTests.swift`
- Create: `AI Neural GaugeTests/ProcessGroupingTests.swift`
- Create: `AI Neural GaugeTests/ResourceSummaryTests.swift`

**Interfaces:**
- Produces: `ProcessRecord`, `ClassifiedProcess`, `AIConfidence`, `AppGroup`, and `ResourceSummary`
- Produces: `ProcessParser.parse(_:)`, `AIProcessClassifier.classify(_:)`, and `ProcessGrouper.group(_:)`
- Consumes: no application or UI state

- [ ] **Step 1: Copy behavioral tests before production code**

Migrate the corresponding tests from the read-only reference and rename module imports. Add a portability test:

```swift
func testClassificationDoesNotDependOnAUserHomePath() {
    let record = ProcessRecord(
        pid: 42, ppid: 1, cpuPercent: 5, memoryPercent: 1,
        rssKilobytes: 100_000,
        commandName: "ollama",
        arguments: "/opt/homebrew/bin/ollama serve"
    )
    let result = AIProcessClassifier().classify([record])
    XCTAssertEqual(result.first?.rootName, "Ollama")
}
```

- [ ] **Step 2: Run the focused tests and verify RED**

```bash
DEVELOPER_DIR="/Users/scott/Downloads/Xcode-beta.app/Contents/Developer" \
xcodebuild test -project "AI Neural Gauge.xcodeproj" -scheme "AI Neural Gauge" \
  -destination "platform=macOS,arch=arm64" \
  -only-testing:"AI Neural GaugeTests/ProcessParserTests" \
  -only-testing:"AI Neural GaugeTests/AIProcessClassifierTests" \
  -only-testing:"AI Neural GaugeTests/ProcessGroupingTests" \
  -only-testing:"AI Neural GaugeTests/ResourceSummaryTests" \
  -derivedDataPath /tmp/ai-neural-gauge-derived
```

Expected: compilation fails because the migrated core types are absent.

- [ ] **Step 3: Migrate minimal production behavior**

Port the reference implementations without AppKit dependencies or personal absolute paths. Keep model types `Equatable`, `Identifiable`, and `Sendable`. Preserve confidence reasons and ChatGPT/Codex and Claude helper rollups.

- [ ] **Step 4: Run focused and complete tests**

Expected: migrated focused tests and Task 1 tests pass.

- [ ] **Step 5: Commit**

```bash
git add "AI Neural Gauge/Monitoring" "AI Neural Gauge/Classification" "AI Neural GaugeTests"
git commit -m "feat: migrate AI process classification core"
```

---

### Task 3: Add Mac Health and Adaptive Refresh Policy

**Files:**
- Create: `AI Neural Gauge/SystemHealth/SystemHealthSnapshot.swift`
- Create: `AI Neural Gauge/SystemHealth/SystemHealthSampler.swift`
- Create: `AI Neural Gauge/Policy/RefreshPolicy.swift`
- Create: `AI Neural Gauge/Policy/HealthEvaluator.swift`
- Create: `AI Neural GaugeTests/RefreshPolicyTests.swift`
- Create: `AI Neural GaugeTests/HealthEvaluatorTests.swift`
- Create: `AI Neural GaugeTests/SystemHealthParsingTests.swift`

**Interfaces:**
- Produces:

```swift
enum MemoryPressureLevel: String, Sendable { case normal, warning, critical, unavailable }
enum PowerSource: String, Sendable { case ac, battery, unknown }
struct SystemHealthSnapshot: Equatable, Sendable
struct RefreshSettings: Equatable, Sendable
enum RefreshPolicy {
    static func interval(settings: RefreshSettings, health: SystemHealthSnapshot, paused: Bool) -> Duration?
}
struct HealthAssessment: Equatable, Sendable
enum HealthEvaluator {
    static func evaluate(snapshot: DashboardSnapshot, thresholds: AlertThresholds) -> HealthAssessment
}
```

- [ ] **Step 1: Write failing refresh-policy tests**

Cover AC, battery, Low Power Mode, disabled adaptation, and pause:

```swift
func testLowPowerModeUsesBatteryInterval() {
    let settings = RefreshSettings(
        acInterval: .seconds(5), batteryInterval: .seconds(15),
        adaptOnBattery: true, adaptForLowPowerMode: true
    )
    let health = SystemHealthSnapshot.fixture(powerSource: .ac, isLowPowerModeEnabled: true)
    XCTAssertEqual(RefreshPolicy.interval(settings: settings, health: health, paused: false), .seconds(15))
}

func testPausedReturnsNoInterval() {
    XCTAssertNil(RefreshPolicy.interval(
        settings: .defaults,
        health: .fixture(powerSource: .ac),
        paused: true
    ))
}
```

- [ ] **Step 2: Write failing health-evaluation tests**

Test unavailable, normal, elevated-on-battery local model, warning memory pressure, critical memory pressure, and serious thermal state. Assert severity and exact primary explanation category rather than incidental punctuation.

- [ ] **Step 3: Run focused tests and verify RED**

Expected: compilation fails because the health and policy types do not exist.

- [ ] **Step 4: Implement health sampling**

Use:

- `ProcessInfo.processInfo.thermalState`
- `ProcessInfo.processInfo.isLowPowerModeEnabled`
- `host_statistics64` for VM statistics and available memory
- `sysctlbyname("vm.swapusage")` for swap
- IOKit power-source APIs for AC/battery and charge
- existing Mach CPU-counter technique for system and per-core CPU

Return `.unavailable`/`.unknown` values instead of substituting zero after an API failure.

- [ ] **Step 5: Implement pure refresh and health policies**

Policies must contain no I/O and must prefer critical memory/thermal explanations over AI thresholds. Distinguish “correlated with” from “caused by” in user-facing strings.

- [ ] **Step 6: Run focused and complete tests**

Expected: all tests pass.

- [ ] **Step 7: Commit**

```bash
git add "AI Neural Gauge/SystemHealth" "AI Neural Gauge/Policy" "AI Neural GaugeTests"
git commit -m "feat: add Mac health and adaptive sampling policy"
```

---

### Task 4: Build Snapshot Collection and Two-Minute Monitoring Service

**Files:**
- Create: `AI Neural Gauge/Monitoring/ProcessListSampler.swift`
- Create: `AI Neural Gauge/Monitoring/CoreUsageSampler.swift`
- Create: `AI Neural Gauge/Monitoring/GpuSampler.swift`
- Create: `AI Neural Gauge/Monitoring/SnapshotCollector.swift`
- Create: `AI Neural Gauge/Monitoring/TrendBuffer.swift`
- Create: `AI Neural Gauge/Monitoring/MonitoringService.swift`
- Create: `AI Neural GaugeTests/TrendBufferTests.swift`
- Create: `AI Neural GaugeTests/SnapshotCollectorTests.swift`
- Create: `AI Neural GaugeTests/MonitoringServiceTests.swift`
- Modify: `AI Neural Gauge/App/AppModel.swift`

**Interfaces:**
- Produces:

```swift
struct DashboardSnapshot: Equatable, Sendable
protocol SnapshotCollecting: Sendable {
    func collect() async -> DashboardSnapshot
}
struct TrendBuffer: Sendable {
    mutating func append(_ sample: HistorySample, now: Date)
}
@MainActor final class MonitoringService: ObservableObject
```

- Consumes: classification core, system-health sampler, `RefreshPolicy`

- [ ] **Step 1: Write failing timestamp-retention tests**

```swift
func testTrendRetainsOnlySamplesFromLastTwoMinutes() {
    let now = Date(timeIntervalSince1970: 1_000)
    var buffer = TrendBuffer(window: 120)
    buffer.append(.fixture(at: now.addingTimeInterval(-121)), now: now)
    buffer.append(.fixture(at: now.addingTimeInterval(-120)), now: now)
    buffer.append(.fixture(at: now), now: now)
    XCTAssertEqual(buffer.samples.map(\.timestamp), [now.addingTimeInterval(-120), now])
}
```

- [ ] **Step 2: Write failing scheduler tests**

Use a test clock/sleeper abstraction. Verify pause cancels scheduled work, manual refresh still collects once while paused, and a power-state change replaces the next interval.

- [ ] **Step 3: Run focused tests and verify RED**

Expected: compilation fails because `TrendBuffer` and `MonitoringService` are absent.

- [ ] **Step 4: Implement samplers and collector**

Port process, core, and GPU sampling from the reference. Execute subprocesses off the main actor. Preserve partial results and attach source diagnostics when one sampler fails.

- [ ] **Step 5: Implement monitoring service**

The service publishes the latest snapshot, assessment, paused state, and last refresh time on the main actor. It serializes collection, prevents overlapping samples, recalculates cadence on settings/power changes, and uses timestamp-based trend retention.

- [ ] **Step 6: Connect AppModel**

`AppModel` owns the monitoring service, maps its assessment to `GaugePresentationState`, and exposes `pause()`, `resume()`, and `refreshNow()`.

- [ ] **Step 7: Run focused and complete tests**

Expected: all tests pass with no concurrency warnings.

- [ ] **Step 8: Commit**

```bash
git add "AI Neural Gauge/Monitoring" "AI Neural Gauge/App/AppModel.swift" "AI Neural GaugeTests"
git commit -m "feat: add adaptive monitoring service"
```

---

### Task 5: Migrate Workload Sources and Expose Permission Failures

**Files:**
- Create: `AI Neural Gauge/Workloads/WorkloadActivity.swift`
- Create: `AI Neural Gauge/Workloads/SessionLogScanners.swift`
- Create: `AI Neural Gauge/Workloads/LocalModelClients.swift`
- Create: `AI Neural Gauge/Workloads/BrowserActivityScanner.swift`
- Create: `AI Neural Gauge/Permissions/SourceAvailability.swift`
- Create: `AI Neural Gauge/Permissions/PermissionSettingsLink.swift`
- Create: `AI Neural GaugeTests/WorkloadActivityTests.swift`
- Create: `AI Neural GaugeTests/BrowserActivityTests.swift`
- Create: `AI Neural GaugeTests/SourceAvailabilityTests.swift`
- Modify: `AI Neural Gauge/Monitoring/SnapshotCollector.swift`

**Interfaces:**
- Produces:

```swift
struct WorkloadActivity: Equatable, Sendable
enum SourceAvailability: Equatable, Sendable {
    case available
    case permissionDenied(message: String)
    case unsupported(message: String)
    case failed(message: String)
}
struct WorkloadSample: Equatable, Sendable {
    let activities: [WorkloadActivity]
    let sources: [String: SourceAvailability]
}
```

- [ ] **Step 1: Migrate workload parsing tests and add denial test**

```swift
func testAutomationDenialIsNotReportedAsEmptySuccess() async {
    let scanner = BrowserActivityScanner(commandRunner: { _ in
        throw BrowserScanError.failed("Not authorized to send Apple events")
    })
    let sample = await scanner.scan(now: .fixture)
    XCTAssertTrue(sample.activities.isEmpty)
    XCTAssertEqual(
        sample.availability,
        .permissionDenied(message: "Browser activity requires Automation access.")
    )
}
```

- [ ] **Step 2: Run focused tests and verify RED**

Expected: migrated workload types and availability result do not exist.

- [ ] **Step 3: Port source implementations**

Migrate Codex/Claude session scanning, Ollama/LM Studio loopback clients, and browser tab classification. Keep five-second-or-slower per-source caching. Redact command errors to concise diagnostics and never persist titles, URLs, prompts, or arguments.

- [ ] **Step 4: Implement permission links**

Provide a user-invoked action that opens the relevant Privacy & Security settings pane when a stable URL exists; otherwise open System Settings without pretending to deep-link successfully.

- [ ] **Step 5: Integrate workload samples into snapshots**

Activities contribute to workload presentation; source availability contributes to diagnostics. An unavailable browser source must never render as “No browser AI activity.”

- [ ] **Step 6: Run focused and complete tests**

Expected: all tests pass.

- [ ] **Step 7: Commit**

```bash
git add "AI Neural Gauge/Workloads" "AI Neural Gauge/Permissions" \
  "AI Neural Gauge/Monitoring/SnapshotCollector.swift" "AI Neural GaugeTests"
git commit -m "feat: add workload and permission-aware sampling"
```

---

### Task 6: Add Persisted Settings, Login at Launch, and Alerts

**Files:**
- Create: `AI Neural Gauge/Settings/AppSettings.swift`
- Create: `AI Neural Gauge/Settings/LaunchAtLoginController.swift`
- Create: `AI Neural Gauge/Alerts/AlertThresholds.swift`
- Create: `AI Neural Gauge/Alerts/AlertEvaluator.swift`
- Create: `AI Neural Gauge/Alerts/NotificationController.swift`
- Create: `AI Neural GaugeTests/AppSettingsTests.swift`
- Create: `AI Neural GaugeTests/AlertEvaluatorTests.swift`
- Create: `AI Neural GaugeTests/LaunchAtLoginControllerTests.swift`
- Modify: `AI Neural Gauge/Settings/SettingsView.swift`
- Modify: `AI Neural Gauge/App/AppModel.swift`

**Interfaces:**
- Produces:

```swift
@MainActor final class AppSettings: ObservableObject
protocol LaunchAtLoginControlling { var status: LaunchAtLoginStatus { get }; func setEnabled(_ enabled: Bool) throws }
struct AlertThresholds: Equatable, Sendable
struct AlertState: Equatable, Sendable
enum AlertEvaluator {
    static func evaluate(snapshot: DashboardSnapshot, now: Date, thresholds: AlertThresholds, state: inout AlertState) -> GaugeAlert?
}
```

- [ ] **Step 1: Write failing settings tests**

Test documented defaults and invalid persisted raw values:

```swift
func testInvalidIntervalsFallBackToDefaults() {
    let store = TestDefaults(["acRefreshSeconds": -1, "batteryRefreshSeconds": 0])
    let settings = AppSettings(store: store)
    XCTAssertEqual(settings.acRefreshSeconds, 5)
    XCTAssertEqual(settings.batteryRefreshSeconds, 15)
}
```

- [ ] **Step 2: Write failing sustained-alert tests**

Test that a threshold does not alert immediately, alerts after the sustained duration, does not repeat during cooldown, clears, and can alert after a later recurrence.

- [ ] **Step 3: Run focused tests and verify RED**

Expected: settings and alert types are absent.

- [ ] **Step 4: Implement settings and login controller**

Persist documented preferences. Wrap `SMAppService.mainApp` behind `LaunchAtLoginControlling`. Surface actual `.enabled`, `.disabled`, `.requiresApproval`, and `.failed(message)` states.

- [ ] **Step 5: Implement notification flow**

Request notification permission only in response to the user enabling notifications. Evaluate alerts after successful snapshots. Use a 15-minute default cooldown and reliable-attribution wording.

- [ ] **Step 6: Build the Settings UI**

Create General, Monitoring, and Notifications sections. Disable threshold controls when notifications are off. Show login and notification authorization errors inline.

- [ ] **Step 7: Run focused and complete tests**

Expected: all tests pass.

- [ ] **Step 8: Commit**

```bash
git add "AI Neural Gauge/Settings" "AI Neural Gauge/Alerts" \
  "AI Neural Gauge/App/AppModel.swift" "AI Neural GaugeTests"
git commit -m "feat: add settings login item and alerts"
```

---

### Task 7: Build the Menu-Bar and Full Dashboard Experience

**Files:**
- Create: `AI Neural Gauge/MenuBar/MenuBarLabelView.swift`
- Create: `AI Neural Gauge/MenuBar/CompactStatusView.swift`
- Create: `AI Neural Gauge/Dashboard/HealthSummaryView.swift`
- Create: `AI Neural Gauge/Dashboard/MetricCard.swift`
- Create: `AI Neural Gauge/Dashboard/TrendChartView.swift`
- Create: `AI Neural Gauge/Dashboard/ProcessGroupsView.swift`
- Create: `AI Neural Gauge/Dashboard/AdvancedDiagnosticsView.swift`
- Create: `AI Neural Gauge/Formatting/GaugeFormatter.swift`
- Create: `AI Neural GaugeTests/GaugeFormatterTests.swift`
- Create: `AI Neural GaugeUITests/AINeuralGaugeUITests.swift`
- Modify: `AI Neural Gauge/MenuBar/MenuBarContentView.swift`
- Modify: `AI Neural Gauge/Dashboard/DashboardView.swift`
- Modify: `AI Neural Gauge.xcodeproj/project.pbxproj`

**Interfaces:**
- Consumes: `AppModel`, `DashboardSnapshot`, `HealthAssessment`, `AppSettings`
- Produces: complete menu-bar, dashboard, formatting, accessibility labels, and UI test target

- [ ] **Step 1: Write failing formatter tests**

Cover unavailable, paused, state-only, CPU, and memory labels:

```swift
func testMenuBarCPUUsesWholeMacPercentage() {
    XCTAssertEqual(
        GaugeFormatter.menuBarTitle(state: .normal(""), metric: .cpu, aiCPUPercent: 7.4, aiMemoryBytes: 0),
        "AI 7%"
    )
}

func testUnavailableMetricUsesDashes() {
    XCTAssertEqual(
        GaugeFormatter.menuBarTitle(state: .unavailable, metric: .memory, aiCPUPercent: nil, aiMemoryBytes: nil),
        "AI --"
    )
}
```

- [ ] **Step 2: Run formatter tests and verify RED**

Expected: `GaugeFormatter` does not exist.

- [ ] **Step 3: Implement formatting and compact menu UI**

Show overall state, configured metric, AI CPU/RAM, leading AI app, explanation, power/thermal warning, and actions. Use `openWindow(id: "dashboard")` for Full Dashboard and `openSettings` for Settings. Include Pause/Resume, Refresh Now, and Quit.

- [ ] **Step 4: Implement dashboard hierarchy**

Build the approved order:

1. State and explanation.
2. AI CPU, AI memory, memory pressure, power, and thermal metrics.
3. Leading AI app and workload.
4. Timestamp-based two-minute charts.
5. Expandable app groups.
6. CPU-core and GPU detail.
7. Advanced source/permission diagnostics.

Use semantic SwiftUI controls, system colors/materials, monospaced digits for metrics, and no fixed light/dark colors.

- [ ] **Step 5: Add accessibility and UI smoke tests**

Assign accessibility identifiers:

```text
menu.status
menu.openDashboard
menu.pauseResume
menu.refresh
dashboard.healthSummary
dashboard.processGroups
settings.general
```

UI tests must launch without opening the dashboard, invoke the dashboard action, and verify the health-summary element becomes visible. If menu-bar automation is unreliable in XCTest, use a launch argument that invokes the same explicit dashboard action after launch; do not alter production default behavior.

- [ ] **Step 6: Run unit and UI tests**

```bash
DEVELOPER_DIR="/Users/scott/Downloads/Xcode-beta.app/Contents/Developer" \
xcodebuild test -project "AI Neural Gauge.xcodeproj" -scheme "AI Neural Gauge" \
  -destination "platform=macOS,arch=arm64" \
  -derivedDataPath /tmp/ai-neural-gauge-derived
```

Expected: all unit and UI tests pass.

- [ ] **Step 7: Run accessibility and resizing checks**

Manually verify VoiceOver labels, keyboard navigation, light/dark appearance, reduced motion, and dashboard sizes from 520×600 upward.

- [ ] **Step 8: Commit**

```bash
git add "AI Neural Gauge/MenuBar" "AI Neural Gauge/Dashboard" \
  "AI Neural Gauge/Formatting" "AI Neural GaugeTests" "AI Neural GaugeUITests" \
  "AI Neural Gauge.xcodeproj"
git commit -m "feat: build AI Neural Gauge interface"
```

---

### Task 8: Produce the Pulse Chip Icon and Release Packaging

**Files:**
- Create: `Design/PulseChip.svg`
- Create: `AI Neural Gauge/Assets.xcassets/Contents.json`
- Create: `AI Neural Gauge/Assets.xcassets/AppIcon.appiconset/Contents.json`
- Create: `AI Neural Gauge/Assets.xcassets/AppIcon.appiconset/*.png`
- Create: `AI Neural Gauge/Assets.xcassets/MenuBarPulse.imageset/Contents.json`
- Create: `AI Neural Gauge/Assets.xcassets/MenuBarPulse.imageset/*.pdf`
- Create: `LICENSE`
- Create: `README.md`
- Create: `PRIVACY.md`
- Create: `CONTRIBUTING.md`
- Create: `scripts/build-release.sh`
- Create: `scripts/verify-release.sh`
- Modify: `AI Neural Gauge.xcodeproj/project.pbxproj`
- Modify: `AI Neural Gauge/MenuBar/MenuBarLabelView.swift`

**Interfaces:**
- Produces: complete vector and raster identity assets
- Produces: `dist/AI-Neural-Gauge-0.3.0.zip`
- Consumes: built app and Xcode project settings

- [ ] **Step 1: Generate the approved icon artwork**

Create a vector Pulse Chip source with:

- blue-to-violet rounded-square background;
- white processor outline;
- white resource pulse crossing the chip;
- no text, letters, or “BETA” badge;
- safe margins appropriate for the macOS icon mask.

Export required 16, 32, 64, 128, 256, 512, and 1024 pixel PNG variants. Create a monochrome template PDF containing only the simplified chip and pulse strokes.

- [ ] **Step 2: Validate assets before integration**

Inspect the 1024px icon and menu glyph at 16pt and 18pt in light and dark appearances. Confirm the menu glyph has no gradient or baked background and remains readable at 1× and 2×.

- [ ] **Step 3: Integrate assets and build**

Set `ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon`. Use the template image in `MenuBarLabelView` and preserve state through accompanying text/color-independent accessibility labels.

- [ ] **Step 4: Add documentation**

README sections:

- What AI Neural Gauge answers.
- Screenshot and feature list.
- Requirements and Xcode 27 beta 4 build command.
- Privacy and local data sources.
- Automation/notification permission setup.
- Development, tests, release build, and known telemetry limitations.

`PRIVACY.md` must state there is no telemetry and describe `ps`, Mach/IOKit, `ioreg`, loopback services, active browser titles/URLs, and local AI session logs. `CONTRIBUTING.md` must require tests and prohibit personal absolute paths.

- [ ] **Step 5: Implement release scripts**

`build-release.sh` must:

1. Require or default `DEVELOPER_DIR` to the verified beta path.
2. Assert `xcodebuild -version` includes `Xcode 27.0` and `27A5228h`.
3. Run tests.
4. Archive an arm64 Release build.
5. Copy the app into a clean staging directory.
6. Create `dist/AI-Neural-Gauge-0.3.0.zip`.

`verify-release.sh` must verify bundle identifier, display name, version, arm64 architecture, icon presence, `LSUIElement`, code signature validity, and absence of personal `/Users/...` paths in plist/text resources.

- [ ] **Step 6: Run complete release verification**

```bash
DEVELOPER_DIR="/Users/scott/Downloads/Xcode-beta.app/Contents/Developer" \
scripts/build-release.sh

scripts/verify-release.sh \
  "dist/AI-Neural-Gauge-0.3.0/AI Neural Gauge.app"
```

Expected: tests pass, app verifies as arm64 version 0.3.0, and the ZIP is produced.

- [ ] **Step 7: Commit**

```bash
git add "Design" "AI Neural Gauge/Assets.xcassets" "AI Neural Gauge/MenuBar/MenuBarLabelView.swift" \
  "AI Neural Gauge.xcodeproj" "LICENSE" "README.md" "PRIVACY.md" "CONTRIBUTING.md" "scripts"
git commit -m "release: package AI Neural Gauge 0.3.0"
```

---

### Task 9: Final Verification and Shareable Repository Audit

**Files:**
- Modify only files required to resolve verification failures.

**Interfaces:**
- Consumes: complete v0.3 repository
- Produces: verified commit ready to connect to a remote Git host

- [ ] **Step 1: Read the verification-before-completion skill**

Follow `superpowers:verification-before-completion` before making any completion claim.

- [ ] **Step 2: Verify a clean checkout state**

```bash
git status --short
git log --oneline --decorate -10
rg -n "/Users/scott|/Users/scottray|Claude Code|ai-resource-monitor" \
  --glob '!docs/superpowers/**' --glob '!.git/**' .
```

Expected: clean worktree and no personal/stale paths in product or contributor files.

- [ ] **Step 3: Run the full test and release suite from clean Derived Data**

```bash
rm -rf /tmp/ai-neural-gauge-final-derived
DEVELOPER_DIR="/Users/scott/Downloads/Xcode-beta.app/Contents/Developer" \
xcodebuild test -project "AI Neural Gauge.xcodeproj" -scheme "AI Neural Gauge" \
  -destination "platform=macOS,arch=arm64" \
  -derivedDataPath /tmp/ai-neural-gauge-final-derived

DEVELOPER_DIR="/Users/scott/Downloads/Xcode-beta.app/Contents/Developer" \
scripts/build-release.sh
```

Expected: all tests and packaging complete successfully.

- [ ] **Step 4: Perform the final launch checklist**

- No Dock icon and no automatic window.
- Menu-bar state updates.
- Full Dashboard opens only on request.
- Pause/Resume and Refresh Now work.
- Settings persist after relaunch.
- AC/battery cadence changes.
- Permission denial has visible diagnostics.
- Notifications are requested only after opt-in.
- Icon renders correctly in Finder, menu bar, and About metadata.

- [ ] **Step 5: Audit repository sharing readiness**

Confirm MIT license, privacy documentation, contributor steps, no credentials, no build artifacts, and no user-specific configuration. Do not create or publish a remote repository until the user names the Git hosting destination and visibility.

- [ ] **Step 6: Commit verification-only fixes if needed**

```bash
git add <verified-files-only>
git commit -m "fix: resolve final release verification issues"
```

If no changes were needed, do not create an empty commit.
