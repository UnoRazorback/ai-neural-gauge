# AI Neural Gauge v0.3.1 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the v0.3.1 beta refinement release with truthful metric provenance, normalized local-backend states, three configurable menu-bar modes, and actionable suppressible alerts.

**Architecture:** Add explicit presentation models at the existing monitoring and workload boundaries, then render those models from SwiftUI without parsing or inference inside views. Keep persistence in `AppSettings`, policy in pure evaluators, and network behavior in the current loopback-only samplers. Preserve the existing Xcode target layout by extending focused existing files rather than introducing project-file churn.

**Tech Stack:** Swift 6 language mode, SwiftUI `MenuBarExtra`, Combine, XCTest/XCUITest, Xcode 27 beta 4 (`27A5228h`), macOS 13+, Apple silicon arm64.

## Global Constraints

- Marketing version is `0.3.1`; build number is `4`; first release candidate is `v0.3.1-beta.1`.
- Build and verify with `/Users/scott/Downloads/Xcode-beta.app`, not the system-default Xcode 26.6.
- Deployment target remains macOS 13.0 and architecture remains Apple silicon `arm64`.
- Launch remains silent: no Dock icon and no automatic dashboard or Settings window.
- No third-party runtime dependency, remote discovery, non-loopback polling, analytics, crash reporting, or persistent metric history.
- Never persist or transmit prompts, completions, browser titles, URLs, arbitrary process arguments, model contents, or session-log contents.
- Scheduled Ollama and LM Studio polling retains the 15-second minimum; forced manual refresh remains immediate and in-flight requests remain coalesced.
- Unavailable values render as unavailable or `--`, never as zero; stale values remain explicitly stale.
- Active inference is reported only from explicit backend evidence. Loaded models without that evidence remain loaded, not active.
- UI tests must be signed. Do not pass `CODE_SIGNING_ALLOWED=NO` to a command that includes `AI Neural GaugeUITests`; macOS 27 kills an unsigned XCTest runner before bootstrap.
- Do not publish a release, create a GitHub tag, or change external feedback records without Scott's approval.

## Baseline evidence

On 2026-08-07, the signed complete suite passed under Xcode 27 beta 4:

```text
AI Neural GaugeTests: 111 passed, 0 failed
AI Neural GaugeUITests: 2 passed, 0 failed
```

Use this shared command prefix in every task:

```bash
export DEVELOPER_DIR='/Users/scott/Downloads/Xcode-beta.app/Contents/Developer'
```

---

### Task 1: Metric provenance model and dashboard presentation

**Files:**
- Modify: `AI Neural Gauge/Monitoring/Models.swift`
- Modify: `AI Neural Gauge/Dashboard/MetricCard.swift`
- Modify: `AI Neural Gauge/Dashboard/DashboardView.swift`
- Modify: `AI Neural Gauge/Dashboard/AdvancedDiagnosticsView.swift`
- Test: `AI Neural GaugeTests/GaugeFormatterTests.swift`

**Interfaces:**
- Consumes: existing `DashboardSnapshot`, metric-card inputs, and source keys.
- Produces: `MetricProvenance`, `DiagnosticMetric`, `ProvenanceBadge`, and explicit provenance on every dashboard metric/source row.

- [ ] **Step 1: Write failing provenance behavior tests**

Add tests with hand-derived expectations:

```swift
func testDiagnosticMetricsExposeTruthfulProvenance() {
    XCTAssertEqual(DiagnosticMetric.aiCPU.provenance, .macOSSampled)
    XCTAssertEqual(DiagnosticMetric.memoryPressure.provenance, .macOSSampled)
    XCTAssertEqual(DiagnosticMetric.ollamaModel.provenance, .backendReported)
    XCTAssertEqual(DiagnosticMetric.processClassification.provenance, .estimated)
}

func testProvenanceHasConciseAndAccessibleDescriptions() {
    XCTAssertEqual(MetricProvenance.backendReported.title, "Backend reported")
    XCTAssertEqual(
        MetricProvenance.macOSSampled.helpText,
        "Sampled locally from macOS APIs or system tools."
    )
    XCTAssertEqual(
        MetricProvenance.estimated.accessibilityDescription,
        "Estimated from local evidence; not directly reported"
    )
}
```

- [ ] **Step 2: Run the focused test and verify RED**

```bash
DEVELOPER_DIR="$DEVELOPER_DIR" xcodebuild test \
  -project 'AI Neural Gauge.xcodeproj' \
  -scheme 'AI Neural Gauge' \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ai-neural-gauge-v031-task1 \
  CODE_SIGNING_ALLOWED=NO \
  -only-testing:'AI Neural GaugeTests/GaugeFormatterTests'
```

Expected: compile failure because `DiagnosticMetric` and `MetricProvenance` do not exist.

- [ ] **Step 3: Implement the minimal provenance model**

Add these interfaces to `Models.swift`, completing every listed case with a literal mapping:

```swift
public enum MetricProvenance: String, Equatable, Sendable {
    case macOSSampled
    case backendReported
    case estimated

    public var title: String {
        switch self {
        case .macOSSampled: "macOS sampled"
        case .backendReported: "Backend reported"
        case .estimated: "Estimated"
        }
    }

    public var accessibilityDescription: String {
        switch self {
        case .macOSSampled: "Sampled locally from macOS"
        case .backendReported: "Reported by the local AI backend"
        case .estimated: "Estimated from local evidence; not directly reported"
        }
    }

    public var helpText: String {
        switch self {
        case .macOSSampled: "Sampled locally from macOS APIs or system tools."
        case .backendReported: "Reported by a supported loopback AI backend."
        case .estimated: "Inferred from local evidence and not directly reported."
        }
    }
}

public enum DiagnosticMetric: String, CaseIterable, Sendable {
    case aiCPU, aiMemory, systemCPU, memoryPressure, swap, power, lowPowerMode
    case thermal, perCoreCPU, gpu, processClassification, browserClassification
    case codexSession, claudeSession, ollamaModel, lmStudioModel

    public var provenance: MetricProvenance {
        switch self {
        case .ollamaModel, .lmStudioModel: .backendReported
        case .processClassification, .browserClassification, .codexSession, .claudeSession: .estimated
        default: .macOSSampled
        }
    }
}
```

- [ ] **Step 4: Run the focused test and verify GREEN**

Run the Step 2 command. Expected: `GaugeFormatterTests` passes.

- [ ] **Step 5: Add provenance badges to real UI consumers**

Extend `MetricCard` with a required `provenance: MetricProvenance`, include a small secondary badge, and include provenance in its accessibility label:

```swift
struct ProvenanceBadge: View {
    let provenance: MetricProvenance

    var body: some View {
        Text(provenance.title)
            .font(.caption2.weight(.medium))
            .foregroundStyle(.secondary)
            .help(provenance.helpText)
            .accessibilityLabel(provenance.accessibilityDescription)
    }
}
```

Pass `.macOSSampled` for AI CPU, AI memory, memory pressure, power, thermal, CPU-core, and GPU values. In `AdvancedDiagnosticsView`, map `ollama` and `lmStudio` to `.backendReported`, browser/Codex/Claude classifications to `.estimated`, and macOS samplers to `.macOSSampled`.

- [ ] **Step 6: Run the unit suite and inspect the dashboard build**

```bash
DEVELOPER_DIR="$DEVELOPER_DIR" xcodebuild test \
  -project 'AI Neural Gauge.xcodeproj' \
  -scheme 'AI Neural Gauge' \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ai-neural-gauge-v031-task1 \
  CODE_SIGNING_ALLOWED=NO \
  -only-testing:'AI Neural GaugeTests'
```

Expected: all unit tests pass and every `MetricCard` call compiles with explicit provenance.

- [ ] **Step 7: Commit Task 1**

```bash
git add 'AI Neural Gauge/Monitoring/Models.swift' \
  'AI Neural Gauge/Dashboard/MetricCard.swift' \
  'AI Neural Gauge/Dashboard/DashboardView.swift' \
  'AI Neural Gauge/Dashboard/AdvancedDiagnosticsView.swift' \
  'AI Neural GaugeTests/GaugeFormatterTests.swift'
git commit -m 'feat: label diagnostic metric provenance'
```

---

### Task 2: Normalize local-backend states and preserve bounded stale evidence

**Files:**
- Modify: `AI Neural Gauge/Permissions/SourceAvailability.swift`
- Modify: `AI Neural Gauge/Workloads/LocalModelClients.swift`
- Modify: `AI Neural Gauge/Monitoring/Models.swift`
- Modify: `AI Neural Gauge/Monitoring/SnapshotCollector.swift`
- Test: `AI Neural GaugeTests/WorkloadActivityTests.swift`
- Test: `AI Neural GaugeTests/SourceAvailabilityTests.swift`
- Test: `AI Neural GaugeTests/SnapshotCollectorTests.swift`

**Interfaces:**
- Consumes: `LocalModelSourceSample`, backend parsers, `WorkloadSourceSampler`, and `WorkloadSample`.
- Produces: `LocalBackendKind`, `LocalBackendStatus`, `LocalBackendState`, `WorkloadSample.backendStates`, and `DashboardSnapshot.localBackendStates`.

- [ ] **Step 1: Write failing parser and truthfulness tests**

Add literal fixtures that prove the distinction between idle, loaded, unavailable activity, and disconnected:

```swift
func testOllamaLoadedModelIsNotClaimedAsActive() {
    let client = OllamaStatusClient(responseLoader: { _ in
        .response(statusCode: 200, data: Data(#"{"models":[{"name":"qwen","size_vram":8}]}"#.utf8))
    })

    let sample = client.sample(now: Date(timeIntervalSince1970: 100))

    XCTAssertEqual(sample.backendState.status, .loaded)
    XCTAssertEqual(sample.backendState.model, "qwen")
    XCTAssertEqual(sample.backendState.provenance, .backendReported)
}

func testHealthyEmptyBackendIsIdle() {
    let client = LMStudioStatusClient(responseLoader: { _ in
        .response(statusCode: 200, data: Data(#"{"data":[]}"#.utf8))
    })
    XCTAssertEqual(client.sample(now: .fixture).backendState.status, .idle)
}

func testTransportFailureIsDisconnectedNotIdle() {
    let client = OllamaStatusClient(responseLoader: { _ in .transportFailure })
    XCTAssertEqual(client.sample(now: .fixture).backendState.status, .disconnected)
}

func testRespondingBackendWithoutActivityCapabilityIsUnavailableNotActive() {
    let client = LMStudioStatusClient(responseLoader: { _ in
        .response(statusCode: 200, data: Data(#"{"data":[{"id":"qwen"}]}"#.utf8))
    })
    XCTAssertEqual(client.sample(now: .fixture).backendState.status, .activityUnavailable)
}
```

- [ ] **Step 2: Run parser tests and verify RED**

```bash
DEVELOPER_DIR="$DEVELOPER_DIR" xcodebuild test \
  -project 'AI Neural Gauge.xcodeproj' -scheme 'AI Neural Gauge' \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ai-neural-gauge-v031-task2 \
  CODE_SIGNING_ALLOWED=NO \
  -only-testing:'AI Neural GaugeTests/WorkloadActivityTests'
```

Expected: compile failure because the backend-state API and timestamped `sample(now:)` do not exist.

- [ ] **Step 3: Implement normalized backend-state interfaces**

Add these exact shapes in `SourceAvailability.swift`:

```swift
public enum LocalBackendKind: String, Equatable, Sendable {
    case ollama = "Ollama"
    case lmStudio = "LM Studio"
}

public enum LocalBackendStatus: String, Equatable, Sendable {
    case active
    case loaded
    case idle
    case disconnected
    case activityUnavailable
}

public struct LocalBackendState: Equatable, Sendable {
    public let backend: LocalBackendKind
    public let status: LocalBackendStatus
    public let model: String?
    public let provenance: MetricProvenance
    public let sampledAt: Date
    public let isStale: Bool
    public let failureMessage: String?
}
```

Extend `LocalModelSourceSample` with `backendState`, add timestamped `sample(now:)` methods to both clients, and ensure current Ollama/LM Studio payloads produce only `.loaded`, `.idle`, `.disconnected`, or `.activityUnavailable`. Do not synthesize `.active` from model residency or process CPU.

Provide these constructors so tests and samplers use one failure/idle contract:

```swift
static func failed(backend: LocalBackendKind, message: String, sampledAt: Date) -> LocalModelSourceSample
static func idle(backend: LocalBackendKind, sampledAt: Date) -> LocalModelSourceSample
```

- [ ] **Step 4: Run parser tests and verify GREEN**

Run the Step 2 command. Expected: all `WorkloadActivityTests` pass.

- [ ] **Step 5: Write failing stale-transition tests**

Add a test that supplies one successful state and then a failed state 28 seconds later:

```swift
func testRecentSuccessfulBackendStateSurvivesFailureAsStale() async {
    let sequence = LockedSampleSequence([
        LocalModelSourceSample(
            activities: [], availability: .available,
            backendState: LocalBackendState(
                backend: .ollama, status: .loaded, model: "qwen",
                provenance: .backendReported,
                sampledAt: Date(timeIntervalSince1970: 100),
                isStale: false, failureMessage: nil
            )
        ),
        LocalModelSourceSample.failed(
            backend: .ollama,
            message: "Local endpoint could not be reached.",
            sampledAt: Date(timeIntervalSince1970: 128)
        )
    ])
    let sampler = WorkloadSourceSampler(
        browser: BrowserActivityScanner(commandRunner: { _ in "[]" }),
        ollamaSample: { sequence.next() },
        lmStudioSample: {
            LocalModelSourceSample.idle(backend: .lmStudio, sampledAt: Date(timeIntervalSince1970: 100))
        }
    )

    _ = await sampler.sample(now: Date(timeIntervalSince1970: 100), forceLocalModels: true)
    let failed = await sampler.sample(now: Date(timeIntervalSince1970: 128), forceLocalModels: true)

    let state = try XCTUnwrap(failed.backendStates.first { $0.backend == .ollama })
    XCTAssertEqual(state.status, .loaded)
    XCTAssertTrue(state.isStale)
    XCTAssertEqual(state.failureMessage, "Local endpoint could not be reached.")
}

func testStaleBackendEvidenceExpiresAfterTwoMinutes() async {
    let sequence = LockedSampleSequence([
        LocalModelSourceSample(
            activities: [], availability: .available,
            backendState: LocalBackendState(
                backend: .ollama, status: .loaded, model: "qwen",
                provenance: .backendReported,
                sampledAt: Date(timeIntervalSince1970: 100),
                isStale: false, failureMessage: nil
            )
        ),
        LocalModelSourceSample.failed(
            backend: .ollama,
            message: "Local endpoint could not be reached.",
            sampledAt: Date(timeIntervalSince1970: 221)
        )
    ])
    let sampler = WorkloadSourceSampler(
        browser: BrowserActivityScanner(commandRunner: { _ in "[]" }),
        ollamaSample: { sequence.next() },
        lmStudioSample: {
            LocalModelSourceSample.idle(backend: .lmStudio, sampledAt: Date(timeIntervalSince1970: 100))
        }
    )
    _ = await sampler.sample(now: Date(timeIntervalSince1970: 100), forceLocalModels: true)
    let sample = await sampler.sample(
        now: Date(timeIntervalSince1970: 221),
        forceLocalModels: true
    )
    let state = try XCTUnwrap(sample.backendStates.first { $0.backend == .ollama })
    XCTAssertEqual(state.status, .disconnected)
    XCTAssertNil(state.model)
    XCTAssertFalse(state.isStale)
}
```

Implement `LockedSampleSequence.next()` in the test file with `NSLock`, remove
and return the first stored sample, and fail loudly if the sequence is empty.
Do not add production cleanup APIs for the test.

- [ ] **Step 6: Run stale-transition tests and verify RED**

```bash
DEVELOPER_DIR="$DEVELOPER_DIR" xcodebuild test \
  -project 'AI Neural Gauge.xcodeproj' -scheme 'AI Neural Gauge' \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ai-neural-gauge-v031-task2 \
  CODE_SIGNING_ALLOWED=NO \
  -only-testing:'AI Neural GaugeTests/SourceAvailabilityTests'
```

Expected: compile failure because `WorkloadSample.backendStates` and stale retention do not exist.

- [ ] **Step 7: Implement bounded stale retention and snapshot propagation**

Extend `WorkloadSample` and `DashboardSnapshot` with `[LocalBackendState]`. In `WorkloadSourceSampler`, retain the last successful state per backend for at most 120 seconds. On failure inside the window, copy the previous status/model/sample timestamp, set `isStale = true`, and attach the current failure message. After 120 seconds, emit a fresh `.disconnected` state without the old model. Preserve the existing 15-second floor, forced refresh, and coalescing branches unchanged.

In `SnapshotCollector`, forward `workloadValue.backendStates` and derive the legacy `hasActiveLocalModel` compatibility flag from `.active` or `.loaded`, not from the word “active” in display copy. Also carry `processMetricsSampledAt: Date?` in `DashboardSnapshot`: set it to the current collection time after a successful process sample, retain the last successful time for stale metrics, and set it to `nil` when no process sample has ever succeeded.

- [ ] **Step 8: Run backend, snapshot, and polling tests**

```bash
DEVELOPER_DIR="$DEVELOPER_DIR" xcodebuild test \
  -project 'AI Neural Gauge.xcodeproj' -scheme 'AI Neural Gauge' \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ai-neural-gauge-v031-task2 \
  CODE_SIGNING_ALLOWED=NO \
  -only-testing:'AI Neural GaugeTests/WorkloadActivityTests' \
  -only-testing:'AI Neural GaugeTests/SourceAvailabilityTests' \
  -only-testing:'AI Neural GaugeTests/SnapshotCollectorTests'
```

Expected: all selected tests pass, including the unchanged polling-floor and coalescing tests.

- [ ] **Step 9: Commit Task 2**

```bash
git add 'AI Neural Gauge/Permissions/SourceAvailability.swift' \
  'AI Neural Gauge/Workloads/LocalModelClients.swift' \
  'AI Neural Gauge/Monitoring/Models.swift' \
  'AI Neural Gauge/Monitoring/SnapshotCollector.swift' \
  'AI Neural GaugeTests/WorkloadActivityTests.swift' \
  'AI Neural GaugeTests/SourceAvailabilityTests.swift' \
  'AI Neural GaugeTests/SnapshotCollectorTests.swift'
git commit -m 'feat: report truthful local backend states'
```

---

### Task 3: Add Minimal, Compact, and Diagnostic menu-bar modes

**Files:**
- Modify: `AI Neural Gauge/Settings/AppSettings.swift`
- Modify: `AI Neural Gauge/Settings/SettingsView.swift`
- Modify: `AI Neural Gauge/Formatting/GaugeFormatter.swift`
- Modify: `AI Neural Gauge/MenuBar/MenuBarLabelView.swift`
- Test: `AI Neural GaugeTests/AppSettingsTests.swift`
- Test: `AI Neural GaugeTests/GaugeFormatterTests.swift`

**Interfaces:**
- Consumes: `AppSettingsStore`, `MenuBarMetric`, process availability, and existing menu-bar label state.
- Produces: `MenuBarDisplayMode`, a CPU/memory-only compact metric, migration to Compact + AI memory, and deterministic mode formatting.

- [ ] **Step 1: Write failing settings migration tests**

```swift
func testMenuBarDefaultsToCompactMemory() {
    let settings = AppSettings(store: TestDefaults())
    XCTAssertEqual(settings.menuBarDisplayMode, .compact)
    XCTAssertEqual(settings.menuBarMetric, .aiMemory)
}

func testLegacyStateMetricMigratesToCompactMemoryWithoutResettingOtherSettings() {
    let settings = AppSettings(store: TestDefaults([
        "menuBarMetric": "state",
        "batteryRefreshSeconds": 30
    ]))
    XCTAssertEqual(settings.menuBarDisplayMode, .compact)
    XCTAssertEqual(settings.menuBarMetric, .aiMemory)
    XCTAssertEqual(settings.batteryRefreshSeconds, 30)
}

func testInvalidDisplayModeFallsBackToCompact() {
    let settings = AppSettings(store: TestDefaults(["menuBarDisplayMode": "wide-open"]))
    XCTAssertEqual(settings.menuBarDisplayMode, .compact)
}
```

- [ ] **Step 2: Run settings tests and verify RED**

Use the unit-only command with `-only-testing:'AI Neural GaugeTests/AppSettingsTests'`. Expected: compile failure because `menuBarDisplayMode` is missing.

- [ ] **Step 3: Implement settings model and migration**

Use these exact persisted raw values:

```swift
public enum MenuBarDisplayMode: String, CaseIterable, Equatable, Sendable {
    case minimal
    case compact
    case diagnostic
}

public enum MenuBarMetric: String, CaseIterable, Equatable, Sendable {
    case aiCPU
    case aiMemory
}
```

Add `@Published var menuBarDisplayMode`, persist it under `menuBarDisplayMode`, default missing/invalid values to `.compact`, and map the legacy `menuBarMetric == "state"` to `.aiMemory`. Do not rewrite or clear any unrelated key.

- [ ] **Step 4: Run settings tests and verify GREEN**

Run the Step 2 command. Expected: `AppSettingsTests` passes.

- [ ] **Step 5: Write failing mode-formatting tests**

```swift
func testMinimalModeUsesNoText() {
    XCTAssertEqual(GaugeFormatter.menuBarTitle(mode: .minimal, metric: .aiMemory,
        aiCPUPercent: 18, aiMemoryBytes: 3_200_000_000,
        processMetricAvailability: .available, isPaused: false), "")
}

func testCompactMemoryIsTheApprovedDefaultPresentation() {
    XCTAssertEqual(GaugeFormatter.menuBarTitle(mode: .compact, metric: .aiMemory,
        aiCPUPercent: 18, aiMemoryBytes: 3_200_000_000,
        processMetricAvailability: .available, isPaused: false), "3.2 GB")
}

func testDiagnosticShowsBothMetrics() {
    XCTAssertEqual(GaugeFormatter.menuBarTitle(mode: .diagnostic, metric: .aiMemory,
        aiCPUPercent: 18, aiMemoryBytes: 3_200_000_000,
        processMetricAvailability: .available, isPaused: false), "18% · 3.2 GB")
}

func testStaleAndUnavailableAreExplicit() {
    XCTAssertEqual(GaugeFormatter.menuBarTitle(mode: .compact, metric: .aiMemory,
        aiCPUPercent: 18, aiMemoryBytes: 3_200_000_000,
        processMetricAvailability: .stale(message: "timeout"), isPaused: false), "3.2 GB stale")
    XCTAssertEqual(GaugeFormatter.menuBarTitle(mode: .diagnostic, metric: .aiMemory,
        aiCPUPercent: nil, aiMemoryBytes: nil,
        processMetricAvailability: .unavailable(message: "ps failed"), isPaused: false), "--")
}

func testPausedModeKeepsValueButCallsOutPause() {
    XCTAssertEqual(GaugeFormatter.menuBarTitle(mode: .compact, metric: .aiMemory,
        aiCPUPercent: 18, aiMemoryBytes: 3_200_000_000,
        processMetricAvailability: .available, isPaused: true), "3.2 GB paused")
}

func testAccessibilityIncludesStaleAgeAndProvenance() {
    XCTAssertEqual(
        GaugeFormatter.menuBarAccessibilityDescription(
            title: "3.2 GB stale", stateTitle: "Normal",
            metricAgeSeconds: 28, provenance: .macOSSampled
        ),
        "AI Neural Gauge, Normal, 3.2 GB stale, last sampled 28 seconds ago, Sampled locally from macOS"
    )
}
```

- [ ] **Step 6: Run formatter tests and verify RED**

Use the unit-only command with `-only-testing:'AI Neural GaugeTests/GaugeFormatterTests'`. Expected: compile failure for the new formatter signature.

- [ ] **Step 7: Implement formatting and SwiftUI controls**

Replace `GaugeFormatter.menuBarTitle` with the tested signature and add the tested `menuBarAccessibilityDescription` formatter. In `MenuBarLabelView`, always show the Pulse Chip and show `Text(title)` only when the returned title is nonempty. Calculate stale age from `snapshot.processMetricsSampledAt` and the current snapshot timestamp. Include mode, freshness, pause state, selected value, age, and provenance in the combined accessibility label.

In Settings, add a `Picker("Menu-bar detail", ...)` with Minimal, Compact, and Diagnostic. Show `Picker("Compact metric", ...)` only when mode is Compact. Use the labels **AI CPU** and **AI memory**.

- [ ] **Step 8: Run settings, formatter, and full unit tests**

Run all unit tests with `CODE_SIGNING_ALLOWED=NO`. Expected: all unit tests pass.

- [ ] **Step 9: Commit Task 3**

```bash
git add 'AI Neural Gauge/Settings/AppSettings.swift' \
  'AI Neural Gauge/Settings/SettingsView.swift' \
  'AI Neural Gauge/Formatting/GaugeFormatter.swift' \
  'AI Neural Gauge/MenuBar/MenuBarLabelView.swift' \
  'AI Neural GaugeTests/AppSettingsTests.swift' \
  'AI Neural GaugeTests/GaugeFormatterTests.swift'
git commit -m 'feat: add configurable menu bar detail modes'
```

---

### Task 4: Render backend state and provenance in the popover and dashboard

**Files:**
- Modify: `AI Neural Gauge/MenuBar/CompactStatusView.swift`
- Modify: `AI Neural Gauge/Dashboard/DashboardView.swift`
- Modify: `AI Neural Gauge/Dashboard/AdvancedDiagnosticsView.swift`
- Test: `AI Neural GaugeTests/WorkloadActivityTests.swift`
- Test: `AI Neural GaugeTests/SnapshotCollectorTests.swift`

**Interfaces:**
- Consumes: `DashboardSnapshot.localBackendStates` and `MetricProvenance`.
- Produces: a deterministic `LocalBackendState.displayText(now:)`, one popover status row, dashboard backend rows, and stale/failure context.

- [ ] **Step 1: Write failing display behavior tests**

```swift
func testLoadedStateDoesNotSayActive() {
    let timestamp = Date(timeIntervalSince1970: 1_700_000_000)
    let state = LocalBackendState(
        backend: .ollama, status: .loaded, model: "qwen",
        provenance: .backendReported, sampledAt: timestamp,
        isStale: false, failureMessage: nil
    )
    XCTAssertEqual(state.displayText(now: timestamp), "Loaded · qwen · activity unavailable")
}

func testStaleStateShowsAgeAndCurrentFailure() {
    let timestamp = Date(timeIntervalSince1970: 1_700_000_000)
    let state = LocalBackendState(
        backend: .ollama, status: .loaded, model: "qwen",
        provenance: .backendReported, sampledAt: timestamp,
        isStale: true, failureMessage: "backend disconnected"
    )
    XCTAssertEqual(
        state.displayText(now: timestamp.addingTimeInterval(28)),
        "Loaded · qwen · 28s ago · backend disconnected"
    )
}
```

- [ ] **Step 2: Run display tests and verify RED**

Run `WorkloadActivityTests`. Expected: compile failure because `displayText(now:)` is missing.

- [ ] **Step 3: Implement deterministic backend display text**

Add `displayTitle`, `displayText(now:)`, and `accessibilityDescription(now:)` to `LocalBackendState`. Format age as seconds below 60, whole minutes below one hour, and whole hours afterward. Use safe backend/model values already present in the normalized state.

- [ ] **Step 4: Run display tests and verify GREEN**

Run `WorkloadActivityTests`. Expected: pass.

- [ ] **Step 5: Integrate the real SwiftUI surfaces**

In `CompactStatusView`, render the first available backend as a full-width row beneath Leading/Mac with backend name, display text, and a Backend reported badge. If both backends are disconnected, show one concise “Local backends disconnected” row.

In `DashboardView`, replace the local-model activity guess with normalized backend rows. In `AdvancedDiagnosticsView`, show backend status beside availability and preserve permission/failure diagnostics without duplicate messages. Add accessibility identifiers `menu.backendState` and `dashboard.backendStates`.

- [ ] **Step 6: Run unit tests and signed existing UI tests**

```bash
DEVELOPER_DIR="$DEVELOPER_DIR" xcodebuild test \
  -project 'AI Neural Gauge.xcodeproj' -scheme 'AI Neural Gauge' \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ai-neural-gauge-v031-task4
```

Expected: all unit and UI tests pass. This command is signed; do not add `CODE_SIGNING_ALLOWED=NO`.

- [ ] **Step 7: Commit Task 4**

```bash
git add 'AI Neural Gauge/MenuBar/CompactStatusView.swift' \
  'AI Neural Gauge/Dashboard/DashboardView.swift' \
  'AI Neural Gauge/Dashboard/AdvancedDiagnosticsView.swift' \
  'AI Neural GaugeTests/WorkloadActivityTests.swift' \
  'AI Neural GaugeTests/SnapshotCollectorTests.swift'
git commit -m 'feat: show normalized backend status'
```

---

### Task 5: Structured alerts and one-hour per-kind suppression

**Files:**
- Modify: `AI Neural Gauge/Alerts/AlertThresholds.swift`
- Modify: `AI Neural Gauge/Alerts/AlertEvaluator.swift`
- Modify: `AI Neural Gauge/Alerts/NotificationController.swift`
- Modify: `AI Neural Gauge/Settings/AppSettings.swift`
- Modify: `AI Neural Gauge/Settings/SettingsView.swift`
- Modify: `AI Neural Gauge/App/AppModel.swift`
- Modify: `AI Neural Gauge/MenuBar/CompactStatusView.swift`
- Modify: `AI Neural Gauge/MenuBar/MenuBarContentView.swift`
- Modify: `AI Neural Gauge/Dashboard/DashboardView.swift`
- Test: `AI Neural GaugeTests/AlertEvaluatorTests.swift`
- Test: `AI Neural GaugeTests/AppSettingsTests.swift`
- Test: `AI Neural GaugeTests/AppShellTests.swift`
- Test: `AI Neural GaugeTests/NotificationControllerTests.swift`

**Interfaces:**
- Consumes: `GaugeAlertKind`, thresholds, cooldown state, `AppSettingsStore`, and `AppModel.lastAlert`.
- Produces: `GaugeAlertSeverity`, structured `GaugeAlert`, persisted suppression expirations, `AppModel.muteAlert`, and shared alert actions in popover/dashboard.

- [ ] **Step 1: Write failing structured-alert tests**

```swift
func testSustainedMemoryAlertExplainsConditionAndAction() {
    var state = AlertState()
    let thresholds = AlertThresholds(aiMemoryBytes: 4_000_000_000, aiMemorySustainedSeconds: 60)
    let start = Date(timeIntervalSince1970: 100)
    _ = AlertEvaluator.evaluate(snapshot: .alertFixture(aiMemoryBytes: 5_000_000_000),
        now: start, thresholds: thresholds, state: &state)
    let alert = AlertEvaluator.evaluate(snapshot: .alertFixture(aiMemoryBytes: 5_000_000_000),
        now: start.addingTimeInterval(60), thresholds: thresholds, state: &state)

    XCTAssertEqual(alert?.severity, .warning)
    XCTAssertEqual(alert?.condition, "AI memory remained above 4.0 GB for 1 minute.")
    XCTAssertEqual(alert?.suggestedAction, "Close an unused model or reduce workload size if memory pressure or swap is rising.")
    XCTAssertNotNil(alert?.correlationNote)
}
```

- [ ] **Step 2: Run alert tests and verify RED**

Run `AlertEvaluatorTests`. Expected: compile failure because structured fields do not exist.

- [ ] **Step 3: Implement structured alert values**

Use this public shape:

```swift
public enum GaugeAlertSeverity: String, Equatable, Sendable {
    case warning
    case critical
}

public struct GaugeAlert: Equatable, Sendable {
    public let kind: GaugeAlertKind
    public let severity: GaugeAlertSeverity
    public let title: String
    public let condition: String
    public let correlationNote: String?
    public let suggestedAction: String

    public var notificationBody: String {
        [condition, correlationNote, suggestedAction].compactMap { $0 }.joined(separator: " ")
    }
}
```

Have `NotificationController` use `notificationBody`. Keep sustained duration and cooldown behavior unchanged.

- [ ] **Step 4: Run alert and notification tests and verify GREEN**

Run `AlertEvaluatorTests` and `NotificationControllerTests`. Expected: pass.

- [ ] **Step 5: Write failing suppression persistence tests**

```swift
func testMuteSuppressesOnlyOneKindForOneHourAndSurvivesReload() {
    let store = TestDefaults()
    let start = Date(timeIntervalSince1970: 1_000)
    var settings = AppSettings(store: store)
    settings.muteAlert(.aiCPU, until: start.addingTimeInterval(3_600))
    settings = AppSettings(store: store)

    XCTAssertTrue(settings.isAlertSuppressed(.aiCPU, at: start.addingTimeInterval(3_599)))
    XCTAssertFalse(settings.isAlertSuppressed(.aiMemory, at: start.addingTimeInterval(3_599)))
    XCTAssertFalse(settings.isAlertSuppressed(.aiCPU, at: start.addingTimeInterval(3_600)))
    XCTAssertTrue(settings.activeAlertSuppressions(at: start.addingTimeInterval(3_600)).isEmpty)
}

func testClearingSuppressionRestoresAlertImmediately() {
    let settings = AppSettings(store: TestDefaults())
    settings.muteAlert(.seriousThermal, until: Date(timeIntervalSince1970: 4_600))
    settings.clearAlertSuppression(.seriousThermal)
    XCTAssertFalse(settings.isAlertSuppressed(.seriousThermal, at: Date(timeIntervalSince1970: 1_001)))
}
```

- [ ] **Step 6: Run settings tests and verify RED**

Run `AppSettingsTests`. Expected: compile failure for suppression methods.

- [ ] **Step 7: Implement local suppression policy**

Persist `[GaugeAlertKind.rawValue: Date.timeIntervalSince1970]` under `alertSuppressionExpirations`. Implement:

```swift
func muteAlert(_ kind: GaugeAlertKind, until expiration: Date)
func clearAlertSuppression(_ kind: GaugeAlertKind)
func isAlertSuppressed(_ kind: GaugeAlertKind, at now: Date) -> Bool
func activeAlertSuppressions(at now: Date) -> [(kind: GaugeAlertKind, expiration: Date)]
```

Ignore and remove invalid/expired values during load or the next mutation. In `AppModel.evaluateAlert`, evaluate the normal sustained/cooldown policy, then skip delivery if that alert kind is suppressed. Suppression must not reset monitoring or other alert state.

- [ ] **Step 8: Run suppression and app-model tests**

Run `AppSettingsTests` and `AppShellTests`. Expected: suppressed kinds do not send; other kinds remain eligible.

- [ ] **Step 9: Add shared in-app alert actions**

Add a reusable `AlertActionsView` in `CompactStatusView.swift` that takes a `GaugeAlert`, `mute: () -> Void`, and `adjustSettings: () -> Void`. Render it from both `MenuBarContentView` and `DashboardView`. Route Adjust Settings through a shared `SettingsWindowController.open()` defined in `SettingsView.swift`, using `openSettings` on macOS 14+ and `showSettingsWindow:` on macOS 13. `Mute for 1 hour` calls:

```swift
model.muteAlert(alert.kind, until: Date().addingTimeInterval(3_600))
```

Settings lists active suppressions with expiration and a Clear button. Add identifiers `alert.adjustSettings`, `alert.muteOneHour`, and `settings.alertSuppressions`.

- [ ] **Step 10: Run the complete signed suite**

Run the full signed command from Task 4. Expected: 0 failures.

- [ ] **Step 11: Commit Task 5**

```bash
git add 'AI Neural Gauge/Alerts/AlertThresholds.swift' \
  'AI Neural Gauge/Alerts/AlertEvaluator.swift' \
  'AI Neural Gauge/Alerts/NotificationController.swift' \
  'AI Neural Gauge/Settings/AppSettings.swift' \
  'AI Neural Gauge/Settings/SettingsView.swift' \
  'AI Neural Gauge/App/AppModel.swift' \
  'AI Neural Gauge/MenuBar/CompactStatusView.swift' \
  'AI Neural Gauge/MenuBar/MenuBarContentView.swift' \
  'AI Neural Gauge/Dashboard/DashboardView.swift' \
  'AI Neural GaugeTests/AlertEvaluatorTests.swift' \
  'AI Neural GaugeTests/AppSettingsTests.swift' \
  'AI Neural GaugeTests/AppShellTests.swift' \
  'AI Neural GaugeTests/NotificationControllerTests.swift'
git commit -m 'feat: add actionable suppressible alerts'
```

---

### Task 6: UI acceptance, release identity, and documentation

**Files:**
- Modify: `AI Neural GaugeUITests/AINeuralGaugeUITests.swift`
- Modify: `AI Neural Gauge/MenuBar/MenuBarLabelView.swift`
- Modify: `AI Neural Gauge/Settings/SettingsView.swift`
- Modify: `AI Neural Gauge.xcodeproj/project.pbxproj`
- Modify: `README.md`
- Modify: `PRIVACY.md`
- Modify: `ROADMAP.md`
- Modify: `scripts/build-release.sh`
- Modify: `scripts/verify-release.sh`
- Create: `docs/releases/v0.3.1-beta.1.md`

**Interfaces:**
- Consumes: completed v0.3.1 behavior and existing release script.
- Produces: signed UI acceptance coverage, version/build 0.3.1/4, accurate public documentation, and a local beta artifact without external publication.

- [ ] **Step 1: Write failing UI acceptance tests**

Add launch helpers that pass persistent defaults as launch arguments and query the menu-bar item by identifier:

```swift
func testCompactIsDefaultAndDiagnosticCanBeSelected() {
    let defaultApp = makeApplication()
    defaultApp.launchArguments += ["--ui-test-menu-fixture"]
    defaultApp.launch()
    XCTAssertEqual(defaultApp.menuBars.statusItems["menu.statusItem"].label, "AI Neural Gauge, 3.2 GB")
    defaultApp.terminate()

    let diagnosticApp = makeApplication()
    diagnosticApp.launchArguments += [
        "--ui-test-menu-fixture",
        "-menuBarDisplayMode", "diagnostic"
    ]
    diagnosticApp.launch()
    XCTAssertEqual(diagnosticApp.menuBars.statusItems["menu.statusItem"].label, "AI Neural Gauge, 18% · 3.2 GB")
}
```

Also retain the existing silent-launch and explicit-dashboard tests. The fixture injects only deterministic numeric/system state; it does not bypass the formatter being tested.

- [ ] **Step 2: Run the new signed UI test and verify RED**

```bash
DEVELOPER_DIR="$DEVELOPER_DIR" xcodebuild test \
  -project 'AI Neural Gauge.xcodeproj' -scheme 'AI Neural Gauge' \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ai-neural-gauge-v031-task6 \
  -only-testing:'AI Neural GaugeUITests/AINeuralGaugeUITests/testCompactIsDefaultAndDiagnosticCanBeSelected'
```

Expected: failure because the status item identifier/fixture is absent or the old label is returned. Do not disable signing.

- [ ] **Step 3: Add the minimal deterministic UI fixture and accessibility contract**

Add `menu.statusItem` to the menu-bar label. Under `--ui-test-menu-fixture`, initialize an in-memory `DashboardSnapshot` with AI CPU 18%, AI memory 3.2 GB, available process metrics, normal health, and macOS-sampled provenance. Do not change production defaults or persist fixture data.

- [ ] **Step 4: Run the UI test and verify GREEN**

Run the Step 2 command. Expected: pass.

- [ ] **Step 5: Update release identity and packaging**

Set both app configurations and sandbox-probe configurations to:

```text
MARKETING_VERSION = 0.3.1
CURRENT_PROJECT_VERSION = 4
```

In `scripts/build-release.sh`, separate marketing and artifact versions:

```bash
readonly MARKETING_VERSION="0.3.1"
readonly ARTIFACT_VERSION="0.3.1-beta.1"
readonly STAGE_DIR="${ROOT_DIR}/dist/AI-Neural-Gauge-${ARTIFACT_VERSION}"
readonly ZIP_PATH="${ROOT_DIR}/dist/AI-Neural-Gauge-${ARTIFACT_VERSION}.zip"
```

Keep local builds ad-hoc by default. When `AI_GAUGE_SIGNING_IDENTITY` is set,
sign the staged app with that exact identity, hardened-runtime options, and a
timestamp instead of `-`. Set `EXPECTED_VERSION="0.3.1"` in
`scripts/verify-release.sh`.

- [ ] **Step 6: Update public documentation**

Document the three menu modes, provenance vocabulary, backend-state limitations, structured alerts, one-hour suppression, privacy behavior, and the 15-second backend polling floor. In `ROADMAP.md`, mark the shipped v0.3.1 items and leave persistent history/export under v0.4. In the release note, explicitly say Ollama/LM Studio model residency does not prove active inference.

- [ ] **Step 7: Run plan coverage checks and the full signed suite**

```bash
git diff --check
DEVELOPER_DIR="$DEVELOPER_DIR" xcodebuild test \
  -project 'AI Neural Gauge.xcodeproj' -scheme 'AI Neural Gauge' \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ai-neural-gauge-v031-final-tests
```

Expected: all unit and UI tests pass with 0 failures.

- [ ] **Step 8: Build the Release configuration without publishing**

```bash
DEVELOPER_DIR="$DEVELOPER_DIR" xcodebuild archive \
  -project 'AI Neural Gauge.xcodeproj' \
  -scheme 'AI Neural Gauge' \
  -configuration Release \
  -destination 'generic/platform=macOS' \
  -archivePath /tmp/AI-Neural-Gauge-0.3.1-beta.1.xcarchive
```

Expected: archive succeeds with Apple silicon architecture, version 0.3.1, build 4, hardened runtime, and the configured signing team.

- [ ] **Step 9: Commit Task 6**

```bash
git add 'AI Neural GaugeUITests/AINeuralGaugeUITests.swift' \
  'AI Neural Gauge/MenuBar/MenuBarLabelView.swift' \
  'AI Neural Gauge/Settings/SettingsView.swift' \
  'AI Neural Gauge.xcodeproj/project.pbxproj' \
  README.md PRIVACY.md ROADMAP.md scripts/build-release.sh \
  scripts/verify-release.sh \
  docs/releases/v0.3.1-beta.1.md
git commit -m 'chore: prepare v0.3.1 beta candidate'
```

---

### Task 7: Final review and beta handoff

**Files:**
- Review: every file changed since `85fe97e`
- Create only after verified packaging: `dist/AI-Neural-Gauge-0.3.1-beta.1.zip`
- Create only after verified packaging: `dist/AI-Neural-Gauge-0.3.1-beta.1.zip.sha256`

**Interfaces:**
- Consumes: the six implementation commits and signed archive.
- Produces: a reviewed local beta candidate and an evidence-backed handoff; it performs no external publication.

- [ ] **Step 1: Review the complete branch diff**

```bash
git diff --stat 85fe97e..HEAD
git diff --check 85fe97e..HEAD
git status --short --branch
```

Expected: only scoped v0.3.1 files changed, no whitespace errors, and no uncommitted production work.

- [ ] **Step 2: Run the complete signed verification suite again**

Use a fresh derived-data directory:

```bash
DEVELOPER_DIR="$DEVELOPER_DIR" xcodebuild test \
  -project 'AI Neural Gauge.xcodeproj' -scheme 'AI Neural Gauge' \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ai-neural-gauge-v031-handoff-tests
```

Expected: every unit and UI test passes. Record exact counts from the result bundle rather than assuming the baseline count.

- [ ] **Step 3: Package and verify local artifacts**

```bash
AI_GAUGE_SIGNING_IDENTITY='Developer ID Application: John Scott Ray (DZ8B5454ZN)' \
  ./scripts/build-release.sh
codesign --verify --deep --strict --verbose=2 \
  'dist/AI-Neural-Gauge-0.3.1-beta.1/AI Neural Gauge.app'
shasum -a 256 'dist/AI-Neural-Gauge-0.3.1-beta.1.zip' \
  > 'dist/AI-Neural-Gauge-0.3.1-beta.1.zip.sha256'
```

If the packaging script places the app at a different documented path, run `codesign` against that exact produced app. Do not invent or move an artifact merely to satisfy the example path.

- [ ] **Step 4: Run signing and Gatekeeper evidence checks**

```bash
codesign -dv --verbose=4 \
  'dist/AI-Neural-Gauge-0.3.1-beta.1/AI Neural Gauge.app'
spctl --assess --type execute --verbose=4 \
  'dist/AI-Neural-Gauge-0.3.1-beta.1/AI Neural Gauge.app'
```

Expected: valid Developer ID identity, hardened runtime, and accepted Gatekeeper assessment after notarization. If notarization has not yet been performed, stop at the signed local candidate and report that specific remaining gate.

- [ ] **Step 5: Prepare the handoff without publishing**

After notarization succeeds, validate the same ZIP on the connected Mac mini in
an isolated temporary directory without replacing its installed app:

```bash
scp 'dist/AI-Neural-Gauge-0.3.1-beta.1.zip' \
  macmini:/tmp/AI-Neural-Gauge-0.3.1-beta.1.zip
ssh macmini '/bin/zsh -lc '\''
  validation_dir=$(mktemp -d /tmp/ai-neural-gauge-v031.XXXXXX)
  ditto -x -k /tmp/AI-Neural-Gauge-0.3.1-beta.1.zip "$validation_dir"
  app="$validation_dir/AI-Neural-Gauge-0.3.1-beta.1/AI Neural Gauge.app"
  codesign --verify --deep --strict --verbose=2 "$app"
  spctl --assess --type execute --verbose=4 "$app"
'\'''
```

Expected: both checks succeed. Leave the temporary validation directory for
manual inspection; do not remove or replace any installed Mac mini application.

Report:

```text
Branch and final commit
Unit/UI test counts and Xcode build
Archive architecture, marketing version, and build number
ZIP and checksum paths
Signing, notarization, and Gatekeeper status
Known limitations
Exact external actions still requiring Scott approval
```

Do not push, tag, publish a GitHub release, replace the installed app, or post campaign copy during this task.
