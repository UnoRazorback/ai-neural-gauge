# AI Neural Gauge Dashboard Operator Console Implementation Plan

> **For Codex:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development to implement this plan task-by-task. Apply superpowers:test-driven-development for every behavior change, superpowers:requesting-code-review after each task, and superpowers:verification-before-completion before the final handoff.

**Goal:** Replace the current long, card-heavy dashboard with the approved native SwiftUI operator console: system health first, active local work second, recent content-free activity next, and detailed diagnostics progressively disclosed.

**Architecture:** Add a pure presentation layer that converts `DashboardSnapshot` plus current time into evidence-safe dashboard sections, then render it through native SwiftUI views with a wide asymmetric layout and a compact stacked layout selected by available width. Keep `MonitoringService`, collectors, the 17-key Local AI Activity contract, menu-bar behavior, notification behavior, and app lifecycle unchanged. Reuse existing `WorkloadActivity`, backend, process-group, provenance, and diagnostic data; never join unrelated observations or infer model execution from loaded models, memory, CPU, or hardware activity.

**Tech Stack:** Swift 6, SwiftUI, XCTest, XCUITest, macOS 13+, Xcode 27 RC.

**Approved design evidence:**

- `/Users/scott/.codex/visualizations/2026/09/10/01a08b26-fb24-7391-9450-b0ff52d240b7/gauge-before-after.html`
- `/Users/scott/Documents/Claude/Projects/Ray Consulting (AI)/work/gauge-layout-feedback-20260918/PRO-EVALUATION.md`

## Global Constraints

- Preserve silent menu-bar launch, menu-bar controls, alerts, settings, monitoring cadence, process sampling, loopback probes, App Group reader behavior, and the strict 17-key Local AI Activity schema.
- Preserve the privacy boundary: no document content, prompts, responses, filenames, paths, hashes, private runtime identifiers, or unvalidated producer strings may enter the dashboard.
- An app-reported active lease may display `Generating` or another allowlisted operation state. A loaded backend, resource spike, running process, or recent event must never be described as current generation.
- A completed event means the operation ended; it does not claim that the answer was correct. Use copy such as `Completed` or `Ended with a reported failure`, never `Succeeded accurately`.
- Model identity, qualification, route, and producer may only be shown when their own trusted source reports them. Do not associate a backend-reported loaded model with an app-reported operation merely because timestamps overlap.
- Keep both CPU units explicit: `AI CPU — whole Mac` uses `aiCPUPercent`; summed process CPU must say `core-equivalents` or remain in Advanced Diagnostics.
- System health and AI allocation are separate judgments. Large AI memory allocation must not turn healthy system pressure into a danger state.
- Use semantic macOS colors, default system type, monospaced/tabular numerals for measurements, full keyboard navigation, VoiceOver labels, sufficient contrast, and Dynamic Type/increased-text resilience. No decorative glass, excessive gradients, or uniform card grid.
- Visual direction: a calm native operator console with one memorable active-workload instrument; wide layout uses an asymmetric primary/secondary composition, while narrow windows stack without horizontal scrolling or clipped copy. Use progressive disclosure for app memory, inactive backends, hardware, and advanced diagnostics.
- Treat every number and model in the approved HTML as illustrative. Production values come only from `DashboardSnapshot` and existing safe presentation adapters.
- Do not publish, merge, install, notarize, register identifiers, change entitlements, or create a release as part of this plan.

---

### Task 1: Build the evidence-safe dashboard presentation model

**Files:**

- Create: `AI Neural Gauge/Dashboard/DashboardPresentation.swift`
- Create: `AI Neural GaugeTests/DashboardPresentationTests.swift`
- Modify: `AI Neural Gauge.xcodeproj/project.pbxproj`

**Interfaces:**

```swift
struct DashboardPresentation: Equatable {
    let systemHealth: SystemHealthPresentation
    let allocation: AllocationPresentation
    let primaryWorkload: PrimaryWorkloadPresentation
    let recentActivity: [RecentActivityPresentation]
    let inactiveBackends: [LocalBackendState]
    let appGroups: [AppGroup]

    static func make(snapshot: DashboardSnapshot, now: Date) -> Self
}

enum PrimaryWorkloadState: Equatable {
    case generating
    case recentlyActive
    case loadedIdle
    case unavailable
    case unverified
}

struct PrimaryWorkloadPresentation: Equatable {
    let state: PrimaryWorkloadState
    let title: String
    let operation: String?
    let route: String?
    let model: String?
    let modelQualification: String
    let provenance: ObservationProvenance
}
```

- [ ] **Step 1: Write failing presentation tests**

Add focused cases that prove:

1. Normal memory pressure and thermal state remain `System healthy` even when AI allocation is large.
2. An active `.localAIActivity` record becomes `.generating` only when its safe detail reports `Active`; model identity remains unavailable because the lease adapter does not expose one.
3. A backend-reported loaded model becomes `.loadedIdle`, never `.generating`.
4. A recent app report becomes `.recentlyActive` and its completion copy does not claim answer correctness.
5. No activity plus a configured source becomes `.unverified`; an unavailable source becomes `.unavailable`.
6. Inactive/disconnected backends are returned for disclosure instead of consuming primary space.
7. App groups are uniquely keyed by their canonical group identity, sorted by CPU impact, and never duplicated in the primary list.
8. Whole-Mac CPU and summed process CPU labels are explicitly different.

Run:

```bash
DEVELOPER_DIR=/Applications/Xcode-27-RC.app/Contents/Developer xcodebuild test \
  -project 'AI Neural Gauge.xcodeproj' \
  -scheme 'AI Neural GaugeTests' \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ai-neural-gauge-dashboard-task1 \
  -only-testing:'AI Neural GaugeTests/DashboardPresentationTests' \
  CODE_SIGNING_ALLOWED=NO
```

Expected: build or test failure because `DashboardPresentation` does not exist.

- [ ] **Step 2: Add the minimal pure presentation implementation**

Implement deterministic selection and copy without importing SwiftUI. Prefer active app-reported work, then recent app-reported work, then backend-reported loaded state. Never merge fields across records. Preserve existing safe strings and provenance.

- [ ] **Step 3: Run focused tests to green**

Run the Task 1 command again.

Expected: `DashboardPresentationTests` passes with zero failures.

- [ ] **Step 4: Run related privacy and grouping tests**

```bash
DEVELOPER_DIR=/Applications/Xcode-27-RC.app/Contents/Developer xcodebuild test \
  -project 'AI Neural Gauge.xcodeproj' \
  -scheme 'AI Neural GaugeTests' \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ai-neural-gauge-dashboard-task1-related \
  -only-testing:'AI Neural GaugeTests/LocalAIActivityPresentationTests' \
  -only-testing:'AI Neural GaugeTests/ProcessGrouperTests' \
  -only-testing:'AI Neural GaugeTests/DashboardPresentationTests' \
  CODE_SIGNING_ALLOWED=NO
```

Expected: all selected tests pass; the forbidden runtime identifier remains absent from copied presentation text.

- [ ] **Step 5: Commit**

```bash
git add 'AI Neural Gauge/Dashboard/DashboardPresentation.swift' \
  'AI Neural GaugeTests/DashboardPresentationTests.swift' \
  'AI Neural Gauge.xcodeproj/project.pbxproj'
git commit -m 'feat: add truthful dashboard presentation model'
```

---

### Task 2: Render the responsive native operator console

**Files:**

- Create: `AI Neural Gauge/Dashboard/OperatorConsoleSections.swift`
- Modify: `AI Neural Gauge/Dashboard/DashboardView.swift`
- Modify: `AI Neural Gauge/Dashboard/HealthSummaryView.swift`
- Modify: `AI Neural Gauge/Dashboard/ProcessGroupsView.swift`
- Modify: `AI Neural Gauge.xcodeproj/project.pbxproj`
- Test: `AI Neural GaugeUITests/AINeuralGaugeUITests.swift`

**Interfaces:**

```swift
struct OperatorConsoleView: View {
    let presentation: DashboardPresentation
    let snapshot: DashboardSnapshot
    let lastRefresh: Date?
    let processSampleDetail: String
}

struct ActiveWorkloadInstrument: View {
    let workload: PrimaryWorkloadPresentation
    let allocation: AllocationPresentation
}

struct ResponsiveOperatorLayout<Primary: View, Secondary: View>: View {
    let primary: Primary
    let secondary: Secondary
}
```

- [ ] **Step 1: Add failing UI assertions for the new hierarchy and disclosures**

Extend the deterministic dashboard fixture UI test to require these stable identifiers:

- `dashboard.systemHealth`
- `dashboard.activeWorkload`
- `dashboard.allocation`
- `dashboard.recentActivity`
- `dashboard.disclosure.appMemory`
- `dashboard.disclosure.inactiveBackends`
- `dashboard.disclosure.hardware`
- `dashboard.advancedDiagnostics`

Assert the active-workload element occurs before recent activity in the accessibility tree, that `AI CPU, whole Mac` is present, and that inactive backends are collapsed initially.

Run:

```bash
DEVELOPER_DIR=/Applications/Xcode-27-RC.app/Contents/Developer xcodebuild test \
  -project 'AI Neural Gauge.xcodeproj' \
  -scheme 'AI Neural GaugeUITests' \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ai-neural-gauge-dashboard-task2-red \
  -only-testing:'AI Neural GaugeUITests/AINeuralGaugeUITests/testDashboardOperatorConsoleHierarchyAndDisclosures'
```

Expected: failure because the new identifiers and disclosure hierarchy do not exist.

- [ ] **Step 2: Replace the long vertical dashboard composition**

Create the operator-console sections and wire them from `DashboardView`. Use `ViewThatFits(in: .horizontal)` to prefer an asymmetric wide layout and fall back to a stacked layout. Retain alerts directly below system health. Keep primary content visible without disclosure: system health, active workload, headroom/allocation, recent activity. Move app memory/process groups, inactive backend details, hardware, charts, and diagnostics into clearly labeled `DisclosureGroup`s.

- [ ] **Step 3: Make semantics and accessibility explicit**

Use tabular/monospaced digits for CPU, memory, tokens, and times. Ensure each status has symbol plus text, every disclosure is keyboard reachable, provenance remains readable, and the active instrument exposes one combined VoiceOver summary. Preserve existing identifiers where external tests depend on them and add the new identifiers above.

- [ ] **Step 4: Run the focused UI test to green**

Run the Task 2 command again.

Expected: test passes; inactive backends are initially collapsed and can be expanded.

- [ ] **Step 5: Run existing dashboard/menu UI coverage**

```bash
DEVELOPER_DIR=/Applications/Xcode-27-RC.app/Contents/Developer xcodebuild test \
  -project 'AI Neural Gauge.xcodeproj' \
  -scheme 'AI Neural GaugeUITests' \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ai-neural-gauge-dashboard-task2-ui \
  -only-testing:'AI Neural GaugeUITests/AINeuralGaugeUITests/testDefaultLaunchDoesNotOpenDashboard' \
  -only-testing:'AI Neural GaugeUITests/AINeuralGaugeUITests/testDashboardActionMakesHealthSummaryVisible' \
  -only-testing:'AI Neural GaugeUITests/AINeuralGaugeUITests/testDashboardExposesAccessibleProvenanceAndBackendState' \
  -only-testing:'AI Neural GaugeUITests/AINeuralGaugeUITests/testLocalAIActivityProvenanceAndEmptyStates' \
  -only-testing:'AI Neural GaugeUITests/AINeuralGaugeUITests/testDashboardOperatorConsoleHierarchyAndDisclosures'
```

Expected: all selected UI tests pass; silent launch remains intact.

- [ ] **Step 6: Commit**

```bash
git add 'AI Neural Gauge/Dashboard/OperatorConsoleSections.swift' \
  'AI Neural Gauge/Dashboard/DashboardView.swift' \
  'AI Neural Gauge/Dashboard/HealthSummaryView.swift' \
  'AI Neural Gauge/Dashboard/ProcessGroupsView.swift' \
  'AI Neural GaugeUITests/AINeuralGaugeUITests.swift' \
  'AI Neural Gauge.xcodeproj/project.pbxproj'
git commit -m 'feat: redesign dashboard as operator console'
```

---

### Task 3: Add deterministic truthful visual-state fixtures

**Files:**

- Modify: `AI Neural Gauge/App/AINeuralGaugeApp.swift`
- Modify: `AI Neural GaugeUITests/AINeuralGaugeUITests.swift`
- Test: `AI Neural GaugeTests/DashboardPresentationTests.swift`

**Interfaces:**

```swift
enum DashboardUITestScenario: String {
    case activeLocal = "active-local"
    case loadedIdle = "loaded-idle"
    case unavailable = "unavailable"
}
```

The launch argument is `--ui-test-dashboard-scenario <rawValue>`. It is debug/test-only and cannot alter production collection.

- [ ] **Step 1: Write failing scenario tests**

Add UI tests proving:

- `active-local`: app-reported Foundation Models work says `Generating`, `On device`, `App reported`, and `Model unavailable`; it must not reveal `SystemLanguageModel.default`.
- `loaded-idle`: a backend-reported model says `Loaded / idle`, never `Generating`.
- `unavailable`: missing source data says `Unavailable`, never `0`, `Idle`, or `No AI use`.
- recent completed activity says `Completed` and includes a disclosure that completion does not verify answer accuracy.

Run:

```bash
DEVELOPER_DIR=/Applications/Xcode-27-RC.app/Contents/Developer xcodebuild test \
  -project 'AI Neural Gauge.xcodeproj' \
  -scheme 'AI Neural GaugeUITests' \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ai-neural-gauge-dashboard-task3-red \
  -only-testing:'AI Neural GaugeUITests/AINeuralGaugeUITests/testDashboardTruthfulActivityScenarios'
```

Expected: failure because scenario routing and copy do not exist.

- [ ] **Step 2: Implement debug-only scenarios using existing safe model types**

Build all fixtures through `DashboardSnapshot`, `WorkloadActivity`, `LocalBackendState`, and the existing Local AI presentation adapter. Do not add a production fallback or mock string path. Keep runtime identifiers and content-bearing values out of the fixture’s displayed representation.

- [ ] **Step 3: Run focused model and UI tests**

```bash
DEVELOPER_DIR=/Applications/Xcode-27-RC.app/Contents/Developer xcodebuild test \
  -project 'AI Neural Gauge.xcodeproj' \
  -scheme 'AI Neural GaugeTests' \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ai-neural-gauge-dashboard-task3-model \
  -only-testing:'AI Neural GaugeTests/DashboardPresentationTests' \
  -only-testing:'AI Neural GaugeTests/LocalAIActivityPresentationTests' \
  CODE_SIGNING_ALLOWED=NO

DEVELOPER_DIR=/Applications/Xcode-27-RC.app/Contents/Developer xcodebuild test \
  -project 'AI Neural Gauge.xcodeproj' \
  -scheme 'AI Neural GaugeUITests' \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ai-neural-gauge-dashboard-task3-ui \
  -only-testing:'AI Neural GaugeUITests/AINeuralGaugeUITests/testDashboardTruthfulActivityScenarios'
```

Expected: both commands pass with zero failures.

- [ ] **Step 4: Commit**

```bash
git add 'AI Neural Gauge/App/AINeuralGaugeApp.swift' \
  'AI Neural GaugeUITests/AINeuralGaugeUITests.swift' \
  'AI Neural GaugeTests/DashboardPresentationTests.swift'
git commit -m 'test: add truthful dashboard visual scenarios'
```

---

### Task 4: Validate responsive, theme, and increased-text behavior

**Files:**

- Create: `docs/dashboard-redesign-acceptance.md`
- Create: `docs/screenshots/dashboard-redesign/laptop-light.png`
- Create: `docs/screenshots/dashboard-redesign/wide-light.png`
- Create: `docs/screenshots/dashboard-redesign/laptop-dark.png`
- Create: `docs/screenshots/dashboard-redesign/laptop-increased-text.png`
- Modify: `AI Neural GaugeUITests/AINeuralGaugeUITests.swift`

- [ ] **Step 1: Add failing window-size resilience checks**

Add UI tests that open the deterministic active-local dashboard at a laptop-sized window and a wide window, then verify the primary four sections remain visible/reachable without horizontal scrolling. Add a debug-only increased-text launch configuration and assert the active-workload label, state, route, model-availability line, and system-health sentence remain present and unclipped by checking accessibility values rather than pixel coordinates.

Run:

```bash
DEVELOPER_DIR=/Applications/Xcode-27-RC.app/Contents/Developer xcodebuild test \
  -project 'AI Neural Gauge.xcodeproj' \
  -scheme 'AI Neural GaugeUITests' \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ai-neural-gauge-dashboard-task4-red \
  -only-testing:'AI Neural GaugeUITests/AINeuralGaugeUITests/testDashboardResponsiveWidths' \
  -only-testing:'AI Neural GaugeUITests/AINeuralGaugeUITests/testDashboardIncreasedTextPreservesMeaning'
```

Expected: failure until the harness/configuration and any resulting layout corrections exist.

- [ ] **Step 2: Make the smallest layout and test-harness corrections**

Do not add production preferences solely for screenshots. Use test launch arguments and native environment values. Keep the minimum dashboard width compatible with laptop use; allow text to wrap and rows to grow vertically.

- [ ] **Step 3: Capture the four approved-state screenshots**

Build the Debug app with Xcode 27 RC, launch only the debug fixture, and capture the dashboard at laptop and wide widths plus laptop dark mode and increased text. Store only UI images; inspect them for clipping, blank columns, incorrect hierarchy, mock-only disclosure, or illegible contrast.

- [ ] **Step 4: Write the acceptance record**

Record exact commit, toolchain, build command, test commands/results, screenshot dimensions, visual checks, accessibility checks, known limitations, and a statement that no install, publication, notarization, merge, or release occurred.

- [ ] **Step 5: Run full verification**

```bash
DEVELOPER_DIR=/Applications/Xcode-27-RC.app/Contents/Developer xcodebuild test \
  -project 'AI Neural Gauge.xcodeproj' \
  -scheme 'AI Neural GaugeTests' \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ai-neural-gauge-dashboard-final-unit \
  CODE_SIGNING_ALLOWED=NO

DEVELOPER_DIR=/Applications/Xcode-27-RC.app/Contents/Developer xcodebuild test \
  -project 'AI Neural Gauge.xcodeproj' \
  -scheme 'AI Neural GaugeUITests' \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ai-neural-gauge-dashboard-final-ui

DEVELOPER_DIR=/Applications/Xcode-27-RC.app/Contents/Developer xcodebuild build \
  -project 'AI Neural Gauge.xcodeproj' \
  -scheme 'AI Neural Gauge' \
  -configuration Release \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ai-neural-gauge-dashboard-final-release \
  CODE_SIGNING_ALLOWED=NO
```

Expected: all unit and UI tests pass; Release build succeeds.

- [ ] **Step 6: Run privacy and mock-data scans**

```bash
rg -n 'SystemLanguageModel\.default|document text|filename|file path|prompt|response' \
  'AI Neural Gauge/Dashboard' 'docs/dashboard-redesign-acceptance.md'

rg -n 'qwen-ui-fixture|18%|3\.2 GB' 'AI Neural Gauge/Dashboard'
```

Expected: no private runtime/content leakage; no illustrative mock value hard-coded into production dashboard views. Any explanatory documentation match is manually reviewed.

- [ ] **Step 7: Commit**

```bash
git add 'AI Neural GaugeUITests/AINeuralGaugeUITests.swift' \
  'docs/dashboard-redesign-acceptance.md' \
  'docs/screenshots/dashboard-redesign'
git commit -m 'docs: record dashboard redesign acceptance'
```

---

## Coordinated Acceptance Gate

- [ ] Confirm `git status --short` is clean and list the exact branch and commit range from `e15aeff927b991e2cbc51129a2b7cee9f0045c56`.
- [ ] Inspect the final diff specifically for changes outside dashboard/presentation/test/docs scope.
- [ ] Confirm silent launch and menu-bar behavior passed unchanged.
- [ ] Confirm `Generating` appears only for an active app-reported record.
- [ ] Confirm loaded backend state cannot be mistaken for model execution.
- [ ] Confirm completion wording does not claim output correctness.
- [ ] Confirm system health remains independent from large AI allocation.
- [ ] Confirm inactive backends and secondary diagnostics are collapsed by default.
- [ ] Confirm no runtime identifier or content-bearing value is displayed or logged.
- [ ] Request final code review and resolve all findings before reporting completion.
- [ ] Report source path, commit(s), exact test/build evidence, screenshot paths, and any remaining limitations to Scott and the source coordination task.

