# Task 6 Report: Setup UI, Backend Help, and Truthful Empty States

## Status

Implemented and verified with Xcode 27 beta 4 (`/Users/scott/Downloads/Xcode-beta.app/Contents/Developer`). The Setup window now presents five independent local diagnostic rows, fixed bundled backend help, isolated connection tests, and a forced Refresh All action. Dashboard, advanced diagnostics, and compact menu presentation use privacy-safe empty states without rendering raw failure text.

## TDD evidence

### RED — setup item and safe-source presentation contracts

Command:

```sh
task6_red_artifacts="$(mktemp -d /tmp/ai-neural-gauge-task6-red.XXXXXX)"
DEVELOPER_DIR='/Users/scott/Downloads/Xcode-beta.app/Contents/Developer' xcodebuild test -quiet -project 'AI Neural Gauge.xcodeproj' -scheme 'AI Neural Gauge' -destination 'platform=macOS,arch=arm64' -derivedDataPath "$task6_red_artifacts/DerivedData" -resultBundlePath "$task6_red_artifacts/Result.xcresult" -only-testing:'AI Neural GaugeTests/AppShellTests' -only-testing:'AI Neural GaugeTests/SourceAvailabilityTests' CODE_SIGNING_ALLOWED=NO
```

Result: expected build failure, 0 tests executed. The compiler reported that `OperationalStatusPresentation` was not in scope; the same new test target also referenced the absent `SetupDiagnosticItem` contract. No Task 6 production code existed at this gate. Result bundle: `/tmp/ai-neural-gauge-task6-red.0lfPo1/Result.xcresult`.

### GREEN — setup, shell, source, formatter, and Task 4 regressions

Command:

```sh
task6_final_focused2_artifacts="$(mktemp -d /tmp/ai-neural-gauge-task6-final-focused2.XXXXXX)"
DEVELOPER_DIR='/Users/scott/Downloads/Xcode-beta.app/Contents/Developer' xcodebuild test -quiet -project 'AI Neural Gauge.xcodeproj' -scheme 'AI Neural Gauge' -destination 'platform=macOS,arch=arm64' -derivedDataPath "$task6_final_focused2_artifacts/DerivedData" -resultBundlePath "$task6_final_focused2_artifacts/Result.xcresult" -only-testing:'AI Neural GaugeTests/SetupDiagnosticsTests' -only-testing:'AI Neural GaugeTests/BackendConnectionControllerTests' -only-testing:'AI Neural GaugeTests/MonitoringServiceTests' -only-testing:'AI Neural GaugeTests/AppShellTests' -only-testing:'AI Neural GaugeTests/SourceAvailabilityTests' -only-testing:'AI Neural GaugeTests/GaugeFormatterTests' CODE_SIGNING_ALLOWED=NO
DEVELOPER_DIR='/Users/scott/Downloads/Xcode-beta.app/Contents/Developer' xcrun xcresulttool get test-results summary --path "$task6_final_focused2_artifacts/Result.xcresult"
```

Result: **Passed, 78/78 tests, 0 failures, 0 skipped, 0 runtime warnings.** This includes 26 AppShell, 14 SourceAvailability, 9 SetupDiagnostics, 5 BackendConnectionController, 10 MonitoringService, and 14 GaugeFormatter tests.

An immediately preceding focused compile exposed missing explicit `return` keywords in two multi-statement Advanced Diagnostics presentation helpers. The narrow control-flow fix was followed by the unchanged focused command above; no production behavior was broadened.

### Fresh full unit target

Command:

```sh
task6_final_full_artifacts="$(mktemp -d /tmp/ai-neural-gauge-task6-final-full.XXXXXX)"
DEVELOPER_DIR='/Users/scott/Downloads/Xcode-beta.app/Contents/Developer' xcodebuild test -quiet -project 'AI Neural Gauge.xcodeproj' -scheme 'AI Neural GaugeTests' -destination 'platform=macOS,arch=arm64' -derivedDataPath "$task6_final_full_artifacts/DerivedData" -resultBundlePath "$task6_final_full_artifacts/Result.xcresult" CODE_SIGNING_ALLOWED=NO
DEVELOPER_DIR='/Users/scott/Downloads/Xcode-beta.app/Contents/Developer' xcrun xcresulttool get test-results summary --path "$task6_final_full_artifacts/Result.xcresult"
```

Result: **Passed, 212/212 tests, 0 failures, 0 skipped, 0 runtime warnings.** Result bundle: `/tmp/ai-neural-gauge-task6-final-full.ctMfAY/Result.xcresult`.

### Clean unsigned app build

Command:

```sh
task6_final_build_artifacts="$(mktemp -d /tmp/ai-neural-gauge-task6-final-build.XXXXXX)"
DEVELOPER_DIR='/Users/scott/Downloads/Xcode-beta.app/Contents/Developer' xcodebuild clean build -quiet -project 'AI Neural Gauge.xcodeproj' -scheme 'AI Neural Gauge' -configuration Debug -destination 'platform=macOS,arch=arm64' -derivedDataPath "$task6_final_build_artifacts/DerivedData" CODE_SIGNING_ALLOWED=NO
test -d "$task6_final_build_artifacts/DerivedData/Build/Products/Debug/AI Neural Gauge.app"
```

Result: **BUILD SUCCEEDED (exit 0)** and the expected unsigned app exists at `/tmp/ai-neural-gauge-task6-final-build.egK94J/DerivedData/Build/Products/Debug/AI Neural Gauge.app`.

## Setup behavior and wording evidence

- The Setup window body is `SetupDiagnosticsView`; Monitoring Settings remains a separate settings tab and no longer repeats the core setup diagnostic.
- Exactly five status rows are rendered and derived independently: core monitoring, Ollama, LM Studio, notifications, and launch at login.
- Only `.stale`, `.paused`, and `.unavailable` core states use `.attention`. Optional backend absence/failure, blocked or disabled notifications, and disabled/approval-required launch at login remain neutral. Ready checks also use the system secondary color rather than turning Setup into a success/error dashboard.
- Refresh All calls only `AppModel.refreshSetupDiagnostics()`, which retains Task 4's forced monitoring refresh plus authorization refresh.
- Each backend Test Connection action calls only `AppModel.testBackend`. The current backend's button alone is disabled while testing; the other backend remains enabled and the prior safe result remains visible through Task 4 state.
- No test starts, stops, loads, or configures a backend. The view contains no URL-opening action and receives no backend-provided link.
- Bundled help is fixed local source text exactly:
  - `Ollama: Start Ollama, then confirm its local service is available on 127.0.0.1. AI Neural Gauge never searches the network.`
  - `LM Studio: Start LM Studio's local server. A loaded model may still report activity unavailable.`
- The shared presentation used by Dashboard, Advanced Diagnostics, Compact Status, and Setup contains the approved exact phrases:
  - `No supported local backend detected. Core AI process and system-health monitoring remain available.`
  - `A model is loaded; active inference is not proven.`
  - `macOS process metrics are unavailable for this sample.`
  - `Monitoring is paused. Values are from the last completed sample.`
- Backend model names and raw failure messages are ignored by this presentation. Stale evidence keeps its safe prior status and adds a stale-check statement. Unavailable process metrics continue to render `--` through the existing formatter rather than numeric zero, while paused values remain visible with the approved paused explanation.
- Provenance badges remain visible for macOS core samples and backend-reported states in Setup, Dashboard, Advanced Diagnostics, and Compact Status.

## Accessibility evidence

- Stable row identifiers: `setup.core`, `setup.backend.Ollama`, `setup.backend.LM Studio`, `setup.notifications`, and `setup.launchAtLogin`.
- Stable action identifiers: `setup.refreshAll`, `setup.test.Ollama`, `setup.test.LM Studio`, `setup.help.Ollama`, and `setup.help.LM Studio`.
- Each status row is its own explicit accessibility element with a fixed safe label and AXValue assembled only from allowlisted status/detail/provenance text.
- Backend action buttons are siblings outside the combined status row. No combining parent carries an identifier that can propagate over or replace child identifiers.

## Files

Created:

- `AI Neural Gauge/Diagnostics/SetupDiagnosticsView.swift`

Modified:

- `AI Neural Gauge/App/AINeuralGaugeApp.swift`
- `AI Neural Gauge/Settings/MonitoringSettingsView.swift`
- `AI Neural Gauge/Dashboard/DashboardView.swift`
- `AI Neural Gauge/Dashboard/AdvancedDiagnosticsView.swift`
- `AI Neural Gauge/Dashboard/HealthSummaryView.swift`
- `AI Neural Gauge/Dashboard/ProcessGroupsView.swift`
- `AI Neural Gauge/MenuBar/CompactStatusView.swift`
- `AI Neural GaugeTests/AppShellTests.swift`
- `AI Neural GaugeTests/SourceAvailabilityTests.swift`
- `AI Neural Gauge.xcodeproj/project.pbxproj`

The new view has unique `M600...` PBX file/build identifiers, appears once in the Diagnostics group, and appears once in the app Sources phase.

## Self-review

- `git diff --check` passes.
- `plutil -lint 'AI Neural Gauge.xcodeproj/project.pbxproj'` returns `OK`; no duplicate 24-character PBX identifiers were found.
- Verified every required setup identifier resolves from a leaf row or action and no setup container applies identifier propagation.
- Verified setup detail/AX text is closed presentation data: no raw failure, backend model, response body, path, process, prompt, or log field is rendered.
- Verified the new Setup file contains no web URL, `NSWorkspace`, `openURL`, or backend lifecycle/configuration action.
- Verified the window remains explicit and silent launch is unchanged. About, Settings tabs, notification behavior, presets, clipboard transaction behavior, menu commands, and existing identifiers were not reimplemented or removed; the passing AppShell suite covers those Task 5 surfaces.
- Verified the visual treatment is one-column, native SwiftUI with semantic system colors, SF typography, standard buttons, dividers, and progress UI. No card grid, gradient, arbitrary color, decorative animation, custom font, or new shortcut was added.

## Concerns and handoff

- Signed UI automation and deterministic Setup window fixtures remain Task 7 scope and were not run or edited.
- Existing Xcode beta warnings remain: `String(cString:)` deprecation in unchanged `AppMetadata.swift`, macOS 13 linking against newer XCTest libraries, and the unit-scheme preferred-buildable lookup warning. They did not fail focused tests, the fresh full unit target, or the clean app build.

## Fix Round 1 — Individual versus aggregate backend absence

### Finding and root cause

The review finding was verified. `backendDetail` and failed optional-source presentation returned the aggregate “No supported local backend detected” sentence from an individual backend branch. A mixed snapshot could therefore render that false aggregate claim beside a connected peer. The fix separates individual safe detail from a collection-level aggregate predicate.

### Deterministic RED

After adding the missing aggregate predicate contract, the unchanged individual wording was exercised with:

```sh
task6_fix1_red2_artifacts="$(mktemp -d /tmp/ai-neural-gauge-task6-fix1-red2.XXXXXX)"
DEVELOPER_DIR='/Users/scott/Downloads/Xcode-beta.app/Contents/Developer' xcodebuild test -quiet -project 'AI Neural Gauge.xcodeproj' -scheme 'AI Neural Gauge' -destination 'platform=macOS,arch=arm64' -derivedDataPath "$task6_fix1_red2_artifacts/DerivedData" -resultBundlePath "$task6_fix1_red2_artifacts/Result.xcresult" -only-testing:'AI Neural GaugeTests/SourceAvailabilityTests' CODE_SIGNING_ALLOWED=NO
DEVELOPER_DIR='/Users/scott/Downloads/Xcode-beta.app/Contents/Developer' xcrun xcresulttool get test-results summary --path "$task6_fix1_red2_artifacts/Result.xcresult"
```

Result: **Failed as intended, 17 tests, 15 passed, 2 failed.** Both failures showed the aggregate sentence where `Ollama is unavailable. Core monitoring still works.` was required: one mixed-backend row test and one failed optional-source test. Result bundle: `/tmp/ai-neural-gauge-task6-fix1-red2.8GEEiz/Result.xcresult`.

The first RED compile also proved the collection-level contract did not preexist: `OperationalStatusPresentation` had no `hasNoSupportedLocalBackend` member.

### Source GREEN

```sh
task6_fix1_source_green_artifacts="$(mktemp -d /tmp/ai-neural-gauge-task6-fix1-source-green.XXXXXX)"
DEVELOPER_DIR='/Users/scott/Downloads/Xcode-beta.app/Contents/Developer' xcodebuild test -quiet -project 'AI Neural Gauge.xcodeproj' -scheme 'AI Neural Gauge' -destination 'platform=macOS,arch=arm64' -derivedDataPath "$task6_fix1_source_green_artifacts/DerivedData" -resultBundlePath "$task6_fix1_source_green_artifacts/Result.xcresult" -only-testing:'AI Neural GaugeTests/SourceAvailabilityTests' CODE_SIGNING_ALLOWED=NO
DEVELOPER_DIR='/Users/scott/Downloads/Xcode-beta.app/Contents/Developer' xcrun xcresulttool get test-results summary --path "$task6_fix1_source_green_artifacts/Result.xcresult"
```

Result: **Passed, 17/17 tests, 0 failures, 0 skipped, 0 runtime warnings.**

### Task 6 focused GREEN

```sh
task6_fix1_focused_artifacts="$(mktemp -d /tmp/ai-neural-gauge-task6-fix1-focused.XXXXXX)"
DEVELOPER_DIR='/Users/scott/Downloads/Xcode-beta.app/Contents/Developer' xcodebuild test -quiet -project 'AI Neural Gauge.xcodeproj' -scheme 'AI Neural Gauge' -destination 'platform=macOS,arch=arm64' -derivedDataPath "$task6_fix1_focused_artifacts/DerivedData" -resultBundlePath "$task6_fix1_focused_artifacts/Result.xcresult" -only-testing:'AI Neural GaugeTests/SetupDiagnosticsTests' -only-testing:'AI Neural GaugeTests/BackendConnectionControllerTests' -only-testing:'AI Neural GaugeTests/MonitoringServiceTests' -only-testing:'AI Neural GaugeTests/AppShellTests' -only-testing:'AI Neural GaugeTests/SourceAvailabilityTests' -only-testing:'AI Neural GaugeTests/GaugeFormatterTests' CODE_SIGNING_ALLOWED=NO
DEVELOPER_DIR='/Users/scott/Downloads/Xcode-beta.app/Contents/Developer' xcrun xcresulttool get test-results summary --path "$task6_fix1_focused_artifacts/Result.xcresult"
```

Result: **Passed, 81/81 tests, 0 failures, 0 skipped, 0 runtime warnings.**

### Fresh full unit target

```sh
task6_fix1_full_artifacts="$(mktemp -d /tmp/ai-neural-gauge-task6-fix1-full.XXXXXX)"
DEVELOPER_DIR='/Users/scott/Downloads/Xcode-beta.app/Contents/Developer' xcodebuild test -quiet -project 'AI Neural Gauge.xcodeproj' -scheme 'AI Neural GaugeTests' -destination 'platform=macOS,arch=arm64' -derivedDataPath "$task6_fix1_full_artifacts/DerivedData" -resultBundlePath "$task6_fix1_full_artifacts/Result.xcresult" CODE_SIGNING_ALLOWED=NO
DEVELOPER_DIR='/Users/scott/Downloads/Xcode-beta.app/Contents/Developer' xcrun xcresulttool get test-results summary --path "$task6_fix1_full_artifacts/Result.xcresult"
```

Result: **Passed, 215/215 tests, 0 failures, 0 skipped, 0 runtime warnings.** Result bundle: `/tmp/ai-neural-gauge-task6-fix1-full.bB8Ge3/Result.xcresult`.

### Exact change and self-review

- Individual disconnected backend rows now say `<backend> is unavailable. Core monitoring still works.` and never claim every backend is absent.
- Failed optional source rows use fixed backend-specific Ollama/LM Studio wording and ignore the raw failure message.
- `hasNoSupportedLocalBackend` evaluates the complete backend-state collection. Dashboard uses it before showing the exact aggregate phrase; empty and all-disconnected collections remain aggregate-empty, while a mixed disconnected/loaded collection does not.
- Advanced Diagnostics already consumes `backendDetail` and `sourceDetail`, so it receives the corrected individual wording without a separate view change.
- Tests cover a mixed disconnected Ollama plus loaded LM Studio collection, empty/all-disconnected aggregate cases, individual wording, absence of the aggregate substring, and raw path suppression.
- `git diff --check` passes. No setup IDs, action behavior, help text, Task 5 surface, Task 7 fixture, or deferred Custom-picker code changed.

Existing Xcode beta warnings are unchanged and did not fail either GREEN gate.
