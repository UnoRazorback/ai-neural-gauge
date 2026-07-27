# Task 6 — Settings, login item, and alerts

## Delivered

- Persisted validated settings for menu metric, adaptive refresh, notification enablement, threshold durations, system-condition notifications, and cooldown.
- Canonical expanded `AlertThresholds` is now in `Alerts`; `HealthEvaluator` consumes that single type.
- Sustained CPU and memory alerts with per-condition clearing and cooldown behavior, plus immediate serious-thermal and critical-memory-pressure conditions using correlation-safe wording.
- macOS 13-compatible `SMAppService.mainApp` launch-at-login controller with enabled, disabled, approval-required, and failure states.
- Opt-in notification authorization and delivery using `UNUserNotificationCenter`; authorization is only requested from the Settings toggle action.
- Settings UI has General, Monitoring, and Notifications sections; alert controls are disabled until notifications are enabled and errors are presented inline.
- App model applies persisted cadence/threshold changes and evaluates successful snapshots for alerts.

## Tests and verification

- TDD RED run completed first: the focused Task 6 test command failed because the new Task 6 interfaces did not yet exist.
- Focused settings/alerts/login test suite passed after implementation.
- Full suite passed with Xcode 27 beta 4 / arm64:

  `DEVELOPER_DIR="/Users/scott/Downloads/Xcode-beta.app/Contents/Developer" xcodebuild test -quiet -project "AI Neural Gauge.xcodeproj" -scheme "AI Neural GaugeTests" -destination "platform=macOS,arch=arm64" -derivedDataPath /tmp/task6-full.4dzN9o`

- The suite contains 63 XCTest methods. `git diff --check` is clean.

## Notes

- Xcode emits existing test-host and XCTest deployment-target warnings while the command still exits successfully; no Task 6 compiler warnings or test failures were reported.
