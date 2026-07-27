# AI Neural Gauge v0.3 Design

## Product

AI Neural Gauge is a native macOS menu-bar utility that explains how AI applications and local AI workloads affect the Mac. Version 0.3 replaces the existing AI Resource Monitor AppKit interface with a focused SwiftUI application while retaining and modernizing the proven sampling and classification logic.

The product name, application name, repository name, bundle display name, and documentation name are **AI Neural Gauge**. The repository directory is `ai-neural-gauge`.

## Goals

- Launch silently as a menu-bar utility without showing a Dock icon or opening a window.
- Make current AI resource impact understandable at a glance.
- Explain whether AI activity is materially affecting system health, battery life, memory, or thermals.
- Adapt monitoring overhead to the Mac's power state.
- Preserve detailed process, workload, CPU-core, and GPU information in a full dashboard.
- Provide a clean, shareable, privacy-conscious open-source Git project.

## Non-goals

- Persistent historical storage beyond the running session.
- Cloud account billing or API-cost aggregation.
- Remote telemetry, analytics, crash reporting, or synchronization.
- Intel Mac support for v0.3.
- Reliance on macOS 27-only APIs.

Persistent history, multi-Mac comparison, CSV export, and spend tracking are candidates for v0.4.

## Platform and Toolchain

- Development toolchain: **Xcode 27 beta 4, build 27A5228h**.
- Swift language: Swift 6.4 with strict concurrency checking.
- User interface: SwiftUI.
- Minimum deployment target: macOS 13.0.
- Supported architecture: Apple silicon (`arm64`).
- The app must not require macOS 27-only APIs. Newer APIs may be used only behind availability checks with a macOS 13-compatible path.
- External runtime dependencies are not permitted in v0.3.

## Identity and Icon

The primary visual identity is the approved **Pulse Chip**:

- A rounded-square app icon with a blue-to-violet gradient.
- A white processor outline crossed by a resource pulse waveform.
- A simplified single-color chip-and-pulse template image for the menu bar.
- The icon source must be vector-based and stored in the repository.
- The asset catalog must include all macOS app-icon sizes required by Xcode.
- The menu-bar symbol must remain legible at standard and Retina menu-bar sizes and adapt automatically to light and dark appearances.

## Application Architecture

The application is an Xcode macOS app project organized into focused units:

- `App`: application entry point, scene declarations, commands, and app lifecycle.
- `Monitoring`: orchestration, snapshots, sampling cadence, and retained two-minute trends.
- `Classification`: AI process recognition and process-family grouping.
- `Workloads`: Codex, Claude, Ollama, LM Studio, and browser activity sources.
- `SystemHealth`: power, low-power mode, memory pressure, swap, thermal state, available memory, and system CPU.
- `Policy`: adaptive refresh and overall health-state evaluation.
- `Alerts`: notification authorization, threshold evaluation, and cooldown state.
- `Settings`: persisted user preferences and launch-at-login management.
- `MenuBar`: compact status presentation and controls.
- `Dashboard`: full detail window and reusable visual components.
- `Permissions`: browser Automation and notification status presentation.

Sampling and platform operations are isolated behind protocols so policy and presentation behavior can be unit-tested without executing system commands.

## Application Lifecycle

AI Neural Gauge uses a SwiftUI `MenuBarExtra` as its primary scene and a separate SwiftUI window scene for the full dashboard.

On launch:

1. No Dock icon is shown.
2. No window is opened or activated.
3. Monitoring begins using the refresh policy selected from saved settings and current power state.
4. The menu-bar label transitions from an unavailable state to the first sampled state.

The menu-bar presentation includes:

- Overall state and the configured compact metric.
- Current AI CPU and AI memory.
- The leading AI resource consumer.
- Power and health warnings when present.
- Open Full Dashboard.
- Refresh Now.
- Pause or Resume Monitoring.
- Settings.
- Quit AI Neural Gauge.

Closing the full dashboard does not quit the app. Pausing monitoring preserves the last snapshot, clearly marks it as paused, and stops scheduled sampling until resumed or manually refreshed.

## Settings

Settings persist locally using `AppStorage`/`UserDefaults` and include:

- Menu-bar metric: state only, AI CPU, or AI memory.
- AC refresh interval: 2, 5, or 15 seconds; default 5 seconds.
- Battery refresh interval: 5, 15, or 30 seconds; default 15 seconds.
- Automatically use the battery interval while unplugged; default enabled.
- Automatically use the battery interval in Low Power Mode; default enabled.
- Launch at login; default disabled.
- Notifications master switch; default disabled.
- AI CPU threshold and sustained duration.
- AI memory threshold and sustained duration.
- Notify for serious/critical thermal state.
- Notify when memory pressure becomes critical.
- Notification cooldown; default 15 minutes.

Invalid or obsolete persisted values fall back to documented defaults.

## Adaptive Sampling

The refresh policy chooses one interval from settings and live system state:

1. If monitoring is paused, no scheduled sample is produced.
2. If Low Power Mode adaptation is enabled and Low Power Mode is active, use the battery interval.
3. If battery adaptation is enabled and the Mac is not connected to AC power, use the battery interval.
4. Otherwise use the AC interval.

The interval is recalculated when settings, power source, or Low Power Mode changes. Expensive activity sources retain their own slower polling caches. Sampling occurs away from the main actor; only published view state is updated on the main actor.

## Monitoring Data

Each snapshot contains:

- Timestamp and sampling status.
- Classified AI processes and app-family groups.
- AI CPU as both summed per-core percentage and percentage of the whole Mac.
- AI resident memory and process count.
- Per-core CPU utilization.
- Available GPU telemetry and its reliability/status.
- Detected workload activities and their source.
- System CPU utilization.
- Available physical memory.
- Memory pressure level.
- Swap used.
- Thermal state.
- AC/battery power state.
- Low Power Mode state.
- Battery charge percentage when available.
- Current retained trend samples.
- Permission and source errors suitable for display.

The trend remains in memory, holds the most recent two minutes according to timestamps rather than a fixed sample count, and resets on app termination.

## Health Evaluation

The app evaluates an overall state:

- **Normal:** no material health threshold is crossed.
- **Elevated:** AI activity is notable, memory pressure is warning, thermal state is fair, swap is rising, or the Mac is running a local model on battery.
- **Heavy:** memory pressure is critical, thermal state is serious or critical, or a configured sustained AI CPU/RAM threshold is crossed.
- **Unavailable:** no valid snapshot has been collected.
- **Paused:** sampling is intentionally stopped.

The state includes one primary plain-language explanation chosen by severity and specificity. Examples:

- “Claude is using 4.2 GB, but memory pressure is normal.”
- “Ollama is driving high GPU activity while this Mac is on battery.”
- “AI memory use is elevated and macOS memory pressure is critical.”

The evaluation must distinguish direct measurements from inferred attribution.

## Full Dashboard

The dashboard prioritizes decisions before diagnostics:

1. Overall state and explanation.
2. AI CPU, AI memory, memory pressure, power, and thermal summary.
3. Leading AI app and active workload.
4. Two-minute CPU and memory trends.
5. Active AI app groups with expandable process details.
6. Per-core CPU and GPU details.
7. Advanced source confidence and permission diagnostics.

The interface supports light and dark appearances, Dynamic Type where macOS provides it, VoiceOver labels, keyboard navigation, window resizing, and reduced motion.

## Permissions and Errors

The application never silently represents an unavailable source as “no activity.”

- Browser Automation denial or failure appears as “Browser activity unavailable” with an explanation and an action that opens the relevant System Settings location when possible.
- Notification authorization state is visible in Settings.
- Unsupported GPU or Neural Engine telemetry is labeled unavailable, not zero.
- Failed command or local-service sampling retains other valid snapshot sections and exposes a concise source-level diagnostic.
- No error dialog is presented repeatedly during periodic sampling.

## Notifications

Notifications are opt-in. The app requests authorization only after the user enables notifications.

Threshold alerts require the condition to remain true for the configured sustained duration. A condition may not notify again until the cooldown expires or it first clears and later recurs. Critical memory pressure and serious/critical thermal alerts use the same cooldown mechanism.

Notification content identifies the condition and leading AI app when attribution is reliable. It never claims a process caused a system-wide condition when only correlation is known.

## Launch at Login

Launch at login uses `SMAppService.mainApp` where available. Settings displays the actual registration status and reports registration failures inline. No LaunchAgent plist is installed by v0.3.

## Privacy

- All monitoring and retained history remain on the Mac.
- The app sends no telemetry.
- Local HTTP calls are limited to supported loopback AI services such as Ollama and LM Studio.
- Browser inspection reads only the title and URL of active tabs in visible browser windows.
- Command arguments and local session-log details are used only for on-device classification and presentation.
- The README documents every accessed data source and permission.

## Repository and Distribution

The repository includes:

- Xcode project and source.
- Unit and UI test targets.
- Vector icon source and asset catalog.
- MIT license.
- Contributor-oriented README.
- Privacy and permission documentation.
- Build and test commands.
- A release script that creates a clean, versioned ZIP from an archive/export.

Generated build products, Derived Data, user Xcode state, visual-companion files, and local credentials are excluded from Git.

The v0.3 release is ad-hoc signable for local use. Developer ID signing and notarization are documented but not required to complete the local v0.3 build.

## Migration from AI Resource Monitor

The existing Downloads project is read-only reference material and remains untouched. Reusable classifier, parser, grouping, workload, GPU, and formatter behavior is migrated into the new project with tests. AppKit view code, shell-based login-item installation, stale absolute paths, copied build artifacts, and old product naming are not migrated.

## Testing and Acceptance

Unit tests cover:

- AI process parsing, classification, and grouping.
- Workload parsing and source formatting.
- Adaptive interval selection for AC, battery, Low Power Mode, and pause.
- Two-minute timestamp-based trend retention.
- Overall state severity and explanation selection.
- Sustained alert thresholds, clearing, and cooldown.
- Settings defaults and invalid-value fallback.
- Menu-bar title formatting.
- Permission and unavailable-source presentation.

Acceptance checks:

- A clean checkout builds with Xcode 27 beta 4 (`27A5228h`).
- All tests pass under the same toolchain.
- Launching the app produces a menu-bar item without a Dock icon or window.
- The full dashboard opens only after explicit user action.
- Pause, resume, refresh, Settings, and Quit work from the menu-bar presentation.
- Refresh cadence changes correctly when switching between AC, battery, and Low Power Mode.
- The app remains useful when browser Automation, GPU telemetry, or notifications are unavailable.
- The generated app bundle is arm64, identifies itself as AI Neural Gauge, contains the approved icon, and reports version 0.3.0.
