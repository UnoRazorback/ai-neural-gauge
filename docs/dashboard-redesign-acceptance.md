# Dashboard redesign acceptance — 2026-09-18

## Source and scope

- Checkout: `/Users/scott/Developer/ai-neural-gauge/.worktrees/dashboard-redesign`
- Branch: `feature/dashboard-redesign`
- Baseline: `e15aeff927b991e2cbc51129a2b7cee9f0045c56`
- Verified implementation commit: `2d7112bd8ba58f23c8e5b769429054990b529790`. This record and the four PNGs are a separate documentation-only commit, so the source reference is not self-referential.
- Toolchain: `/Applications/Xcode-27-RC.app/Contents/Developer`, Xcode 27.0, build `27A266a`.
- Host: macOS 27.0 (`26A428`), arm64.

Only dashboard/presentation, DEBUG fixture controls, tests, build-file registration for presentation/tests, and documentation changed across the redesign range. No collector, contract, entitlements, identifiers, production preference, or shared scheme was changed. The existing shared `AI Neural Gauge` scheme is used for UI selectors; there is no `AI Neural GaugeUITests` scheme.

## RED and GREEN

The two new behavior tests were written before the harness/layout changes. Both failed on the intended missing behavior:

- `testDashboardResponsiveWidths`: actual window width `920.0`, expected `720.0 ± 2.0`.
- `testDashboardIncreasedTextPreservesMeaning`: workload height `250.0` was not greater than baseline `250.0`.

Exact RED command:

```sh
DEVELOPER_DIR=/Applications/Xcode-27-RC.app/Contents/Developer xcodebuild test \
  -project 'AI Neural Gauge.xcodeproj' -scheme 'AI Neural Gauge' \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ai-neural-gauge-dashboard-task4-red \
  -only-testing:'AI Neural GaugeUITests/AINeuralGaugeUITests/testDashboardResponsiveWidths' \
  -only-testing:'AI Neural GaugeUITests/AINeuralGaugeUITests/testDashboardIncreasedTextPreservesMeaning'
```

Result: `TEST FAILED`, two behavioral failures. Log: `/tmp/ai-neural-gauge-dashboard-task4-red-final.log`; xcresult: `/tmp/ai-neural-gauge-dashboard-task4-red/Logs/Test/Test-AI Neural Gauge-2026.09.18_15-10-38--0500.xcresult`.

An initial first-match AX query stalled inside XCTest's identifier traversal. The new merged-summary check was changed to the existing suite's enumeration pattern; those aborted attempts are not counted as RED. A native `.dynamicTypeSize(.accessibility3)` experiment still produced a 250-point card on this macOS host. A presentation-only semantic-font modifier now honors accessibility-size environments at 1.5×, with native `Font.scaled(by:)` on macOS 26+ and a macOS 13-compatible point-size fallback. Normal fonts and numerical measurements are unchanged. Primary rows can grow vertically. No persisted text-size setting was added.

Focused GREEN command:

```sh
DEVELOPER_DIR=/Applications/Xcode-27-RC.app/Contents/Developer xcodebuild test \
  -project 'AI Neural Gauge.xcodeproj' -scheme 'AI Neural Gauge' \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ai-neural-gauge-dashboard-task4-green \
  -only-testing:'AI Neural GaugeUITests/AINeuralGaugeUITests/testDashboardResponsiveWidths' \
  -only-testing:'AI Neural GaugeUITests/AINeuralGaugeUITests/testDashboardIncreasedTextPreservesMeaning' \
  -only-testing:'AI Neural GaugeUITests/AINeuralGaugeUITests/testDashboardApprovedStateScreenshots'
```

Result: three tests passed, zero failures. Log: `/tmp/ai-neural-gauge-dashboard-task4-green-verified.log`; xcresult: `/tmp/ai-neural-gauge-dashboard-task4-green/Logs/Test/Test-AI Neural Gauge-2026.09.18_15-13-20--0500.xcresult`. Its original screen-region images were rejected as described below; the passing behavior assertions remain valid. Final native captures passed separately with the same command restricted to `testDashboardApprovedStateScreenshots`, log `/tmp/ai-neural-gauge-dashboard-task4-final-captures.log`.

## Screenshot evidence

These are real live Debug dashboard content-view captures, not mock renderings or a separate view hierarchy. The shared scheme's test action builds Debug before launching the app. All four use `--ui-test-dashboard-scenario active-local --ui-test-open-dashboard`, isolated settings suites, and the following DEBUG-only overrides:

- `--ui-test-dashboard-width 720|1200`: native NSWindow sizing, 760-point height.
- `--ui-test-dashboard-appearance light|dark`: native preferred color scheme; no system appearance setting is changed.
- `--ui-test-dashboard-increased-text`: native accessibility-size environment plus the presentation scaling described above.
- `--ui-test-dashboard-screenshot <path>`: explicit capture request, only within a unique `ai-neural-gauge-dashboard-task4-captures-*` directory in the existing UI-test runner's native temporary root; only the four named PNG basenames are accepted, symlinks are resolved, and existing files are not overwritten.

Capture calls `NSView.bitmapImageRepForCachingDisplay(in:)` and `cacheDisplay(in:to:)` on the actual window's content view after initial fixture layout, under `window.effectiveAppearance.performAsCurrentDrawingAppearance`. It excludes desktop, menu bar, other apps, window shadows, and window-server overlays. Capture code is entirely excluded from Release. The test attaches the generated PNG, and only the four inspected UI files below were copied into this checkout.

The first XCTest `window.screenshot()` images contained the macOS computer-use privacy curtain rather than the dashboard. They were explicitly rejected and never copied into the repository. A first native output attempt was denied by the test-runner sandbox; a subsequent guard rejected the mismatched app/runner temporary roots. The final guard uses the verified existing runner temporary root, without changing sandbox policy or entitlements. A light-looking initial dark capture was also rejected; explicit native preferred color scheme and drawing appearance produced the verified dark image.

| Artifact | Window points | PNG pixels | Inspection |
| --- | --- | --- | --- |
| `screenshots/dashboard-redesign/laptop-light.png` | 720 × 760 | 1440 × 1520 | Single-column flow; all primary workload meaning visible; recent activity begins at the lower viewport edge. |
| `screenshots/dashboard-redesign/wide-light.png` | 1200 × 760 | 2400 × 1520 | Workload and allocation occupy both columns; no empty dedicated column; recent activity and collapsed secondary rows visible. |
| `screenshots/dashboard-redesign/laptop-dark.png` | 720 × 760 | 1440 × 1520 | True dark background, legible primary/secondary labels, state and provenance retained. |
| `screenshots/dashboard-redesign/laptop-increased-text.png` | 720 × 760 | 1440 × 1520 | Primary semantic text visibly larger; health sentence, workload title/state/operation/route/model qualification intact; lower sections continue vertically. |

All four files were individually opened and inspected. No ellipsized primary labels, overlapping text, private runtime identity, content-bearing data, mock-only disclosure, or unrelated desktop material was observed. Fixed illustrative measurements are supplied by the explicit DEBUG fixture, not production views. App-reported provenance, `Generating`, `Summarizing`, `On device`, and `Model unavailable` remain distinct. The wide image shows the shared statement `Completion reports execution, not answer correctness.`

SHA-256:

```text
126eae5a75acd4f1e7934b8534a11765df660464ddd91c6cce10f6cf497c3c3c  laptop-light.png
fb3b46d83ce07ee023c1e13e817fd4b0e58a2bd6efe3b97b5a320fb3f3c3b6c8  wide-light.png
1c40b6133d6141c3c6e2254f00bdeaa037f5c2d3a9d0b774ea18c4fc69e5c189  laptop-dark.png
3b7b105e90111d6668d2bf22eeb7b5f91e3a81f7038921ff4c066006dfea6363  laptop-increased-text.png
```

## Accessibility and full verification

The responsive test opens actual 720- and 1200-point windows and checks that system health, active workload, allocation, and recent activity exist, remain within horizontal window bounds, and are reachable using vertical scrolling only. The increased-text test requires the workload to grow compared with its normal-size baseline, then checks complete accessibility values for the active-workload label, state, operation, route, model-availability line, provenance, and full system-health sentence. Pixel coordinates are not used to infer semantic completeness. Visual inspection supplements AX checks; AX values alone do not prove every rendered glyph is unclipped.

```sh
DEVELOPER_DIR=/Applications/Xcode-27-RC.app/Contents/Developer xcodebuild test \
  -project 'AI Neural Gauge.xcodeproj' -scheme 'AI Neural GaugeTests' \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ai-neural-gauge-dashboard-final-unit CODE_SIGNING_ALLOWED=NO

DEVELOPER_DIR=/Applications/Xcode-27-RC.app/Contents/Developer xcodebuild test \
  -project 'AI Neural Gauge.xcodeproj' -scheme 'AI Neural Gauge' \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ai-neural-gauge-dashboard-final-ui \
  -only-testing:'AI Neural GaugeUITests'

DEVELOPER_DIR=/Applications/Xcode-27-RC.app/Contents/Developer xcodebuild build \
  -project 'AI Neural Gauge.xcodeproj' -scheme 'AI Neural Gauge' \
  -configuration Release -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ai-neural-gauge-dashboard-final-release CODE_SIGNING_ALLOWED=NO
```

- Unit result: 323 tests executed, one skipped, zero failures. The existing skip is `testReadsProducerPhaseFromInjectedContainer`: its external Local AI Activity acceptance harness was not supplied. Log: `/tmp/ai-neural-gauge-dashboard-final-unit-verified.log`; xcresult: `/tmp/ai-neural-gauge-dashboard-final-unit/Logs/Test/Test-AI Neural GaugeTests-2026.09.18_15-19-14--0500.xcresult`.
- Full UI result: 17 tests, zero failures, `TEST SUCCEEDED` (exit 0), 261.300 seconds. Log: `/tmp/ai-neural-gauge-dashboard-final-ui-complete.log`; xcresult: `/tmp/ai-neural-gauge-dashboard-final-ui/Logs/Test/Test-AI Neural Gauge-2026.09.18_15-29-29--0500.xcresult`. This single complete final run includes the silent-launch, menu-mode/settings, responsive/increased-text/capture, scenario/provenance, and secondary-disclosure regressions; no failure-retry option was used.
- Release result: `BUILD SUCCEEDED`, signing disabled. Log: `/tmp/ai-neural-gauge-dashboard-final-release-verified.log`.
- A `strings` scan of that Release executable found none of the new scenario/width/appearance/increased-text/screenshot flags or the capture-directory prefix, confirming that the DEBUG harness is absent from the built Release artifact.
- The full UI gate discovered a pre-existing stale About assertion expecting 14 diagnostic lines. Baseline production already emits the safe `llama.cpp` availability line, making 15. Only the test's explicit allowlist/count/footer index was corrected; production diagnostics were not changed.
- That run also failed the existing disclosure coordinate-click assertion. The test now establishes viewport containment (scrolling vertically when necessary) before the click and before checking the expanded details. The corrected About and disclosure checks passed together: two tests, zero failures, `/tmp/ai-neural-gauge-dashboard-task4-legacy-tests.log`. The original complete run is preserved at `/tmp/ai-neural-gauge-dashboard-final-ui/Logs/Test/Test-AI Neural Gauge-2026.09.18_15-19-36--0500.xcresult` with those two failures; it is not presented as a pass.
- A second complete run passed 16 of 17, including every dashboard check, but the existing preset test read 80 instead of 90 after an Xcode display-geometry click fallback. The same preset test passed in the first run. Its helper now waits up to five seconds for the expected value before retaining the exact equality assertion; it does not retry the action or alter settings logic. The failed run is preserved at `/tmp/ai-neural-gauge-dashboard-final-ui/Logs/Test/Test-AI Neural Gauge-2026.09.18_15-24-40--0500.xcresult`. This is timing-sensitive legacy UI evidence, not a dashboard production defect claim.
- Existing Xcode 27 UI-test warnings about main-thread calls and missing debugger-version metadata remain documented; they are not test failures.

## Privacy, scope, and limitations

Exact scans:

```sh
rg -n 'SystemLanguageModel\.default|document text|filename|file path|prompt|response' \
  'AI Neural Gauge/Dashboard' 'docs/dashboard-redesign-acceptance.md'
rg -n 'qwen-ui-fixture|18%|3\.2 GB' 'AI Neural Gauge/Dashboard'
```

The first scan finds only the existing privacy-boundary comment in `DashboardPresentation.swift` and explanatory scan documentation here. No runtime/content display or logging was added. The second scan has no matches. The existing model-identity allowlist and active-app-report selection were preserved. Health remains based on memory pressure and thermals, not allocation size. Loaded backends are still `Loaded / idle`, never evidence of generation by themselves. Completion wording disclaims answer accuracy. Secondary diagnostics and inactive backends remain collapsed by default.

The minimum dashboard width remains 520 points; this acceptance exercised 720 and 1200 points, not every possible width. Screenshots show the top viewport, not a stitched full scroll surface; lower content is intentionally reached by vertical scrolling. Contrast was visually inspected, not certified by a numerical contrast-ratio audit. macOS 13 fallback compiles under the deployment target but was not visually run on a macOS 13 host. Larger primary text does not claim to scale every diagnostic or numerical label. This deterministic UI evidence is not proof of a live LocalOCR session or real model execution.

No install, publication, notarization, merge, distribution signing, or release occurred. Unit tests and Release builds explicitly disabled signing. The required UI test workflow used the project's existing automatic Apple Development signing for temporary Debug app/test runners; no identity, signing setting, identifier, or entitlement was changed. Source coordination retains the final independent-review gate.
