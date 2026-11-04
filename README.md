# AI Neural Gauge

![Neural Dial app icon](AI%20Neural%20Gauge/Assets.xcassets/AppIcon.appiconset/AppIcon-128.png)

AI Neural Gauge is a private, local-first macOS menu-bar monitor for understanding how AI workloads affect an Apple-silicon Mac. It keeps the glance tiny, then provides a decision-first dashboard when you need the explanation.

## What does it answer?

- Is an AI workload active, and which application or local model is leading it?
- How much whole-Mac CPU and unified memory are classified AI processes using?
- Are memory pressure, swap, thermal state, power source, or Low Power Mode becoming the bottleneck?
- Is the current reading live, stale, unavailable, or paused?
- Which measurements came from macOS, a loopback model service, a browser, or a local session log?

## Screenshot

![AI Neural Gauge dashboard showing current impact, active workload, trends, and source diagnostics](docs/images/dashboard.png)

## Features

- Silent `MenuBarExtra` launch with the accessible Neural Dial template glyph and three selectable detail modes: Minimal (icon only), Compact (one chosen AI CPU or memory metric), and Diagnostic (AI CPU and memory together). Compact with AI memory is the default.
- Native SwiftUI dashboard for health, AI CPU/memory, process groups, short in-memory trends, per-core CPU, GPU availability, and source diagnostics.
- Process classification that groups known AI apps and helpers while showing confidence rather than claiming false precision.
- Apple-silicon health sampling for CPU, unified-memory pressure, swap, thermal state, battery/AC power, and Low Power Mode.
- Local workload context from Ollama, LM Studio, recent Codex/Claude Code session metadata, and supported active browser tabs, with explicit Active, Loaded, Idle, Disconnected, and Activity unavailable backend states.
- Battery-aware refresh intervals, pause/manual refresh, launch at login, and opt-in sustained alerts with severity, the triggering condition, local correlation context when available, and a suggested action.
- Per-alert-kind **Mute for 1 hour** controls plus a Settings list for reviewing or clearing active mutes; muting one kind does not suppress another.
- Provenance labels distinguish **macOS sampled**, **Backend reported**, **App reported**, and **Estimated** values throughout diagnostic views.
- A content-free, embedded `ai-gauge-reporter` lets cooperating AI Roundtable runs report participant, panel role, phase, stage, execution route, lifecycle, and safe outcome without exposing prompts or responses.
- Explicit stale and unavailable states; failed samplers are never silently rendered as zero.
- No analytics, crash reporting, remote telemetry, persistent monitoring history, or third-party runtime dependencies.

## Requirements

- Apple-silicon Mac (`arm64`).
- macOS 13.0 or later.
- To build: Xcode 27.1, exactly build `27A9275`.

The release scripts use `DEVELOPER_DIR` when supplied, then
`XCODE_BETA_PATH`, then the active developer directory from `xcode-select`.
For example:

```bash
DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer" \
xcodebuild -version

DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer" \
xcodebuild build \
  -project "AI Neural Gauge.xcodeproj" \
  -scheme "AI Neural Gauge" \
  -destination "platform=macOS,arch=arm64"
```

The version check must print both `Xcode 27.1` and `Build version 27A9275`. The exact pin is centralized in `scripts/release-toolchain.sh` and enforced by both build and verification scripts; update its positive and negative tests when adopting another toolchain.

## Privacy and local data sources

AI Neural Gauge sends no telemetry. Sampling and classification happen on the Mac, and the rolling trend exists only in memory. Settings such as refresh intervals, menu mode, alert choices, and active one-hour alert mutes are stored locally.

The app reads:

- `/bin/ps` for current process identifiers, names, command lines, CPU, and resident memory;
- Mach and IOKit APIs for CPU counters, memory, power, and related system-health values;
- `/usr/sbin/ioreg` for GPU fields exposed by the current Mac and macOS version;
- loopback-only Ollama (`127.0.0.1:11434`) and LM Studio (`127.0.0.1:1234`) status endpoints;
- recent local Codex and Claude Code JSONL session metadata for model/token activity;
- titles and URLs of active tabs in visible supported browser windows, only long enough to classify supported AI services;
- a configured shared local activity ledger containing only participating-app, content-free activity metadata. AI Roundtable records use fixed, allowlisted participant/role/phase/stage/route values and never store the loopback port.

Prompts, completions, browser titles, URLs, process arguments, and local session-log contents are not persisted or transmitted by the app. See [PRIVACY.md](PRIVACY.md) for the complete data and retention contract.

System metrics default to a 5-second interval on AC power and 15 seconds on
battery. Scheduled polling of Ollama and LM Studio has a 15-second floor.
Manual refresh intentionally samples immediately, bypassing that scheduled
floor, and overlapping manual workload refreshes are coalesced. See the dated
[App Store sandbox compatibility matrix](docs/app-store-sandbox-compatibility.md)
for the current capability evidence and limitations of a possible sandboxed
edition.

## Permissions

### Browser Automation

Browser workload classification is optional. macOS asks for Automation access the first time the app attempts to inspect supported browsers. To review or change access:

1. Open **System Settings → Privacy & Security → Automation**.
2. Find **AI Neural Gauge**.
3. Enable only the browsers you want it to inspect.

If access is denied, the dashboard reports the browser source as permission denied; core process and system monitoring continue.

### Notifications

Notifications are off by default and are requested only after you enable them:

1. Open AI Neural Gauge **Settings**.
2. Turn on **Enable notifications**.
3. Approve the macOS prompt.
4. Choose sustained CPU/memory durations, system-health rules, and cooldown.

You can revoke access in **System Settings → Notifications → AI Neural Gauge**. Launch at login is also opt-in from Settings.

## Development and tests

Open `AI Neural Gauge.xcodeproj`, or run the complete unit and UI suite:

```bash
DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer" \
xcodebuild test \
  -project "AI Neural Gauge.xcodeproj" \
  -scheme "AI Neural Gauge" \
  -destination "platform=macOS,arch=arm64" \
  -derivedDataPath /tmp/ai-neural-gauge-derived
```

Focused unit tests can use the `AI Neural GaugeTests` scheme. Contributions must follow [CONTRIBUTING.md](CONTRIBUTING.md).

## Release build

```bash
DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer" \
scripts/build-release.sh

release_verify_dir="$(mktemp -d /tmp/ai-neural-gauge-release-verify.XXXXXX)"
ditto -x -k \
  "dist/AI-Neural-Gauge-0.3.1-5.zip" \
  "$release_verify_dir"
DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer" \
scripts/verify-release.sh \
  "$release_verify_dir/AI-Neural-Gauge-0.3.1-5/AI Neural Gauge.app"
```

This produces `dist/AI-Neural-Gauge-0.3.1-5.zip` and its separately downloadable `dist/AI-Neural-Gauge-0.3.1-5.zip.sha256` checksum with marketing version 0.3.1 and build 5. Signing, verification, and ZIP creation occur in a temporary local build root so File Provider metadata cannot race the code signature; only the immutable ZIP and checksum are copied into `dist`. The build verifies the checksum before reporting success. The embedded reporter helper is signed and verified before the outer app. The local release is ad-hoc signed for integrity verification by default. If `AI_GAUGE_SIGNING_IDENTITY` is set, the helper and packaged app are signed with that exact identity, hardened runtime, and a timestamp. Public distribution still requires an appropriate Developer ID identity and Apple notarization.

## Known telemetry limitations

- Participating apps can report content-free on-device model activity through a shared local ledger.
- Apps that do not participate are invisible to this feature.
- AI Neural Gauge does not measure per-app Neural Engine utilization.
- Active records expire with a 45-second lease; recent completion records expire within 24 hours and can be cleared.
- The ledger contains no prompts, responses, filenames, paths, document content, extracted values, or error messages and is not synchronized through iCloud.
- On iOS and iPadOS, participating-app records can be read only while AI Neural Gauge is in the foreground or during system-granted background execution; delivery is not immediate, continuous, or complete while the app is suspended.
- AI process attribution is classification and correlation, not proof that a process caused a system-wide condition.
- Apple unified memory is shown as unified memory; the app does not pretend it is a discrete VRAM meter.
- `ioreg` GPU keys vary by hardware and macOS release. Missing or unsupported values are labeled unavailable. Neural Engine utilization is not reported.
- Local backend states reflect only what each loopback endpoint can report. A Loaded Ollama or LM Studio model is resident, but residency does not prove active inference; Activity unavailable means the endpoint did not expose enough evidence to distinguish activity.
- Browser inspection covers only the active tab in visible windows of supported browsers and requires Automation permission.
- Recent Codex/Claude activity is inferred from local session metadata and modification time; the app does not inspect prompt text for display.
- The dashboard trend is a short, in-memory session window and resets when the app exits.

The source configures the Gauge app and its embedded reporter helper for the same App Group. A successful source or unsigned build does not prove that an installed copy is correctly signed, entitled, notarized, or receiving cooperating-app reports; those remain separate release and installed-acceptance gates.

The reporter is not a daemon, login item, or independent background service. It runs only when a cooperating Roundtable client launches the embedded helper. Stop using that integration to stop new reports; quitting Gauge stops display and scheduled reads, active leases expire within 45 seconds, and uninstalling Gauge removes the embedded helper. Recent records expire within 24 hours and can be cleared from the app.

## Roadmap and license

The independent product roadmap is in [ROADMAP.md](ROADMAP.md), informed by a feature-level review in [docs/research/comparable-products-2026-07.md](docs/research/comparable-products-2026-07.md). No competitor code or assets were copied.

AI Neural Gauge is available under the [MIT License](LICENSE). Copyright © 2026 Scott Ray.

## Task attribution

Use the opt-in [`gauge-task` launcher](docs/task-attribution.md) for new local jobs. The dashboard can attribute verified process trees, including generic database/compression workers, to a task and show reported progress and a short resource timeline. Other application work stays explicitly shared/unattributed.
