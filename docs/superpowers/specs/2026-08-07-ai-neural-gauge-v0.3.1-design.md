# AI Neural Gauge v0.3.1 Design

## Product boundary

AI Neural Gauge v0.3.1 is a focused refinement release for the public beta. It
makes existing readings easier to interpret, makes local-model states more
truthful, makes alerts more actionable, and lets the user choose how much
information occupies the Mac menu bar.

The release remains a native, local-first SwiftUI menu-bar application for
Apple-silicon Macs running macOS 13 or later. It launches silently, shows no
Dock icon, opens the dashboard only on request, and introduces no third-party
runtime dependency.

## Goals

- Show where diagnostic values came from and how confidently they can be used.
- Distinguish local-backend connectivity, model residency, and inference
  activity without turning incomplete evidence into a factual claim.
- Provide Minimal, Compact, and Diagnostic menu-bar modes, with Compact as the
  default.
- Explain sustained alerts and give the user a safe next action.
- Preserve existing settings and the current low-overhead polling policy.

## Non-goals

- Persistent metric history or history across launches.
- CSV or JSON export.
- StoreKit, a Pro entitlement, or any other paid feature.
- Model performance baselines or throughput-regression analysis.
- Remote discovery, non-loopback backend polling, cloud telemetry, analytics,
  or crash reporting.
- Automatically killing a process, stopping inference, or unloading a model.

Those larger features remain candidates for v0.4.

## Release identity and compatibility

- Marketing version: `0.3.1`.
- Release channel: beta; the first candidate is `v0.3.1-beta.1`.
- Build number: `4`.
- Development and verification toolchain: Xcode 27 beta 4.
- Swift compiler: the compiler bundled with Xcode 27 beta 4; Swift language
  mode remains `6.0`.
- Deployment target: macOS 13.0.
- Architecture: Apple silicon `arm64`.
- Existing bundle identifier, Developer ID signing, hardened runtime,
  notarization, and release packaging remain unchanged.

## Provenance model

Introduce a small value type named `MetricProvenance` with three cases:

- `macOSSampled`: obtained directly from a local macOS API or system command.
- `backendReported`: returned by an identified loopback AI backend.
- `estimated`: inferred from local evidence and not directly reported by the
  operating system or backend.

Each case has a short display title, accessibility description, and explanatory
help text. Provenance describes the origin of a value; it does not replace the
existing available, stale, permission-denied, unsupported, or failed states.

A presentation-layer catalog maps every diagnostic value displayed in the
dashboard to its provenance. The catalog is explicit and testable rather than
derived from user-facing labels. Examples include:

- Whole-Mac and per-process CPU, unified memory, pressure, swap, power, Low
  Power Mode, and thermal state: `macOSSampled`.
- Ollama and LM Studio model names and residency values: `backendReported`.
- Process classification, browser service classification, workload
  correlation, and any inferred activity label: `estimated`.

Dashboard metric cards and advanced diagnostics show compact provenance badges.
The menu-bar label stays visually compact; its accessibility description and
popover detail include provenance where relevant. Help text explains the badge
without claiming that process correlation proves causation.

## Local-backend state model

Add a common `LocalBackendState` model for loopback adapters. It represents:

- `active`: the backend supplies evidence sufficient to report active
  inference.
- `loaded`: one or more models are resident, but the backend does not establish
  current inference activity.
- `idle`: the backend answers and reports no resident or active model.
- `disconnected`: the configured loopback service does not answer.
- `activityUnavailable`: the backend answers, but the response cannot establish
  the requested activity state.

The state carries the backend name, optional safe model identifier, provenance,
sample timestamp, and availability. It never carries prompts, completions,
browser titles, URLs, model contents, arbitrary command arguments, or remote
addresses.

The adapters remain behind the existing workload-sampling boundary. Ollama and
LM Studio parsers translate backend-specific responses into the shared state.
An adapter may emit `active` only when its response contains direct activity
evidence. A loaded model without that evidence appears as **Loaded · activity
unavailable**, never **Active**. A healthy backend with no model appears as
**Idle**. A transport failure appears as **Disconnected**.

When a scheduled request fails after a successful request, the UI may retain
the last successful state as stale. It must show the state age and current
failure together, for example: **Loaded 28s ago · backend disconnected**. A
stale state is never rendered as live and is discarded when it exceeds the
existing two-minute session-retention window.

Polling stays loopback-only. Scheduled Ollama and LM Studio polling retains its
15-second minimum, manual refresh remains immediate, and overlapping requests
remain coalesced.

## Menu-bar modes

Add `MenuBarDisplayMode` with these settings:

### Minimal

Shows only the monochrome Pulse Chip template glyph. Normal, Elevated, Heavy,
Paused, and Unavailable retain the current status treatment and accessible
labels. This mode is intended for narrow MacBook menu bars.

### Compact

Shows the Pulse Chip plus one selected metric. The existing menu-bar metric
choice determines whether the value is AI CPU or AI memory. Compact is the
default for new and migrated installations.

### Diagnostic

Shows the Pulse Chip plus AI CPU and AI memory separated by a compact delimiter.
It favors information density and may occupy more menu-bar width.

All modes use monospaced digits. Stale readings have an explicit stale marker
and an accessibility description that includes the age. Unavailable readings
show `--`, never zero. Paused monitoring retains the last displayable value but
labels it paused.

Settings exposes a **Menu-bar detail** picker for Minimal, Compact, and
Diagnostic. The existing **Compact metric** picker remains visible when Compact
is selected and is disabled or hidden for the other modes.

Existing users keep their selected AI CPU or AI memory preference. Because
v0.3.0 had no display-mode key, absence of that key migrates to Compact. Invalid
stored values also fall back to Compact. No existing monitoring, notification,
refresh, or launch-at-login setting is reset.

## Actionable alerts

Extend `GaugeAlert` so presentation does not have to reverse-engineer behavior
from a sentence. Each alert contains:

- alert kind and severity;
- concise title;
- measured condition;
- configured threshold or system state;
- sustained duration when applicable;
- correlation note when an AI process is only associated with the condition;
- one suggested local action.

Suggested actions are informational and specific:

- sustained AI CPU: pause or finish an AI task if responsiveness or battery
  life is affected;
- sustained AI memory: close an unused model or reduce workload size if memory
  pressure or swap is rising;
- serious thermal state: connect power when appropriate, improve airflow, or
  let the Mac cool before continuing a sustained task;
- critical memory pressure: save work and reduce active workloads.

Both the popover and dashboard alert presentations provide:

- **Adjust Settings**, which opens the existing notification controls;
- **Mute for 1 hour**, which suppresses only that alert kind until a stored
  expiration timestamp.

Suppression is local, reversible, and visible in Settings. It survives an app
restart for the remainder of the hour. The user can clear it early. Suppression
does not pause monitoring, change thresholds, disable other alert types, or
alter the ordinary cooldown. Expired suppression entries are ignored and
removed on the next settings load or update.

System notifications use the structured title and explanation. The first
v0.3.1 release does not add interactive notification-center buttons; the
one-click controls live in the app, avoiding extra notification-category and
lifecycle complexity in this beta.

## UI placement

- The menu-bar label renders the chosen display mode.
- The existing compact popover keeps its decision-first summary, adds one
  current local-backend status row, and includes provenance in that row's
  secondary detail.
- Dashboard metric cards show provenance as secondary metadata rather than as a
  competing headline.
- Active workload rows show the normalized backend state and stale age.
- Advanced diagnostics remains the detailed source/permission view and explains
  provenance badges.
- The current alert is shown in both the popover and dashboard with its
  explanation and suggested action. Both presentations provide Adjust Settings
  and Mute for 1 hour controls.
- Settings contains menu-bar detail, compact metric, and visible active alert
  suppressions without adding a separate settings window hierarchy.

The design retains light and dark appearance support, VoiceOver labels,
keyboard navigation, reduced-motion behavior, and the existing window-size
constraints.

## Data flow and boundaries

1. Existing samplers collect system, process, browser, session, and local
   backend evidence.
2. Backend-specific adapters normalize safe response fields into
   `LocalBackendState`.
3. Snapshot collection retains existing availability and diagnostic behavior
   while carrying normalized backend states.
4. The provenance catalog describes the origin of each presented value.
5. Health and alert evaluators consume the snapshot and settings, then produce
   structured presentation models.
6. Menu-bar, popover, dashboard, notification, and Settings views render those
   models without recreating sampling or policy logic.

Sampling, normalization, policy, persistence, and presentation remain separate
testable units. SwiftUI views do not parse backend JSON, infer provenance, or
calculate suppression expiration.

## Error and availability behavior

- A failed sampler never becomes a zero value.
- Provenance remains visible for stale values but never implies freshness.
- Malformed backend responses produce `activityUnavailable` or the existing
  failed availability with a safe diagnostic; they do not crash or invent a
  model state.
- Disconnected and unsupported are distinct. A service that is not running is
  disconnected; a backend response that lacks an activity capability is
  activity unavailable.
- The last successful backend state is retained only within the bounded running
  session and is labeled with age and failure context.
- Unknown persisted display modes fall back to Compact.
- Invalid or expired suppression timestamps do not suppress an alert.

## Privacy and App Store constraints

The v0.3.1 changes do not expand data collection. All processing remains on the
Mac. Network access remains limited to supported loopback endpoints. The app
does not persist prompts, completions, browser titles, URLs, arbitrary process
arguments, model contents, or local session-log contents.

Only user preferences and alert-suppression expiration timestamps persist in
`UserDefaults`. No persistent monitoring history is introduced. Provenance and
availability wording must remain accurate in both direct-distribution and any
future sandboxed edition. Existing sandbox-probe evidence is rerun before an
App Store claim changes.

## Testing and acceptance

Implementation follows test-driven development. Unit tests cover:

- provenance titles, help text, accessibility text, and every displayed metric
  mapping;
- Ollama and LM Studio normalization for loaded-without-activity, idle,
  malformed, disconnected, and stale transitions; an adapter without explicit
  activity evidence must never produce `active`;
- the 15-second scheduled backend floor and coalesced manual refresh behavior;
- MenuBarDisplayMode persistence, invalid-value fallback, and migration to
  Compact without losing the compact metric;
- label formatting for all three modes across fresh, stale, unavailable, and
  paused states;
- structured alert content for every alert kind;
- one-hour per-kind suppression, restart persistence, early clearing, expiry,
  and independence from cooldown;
- snapshot and view-model propagation of backend state and provenance.

UI tests cover:

- silent menu-bar-only launch remains intact;
- Compact is the default;
- changing Minimal, Compact, and Diagnostic in Settings changes the menu-bar
  presentation;
- Compact can switch between AI CPU and AI memory;
- provenance and backend state are visible and accessible in the dashboard;
- Adjust Settings and Mute for 1 hour operate on the current alert.

Release acceptance requires:

- the complete unit and UI test suite passes using Xcode 27 beta 4;
- the app builds from a clean checkout for Apple silicon and macOS 13;
- no scheduled supported-backend polling occurs faster than every 15 seconds;
- launch remains silent with no Dock icon or automatic dashboard;
- every displayed unavailable value uses an explicit unavailable state rather
  than zero;
- a signed, notarized beta ZIP passes Gatekeeper assessment on the MacBook Air
  and the Mac mini before publication;
- README, privacy documentation, release notes, and the feedback issue describe
  the new behavior without promising unsupported precision.
