# Privacy

AI Neural Gauge 0.3.1 is a local monitoring utility. It contains no analytics, advertising, tracking SDK, crash-report upload, account system, cloud synchronization, or remote telemetry. The app does not send monitoring data to the developer or any third party.

## Data sources

The app may read the following local sources while monitoring is active:

| Source | Data read | Purpose |
|---|---|---|
| `/bin/ps` | PID/parent PID, executable and command line, CPU, memory percentage, and resident memory | Classify AI-related processes and aggregate their current resource use |
| Mach APIs | System and per-core CPU counters, memory and swap information | Describe whole-Mac load and unified-memory health |
| IOKit power APIs | AC/battery source and charge state | Select battery-aware refresh behavior and explain power context |
| `/usr/sbin/ioreg` | GPU fields exposed by `IOAccelerator` | Show available GPU status without elevated privileges |
| Ollama loopback API | Loaded model name, loaded size, and `size_vram` when provided at `http://127.0.0.1:11434/api/ps` | Identify locally resident Ollama models |
| LM Studio loopback API | Loaded model identifiers and state at `http://127.0.0.1:1234/api/v0/models` | Identify locally loaded LM Studio models |
| Codex and Claude Code session logs | Recent JSONL metadata including model, token counts, modification time, and session presence | Indicate recent local AI-tool activity |
| Browser Automation | Title and URL of the active tab in each visible supported browser window | Classify whether a supported AI web service is active |
| Shared local activity ledger, when configured | Content-free participating-app activity metadata; never prompts, responses, filenames, paths, document content, extracted values, or error messages | Show **App reported** participating-app activity without inferring it from system processes or daemons |
| Embedded AI Roundtable reporter, when launched by a cooperating client | Fixed allowlisted participant/role, phase, stage, execution route, random operation identifiers, validated local PID/start identity, timestamps, lifecycle, and safe outcome | Report Roundtable activity through an independently versioned ledger without storing prompts, answers, ports, raw exceptions, or credentials |

The app does not connect to non-loopback AI service endpoints. Normal macOS framework behavior, such as notification delivery by the operating system, remains controlled by macOS.

## Polling schedule

| Source | Endpoint or API | Default interval | Minimum interval |
|---|---|---:|---:|
| System metrics | Local macOS APIs | 5s AC / 15s battery | 5s |
| Ollama | `127.0.0.1:11434/api/ps` | 15s | 15s |
| LM Studio | `127.0.0.1:1234/api/v0/models` | 15s | 15s |

The minimum interval column describes scheduled/configured polling. A manual
refresh intentionally bypasses that scheduled floor and samples immediately.
If manual refresh requests overlap, concurrent workload refreshes are coalesced
so they share one in-flight local-endpoint request instead of starting
duplicate requests.

Backend labels use only loopback responses and local observation time. A model
reported as loaded or resident by Ollama or LM Studio is not proof of active
inference. If a backend does not expose activity state, the app says
**Activity unavailable** rather than inferring activity from model residency.

## Transient sensitive values

Process command lines, browser titles/URLs, and local JSONL contents are transient classification inputs. Browser classification retains only the browser name, a recognized service category, and observation time. Session scanners retain only derived activity metadata. AI Neural Gauge does not persist or transmit prompts, completions, browser titles, browser URLs, process arguments, or raw session-log records.

## Storage and retention

- Participating apps can report content-free on-device model activity through a shared local ledger.
- Apps that do not participate are invisible to this feature.
- AI Neural Gauge does not measure per-app Neural Engine utilization.
- Active records expire with a 45-second lease; recent completion records expire within 24 hours and can be cleared.
- The ledger contains no prompts, responses, filenames, paths, document content, extracted values, or error messages and is not synchronized through iCloud.
- Local AI Activity v1 and Roundtable Activity v2 are read independently. A malformed or unavailable source fails closed without being rendered as zero and without disabling the other source.
- On iOS and iPadOS, participating-app records can be read only while AI Neural Gauge is in the foreground or during system-granted background execution; delivery is not immediate, continuous, or complete while the app is suspended.
- Current snapshots and the short trend buffer are held only in memory and are discarded when the app exits.
- There is no persistent monitoring history.
- User-selected preferences—refresh cadence, menu-bar mode and metric, notification thresholds, and per-alert one-hour mute expirations—are stored locally with macOS preferences.
- Notification authorization and launch-at-login registration are managed by macOS.

The source configures the Gauge app and embedded reporter helper for the same App Group. Source configuration is not proof that an installed copy is correctly signed, entitled, notarized, or receiving cooperating-app reports.

## Permissions and control

Browser inspection requires macOS Automation permission and remains useful only for browsers the user authorizes. Notification access is requested only after the user enables notifications. Either permission can be revoked in System Settings without disabling core process and system-health monitoring.

Pausing monitoring stops scheduled samples. Quitting the app clears all in-memory monitoring state.

The reporter is not a daemon, login item, or standalone background service. It runs only when a cooperating Roundtable client launches the helper embedded in Gauge. Stopping that client integration prevents new reports; active leases expire within 45 seconds, recent records expire within 24 hours and can be cleared, and uninstalling Gauge removes the helper.

## Network behavior

The only application-initiated HTTP requests are short-timeout status requests to the loopback addresses listed above. AI Neural Gauge has no updater, public-IP lookup, analytics endpoint, or internet telemetry endpoint.

The current App Sandbox compatibility evidence is documented in
[docs/app-store-sandbox-compatibility.md](docs/app-store-sandbox-compatibility.md).

## Questions

Privacy issues should be reported through the repository issue tracker without attaching private prompts, session logs, browser history, or full process listings.

## Opt-in local task attribution

The `scripts/gauge-task` launcher writes version, random task UUID, a user-selected generic label (80 characters maximum), application category, root PID and start time, heartbeat, lifecycle state, and optional numeric progress counts. It never writes the command, command arguments, working directory, progress-file path, prompts, or output. Labels are visible to local users with access to the metadata directory; choose labels accordingly.

Metadata lives in `~/Library/Application Support/AI Neural Gauge/Tasks`, in atomically replaced UUID-named JSON files (4 KB maximum). The launcher creates private files and a private directory. The app reads at most 256 files, ignores malformed or symbolic-link files, and removes decodable UUID-named records older than 10 minutes on its next refresh. If the app is not running, files remain until its next refresh or manual removal. Heartbeats older than 30 seconds lose live attribution. Disabling monitoring stops reads and cleanup.

The app verifies the root PID's start time before following the current parent chain. Overlapping registered trees remain unassigned where ownership is ambiguous. Attribution is process-tree evidence, not proof of productive work. Reparented or detached workers cannot reliably be followed. General application overhead and jobs launched without the wrapper stay shared/unattributed. Task progress is reported by the job and is not inferred from CPU use. Resource histories are retained only in memory for 10 minutes. No task metadata or resource history is sent over the network.
