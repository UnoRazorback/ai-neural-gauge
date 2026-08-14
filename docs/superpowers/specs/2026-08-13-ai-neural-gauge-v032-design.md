# AI Neural Gauge v0.3.2 Design

**Date:** 2026-08-13
**Status:** Approved design
**Target:** `v0.3.2-beta.1`, marketing version `0.3.2`, build `5`

## Goal

Make AI Neural Gauge easier to identify, configure, recover, and test without weakening its local-only privacy boundary or silent-launch behavior. This release combines the previously approved About and notification-recovery work with a broader usability pass covering setup diagnostics, backend troubleshooting, alert presets, empty states, accessibility, and documentation.

Persistent history, export, multi-Mac comparison, and Pro packaging remain outside this release.

## Product Principles

- The app continues to launch silently as a menu-bar utility. No first-run, About, Settings, or dashboard window opens automatically.
- Optional features such as notifications, launch at login, Ollama, and LM Studio are never presented as required failures.
- The app does not perform a background update check. A user action may open the public GitHub release page in the default browser.
- Diagnostics never include prompts, completions, filenames, browser titles or URLs, process arguments, credentials, raw local logs, or model names.
- Backend connection tests remain numeric-loopback-only, proxy-disabled, short-timeout requests using the existing hardened transport.

## Navigation and Information Architecture

The Settings window becomes a native four-section interface:

1. **General** — menu-bar display, compact metric, launch at login, and reset presentation settings.
2. **Monitoring** — refresh behavior, Setup & Diagnostics summary, source availability, and backend troubleshooting.
3. **Alerts** — notification authorization, app delivery preference, test delivery, presets, custom thresholds, cooldown, and active mutes.
4. **About** — product identity, version/build, compatibility, privacy summary, support links, safe diagnostics, and reset actions.

The menu-bar panel adds:

- **Setup & Diagnostics** near Open Dashboard.
- **About AI Neural Gauge** near Settings and Quit.

Both actions open explicit windows or Settings sections and activate the app. They do not alter monitoring state.

## About AI Neural Gauge

The About view shows:

- Pulse Chip app icon and product name.
- Marketing version and build read from the installed bundle at runtime.
- Supported platform: Apple silicon and macOS 13 or later.
- Local-only privacy summary.
- **View Latest Release**, **Send Feedback**, and **Privacy Policy** links.
- **Copy Diagnostics**.

Version and build must come from `CFBundleShortVersionString` and `CFBundleVersion`; user-visible values must not be duplicated as source constants.

The public links are compile-time HTTPS URLs to the project's GitHub release, feedback, and privacy pages. Opening a link is an explicit user action. The app performs no HTTP request to check a version in the background.

### Privacy-Safe Diagnostics

Copied diagnostics use stable plain text with the following fields:

- AI Neural Gauge version and build
- macOS version and build
- Mac model identifier
- architecture
- menu-bar display mode and selected compact metric
- monitoring paused/running state
- age and availability of the latest macOS process sample
- notification authorization state and app delivery preference
- Ollama and LM Studio availability state without model names or failure payloads

Failure details are normalized to safe categories such as `not running`, `connection failed`, `response invalid`, `timed out`, or `activity unavailable`. Raw URLs, response bodies, process details, and filesystem paths are excluded.

The copied block ends with a reminder to review the text before sharing it.

## Setup & Diagnostics

Setup & Diagnostics is an on-demand status view, not an onboarding gate. It never opens on launch and does not show a badge solely because an optional feature is unused.

It contains five independently evaluated checks:

1. **Core monitoring** — latest local macOS sample available, stale, paused, or unavailable.
2. **Ollama** — backend state and last check time.
3. **LM Studio** — backend state and last check time.
4. **Notifications** — not requested, blocked, available but disabled in the app, or enabled.
5. **Launch at login** — optional enabled/disabled status or registration error.

Only a core-monitoring failure is shown as requiring attention. Optional disabled or absent integrations use neutral language.

The view provides **Refresh All**. This invokes the existing forced refresh and coalesces with an in-flight request. It does not create another repeating timer or bypass the loopback transport boundary.

## Backend Troubleshooting

Ollama and LM Studio each use the same normalized state component:

- **Active** — explicit backend evidence supports current inference activity.
- **Loaded** — a model is resident, but active inference is not proven.
- **Idle** — the backend explicitly reports no active work.
- **Activity unavailable** — reachable, but the backend cannot prove activity.
- **Not running** — the loopback service refused or did not accept a connection.
- **Connection failed** — another safe transport failure category.

Each backend row shows provenance and the most recent check time. Available actions are:

- **Test Connection** — one immediate coalesced loopback request for that backend.
- **Refresh** — refreshes current monitoring state.
- **Troubleshooting Help** — opens bundled local guidance. It does not open an arbitrary backend-supplied URL.

Testing a connection must not start, stop, load, unload, or reconfigure a backend.

## Notification Authorization and Delivery

The design separates macOS authorization from the user's app-level delivery preference.

### States

**Not requested**

- Show **Allow Notifications**.
- The action calls the system authorization request after explicit user input.
- If allowed, the app-level preference becomes enabled.
- If declined, the state becomes Blocked and the app preference remains disabled.

**Blocked by macOS**

- Show a warning that macOS is blocking delivery.
- Show **Open Notification Settings**.
- Do not present a toggle that appears to enable delivery and immediately snaps back.

**Authorized or provisional**

- Show the app-level **Enable notifications** toggle.
- Show **Send Test Notification** when app delivery is enabled.
- Disabling the app preference does not revoke macOS authorization.

**Unknown or unavailable**

- Show a truthful unavailable state and a retry action.
- Do not persist an enabled preference.

### Recovery

Open Notification Settings uses the stable macOS Notifications Settings deep link with System Settings as a fallback. Failure to open either surface produces a visible error with a Retry action.

The controller refreshes authorization when:

- Settings or Setup & Diagnostics appears.
- the app becomes active after visiting System Settings.
- a notification is about to be delivered.
- the user explicitly presses Refresh.

If authorization is revoked while the app runs, delivery stops, the app preference becomes ineffective, and the UI immediately reports Blocked. The user's prior app preference may be retained separately as intent, but effective delivery is always derived from current system authorization and preference together.

### Test Notification

The test notification title is `AI Neural Gauge` and its body is `Notifications are working.` It uses the production delivery service but is explicitly marked as a test request.

A test notification:

- does not evaluate thresholds;
- does not update alert cooldown state;
- does not create or clear an inline alert;
- does not change mute expirations;
- reports delivery errors in Settings.

## Alert Presets

Alerts provide four modes: Quiet, Balanced, Sensitive, and Custom.

Preset application always shows the exact resulting values before confirmation. Applying a preset changes only alert thresholds, sustained durations, serious-thermal and critical-memory toggles, and cooldown. It does not change monitoring cadence, notification authorization, or app delivery preference.

### Sensitive

- AI CPU: 60% sustained for 30 seconds
- AI memory: 20% of installed physical memory, rounded up to the next whole GB with a 2 GB minimum
- AI memory sustained for 30 seconds
- serious thermal and critical memory-pressure alerts enabled
- 5-minute cooldown

### Balanced

- AI CPU: 80% sustained for 60 seconds
- AI memory: 25% of installed physical memory, rounded up to the next whole GB with a 4 GB minimum
- AI memory sustained for 60 seconds
- serious thermal and critical memory-pressure alerts enabled
- 15-minute cooldown

### Quiet

- AI CPU: 90% sustained for 5 minutes
- AI memory: 40% of installed physical memory, rounded up to the next whole GB with a 6 GB minimum
- AI memory sustained for 5 minutes
- serious thermal and critical memory-pressure alerts enabled
- 30-minute cooldown

Memory thresholds are capped at installed physical memory. Editing any individual preset-controlled field changes the displayed mode to Custom without discarding the edited values.

**Reset Alert Settings** restores Balanced values for the current Mac after confirmation. Existing alert mutes are preserved unless the user separately chooses **Clear All Mutes**.

## Empty and Unavailable States

All empty states explain what is known and what the user can do:

- No supported local backend detected: monitoring still works for supported AI processes and system health.
- Backend not running: state is neutral and includes local troubleshooting help.
- Loaded but activity unavailable: explicitly says residency is not proof of inference.
- macOS process metrics unavailable: identifies the missing source without implying zero activity.
- Monitoring paused: keeps the last sample labeled as paused/stale and offers Resume.
- Notifications blocked: offers the recovery action instead of a dead toggle.

No unavailable value is rendered as numeric zero.

## Accessibility and Keyboard Behavior

- Every actionable control receives a stable accessibility identifier and descriptive label.
- Settings sections, authorization state, backend rows, preset summary, About version/build, and diagnostics copy status are accessible to VoiceOver.
- Keyboard users can move through every control in reading order.
- Existing shortcuts remain: Command-D dashboard, Command-R refresh, Command-comma Settings, and Command-Q quit.
- About and Setup & Diagnostics receive discoverable menu actions without conflicting global shortcuts.

Parent accessibility identifiers must not propagate over child controls. UI acceptance uses platform-correct AXTitle or AXValue assertions where SwiftUI/AppKit expose labels through those properties.

## Error Handling

- Authorization request failures show a safe localized message and retain disabled effective delivery.
- Notification delivery errors remain visible until a successful retry or dismissal.
- Deep-link failures fall back to opening System Settings; dual failure is reported without crashing.
- Backend tests preserve the previous result while showing the new attempt in progress; cancellation or timeout produces a safe state.
- Diagnostics-copy failure does not modify the pasteboard.
- Bundle metadata missing at runtime displays `Version unavailable` rather than a fabricated version.
- Preset confirmation is transactional: cancel changes nothing; apply changes every preset-controlled field together.

## Testing

### Unit tests

- bundle version/build formatting and missing metadata
- privacy-safe diagnostics allowlist and prohibited-content checks
- all notification authorization-state presentations
- not-requested allow/deny flows
- denied recovery and deep-link fallback
- refresh on app activation
- effective delivery from authorization plus app preference
- test notification isolation from cooldown, alerts, and mutes
- preset calculations across 8 GB, 16 GB, 24 GB, 32 GB, 64 GB, and 128 GB Macs
- preset-to-Custom transitions and transactional reset
- backend troubleshooting state normalization
- stale, paused, empty, and unavailable state wording

### Signed UI tests

- silent launch remains intact
- opening About from the menu bar and reading version/build
- copying diagnostics and verifying the safe field set
- not-requested, blocked, authorized-disabled, and authorized-enabled notification fixtures
- Open Notification Settings action wiring
- Send Test Notification action wiring
- applying and canceling alert presets
- opening Setup & Diagnostics and testing backend rows
- keyboard and accessibility identifiers for all new controls

System permission dialogs are represented by injected authorization fixtures in repeatable automation. Final installed acceptance manually verifies the real macOS prompt and denied-recovery path on a clean test authorization state.

### Release verification

- full unit and signed UI suite under the selected Xcode toolchain
- Release archive, Developer ID signature, hardened runtime, notarization, stapling, Gatekeeper, arm64, minimum macOS, icon, and LSUIElement verification
- ZIP/checksum creation and extracted-artifact verification
- silent launch, menu-bar operation, About, Settings, Setup & Diagnostics, notification test, and clean quit on the MBA
- installation smoke test on the MBP and Mac mini when online

## Documentation

Update README, PRIVACY, ROADMAP, tester guidance, screenshots, release notes, and feedback instructions. Documentation must distinguish:

- system authorization from app delivery preference;
- backend reachability from proven active inference;
- manual release-page links from background update checks;
- safe copied diagnostics from private prompts or activity data.

## Out of Scope

- Persistent history or export
- Automatic updates or Sparkle integration
- App Store or Pro purchase work
- Non-loopback backend discovery
- Starting, stopping, loading, or unloading models
- Prompt, completion, browser-history, or raw-log capture
- Remote telemetry or diagnostics upload
