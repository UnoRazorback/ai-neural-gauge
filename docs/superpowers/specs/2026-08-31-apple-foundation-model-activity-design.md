# Local AI Activity Reporting Design

**Date:** 2026-08-31
**Status:** Approved cross-platform design
**Initial targets:** AI Neural Gauge v0.3.2; LocalOCR Studio, MCP, and CLI
**Future target:** AI Neural Gauge and participating applications on iOS and iPadOS

## Goal

Close AI Neural Gauge's LocalOCR and Apple Foundation Models coverage gap with a content-free activity contract that can grow to other on-device runtimes. The design must report only activity that macOS can observe truthfully or that a participating application reports about work it owns. It must never claim system-wide visibility into nonparticipating apps or fabricate per-app Apple Neural Engine utilization.

## Product Truthfulness Boundary

Apple's public model APIs expose state to the application that owns the model session or prediction. They do not give AI Neural Gauge a public system-wide observer for Foundation Models, Core ML, MLX, or arbitrary third-party local runtimes.

AI Neural Gauge distinguishes these evidence classes:

1. **macOS sampled** — process CPU and memory sampled from visible macOS processes.
2. **Backend reported** — authoritative state returned by a supported local runtime endpoint, such as Ollama or LM Studio.
3. **App reported** — a participating application reports the lifecycle of on-device model work it owns through the Local AI Activity contract.

The following statements are mandatory:

- Nonparticipating applications are invisible to the Local AI Activity contract.
- No public per-app Apple Neural Engine utilization metric is available to AI Neural Gauge.
- Core ML compute-unit configuration expresses a policy or preference; it is not measured accelerator utilization.
- Absence of a participating-app record means **No app-reported activity**, not proof that the device is idle.

AI Neural Gauge must not infer Foundation Models activity from `aned`, `modelmanagerd`, `modelcatalogd`, `GenerativeExperiencesSafetyInferenceProvider`, or other Apple service processes. Those services can support unrelated Apple and third-party workloads and are not sufficiently attributable.

## Platform Visibility

### macOS

AI Neural Gauge may combine three independent sources without conflating them:

- process classification for visible CPU and memory;
- supported loopback-runtime status for Ollama and LM Studio;
- participating-app records from the Local AI Activity ledger.

LocalOCR Studio, exact command names `localocr` and `localocr-mcp`, and their recognized helpers may be classified as known AI-capable processes. Classification makes their visible process resources appear in AI totals, but it does not prove that an Apple model is running. Apple service daemons are never assigned to LocalOCR's totals.

### iOS and iPadOS

AI Neural Gauge cannot enumerate other applications, continuously inspect their processes, or promise continuous background monitoring. It may report:

- model activity initiated by AI Neural Gauge itself;
- activity written by participating applications that share the approved App Group;
- device-level metrics that Apple explicitly exposes without attributing them to another app.

The iOS app reads the ledger when it enters the foreground and during system-granted background execution opportunities. Background scheduling is opportunistic. The UI must not promise immediate delivery, continuous observation, or complete activity while AI Neural Gauge is suspended.

Short-lived completion records allow the iOS app to show recent participating-app usage after it next opens. It still cannot report activity from apps outside the approved App Group.

## Scope

### AI Neural Gauge

- Classify LocalOCR Studio, CLI, and MCP processes on macOS using exact executable or app names.
- Read and validate the Local AI Activity ledger.
- Present active and recent participating-app activity with **App reported** provenance.
- Preserve existing macOS process and loopback-runtime reporting as separate evidence.
- Explain iOS visibility and background limitations in product help and privacy disclosures.
- Include only safe source state and counts in copied diagnostics.

### Participating LocalOCR targets

- LocalOCR Studio reports operations it performs through the shared intelligence layer.
- `localocr-mcp` reports MCP-triggered operations through the same layer.
- `localocr` reports CLI-triggered operations through the same layer.
- A future LocalOCR iOS or iPadOS target uses the same contract.
- Every target continues normally if the ledger is unavailable or AI Neural Gauge is absent.

### Runtime families

Version 1 accepts only these runtime families:

- `foundation_models`
- `core_ml`
- `mlx`
- `local_runtime`

Foundation Models uses the stable public identifier `SystemLanguageModel.default`. Models created with Create ML and executed through Core ML are reported as `core_ml`. Create ML training may be reported only when a participating application owns and instruments that work. MLX and local-runtime activity is reported only by the participating app that owns the operation or by an authoritative supported backend; AI Neural Gauge does not discover it system-wide.

## Non-goals

- System-wide discovery or attribution of model activity.
- Per-app or system-wide Apple Neural Engine percentages.
- Inferring activity from Apple service daemons.
- Monitoring Siri, Writing Tools, Vision, Core ML, MLX, or Foundation Models work performed by nonparticipating apps.
- Treating every LocalOCR Vision OCR operation as language-model activity.
- Sending activity records over a network or synchronizing them through iCloud.
- Persisting prompts, responses, document metadata, paths, model inputs, or extracted values.

## Pre-release App Group Identifier Gate

The transport uses a provisioned, registered App Group with the cross-platform form:

`group.<durable-reverse-domain>.local-ai-activity`

The exact production identifier is intentionally not selected, registered, or hard-coded in this design. Before production entitlements, signing, TestFlight, notarization, or release packaging are changed, Scott must approve a durable reverse-domain namespace after the RDC legal identity and long-term ownership are settled.

This is a blocking pre-release gate, not an implementation default. Code and tests must receive the App Group identifier through configuration. Test builds use an isolated temporary container or a test-only group approved for that purpose. No build may silently fall back to a brand-derived candidate or a Team-ID-prefixed identifier.

A provisioned `group.*` identifier is required because Team-ID-prefixed App Groups are macOS-only. All participating official targets must use the same approved identifier and signing team.

## App Group Lease Ledger

The App Group ledger is the only source of truth for participating-app activity. A macOS notification may request a rescan, but it never creates, updates, or ends activity by itself.

The container layout is:

```text
LocalAIActivity/
  v1/
    active/
      <activity-id>.json
    recent/
      <activity-id>.json
```

Directory permissions are `0700`; record permissions are `0600`. Writers create a complete temporary file in the destination directory, set its permissions, and atomically rename it over the record path. File names are UUIDs and contain no user-derived text.

The reader must not follow symbolic links, traverse outside the configured container, accept non-regular files, or read oversized records. Each decoded object must contain exactly the allowlisted keys for its schema version. Unknown versions, unknown keys, invalid enum values, invalid UUIDs, implausible timestamps, and expired leases fail closed.

## Version 1 Activity Schema

```json
{
  "schema_version": 1,
  "activity_id": "UUID",
  "producer_id": "com.rayconsulting.localocr",
  "producer_role": "studio | mcp | cli | ios_app",
  "platform": "macos | ios | ipados",
  "runtime_family": "foundation_models | core_ml | mlx | local_runtime",
  "runtime_identifier": "SystemLanguageModel.default | null",
  "route": "on_device | on_device_loopback",
  "operation": "generation | inference | embedding | training | fine_tuning",
  "product_task": "summarize | organize | extract | null",
  "state": "active | ended",
  "started_at": "RFC3339 timestamp",
  "heartbeat_at": "RFC3339 timestamp",
  "expires_at": "RFC3339 timestamp",
  "ended_at": "RFC3339 timestamp or null",
  "outcome": "success | cancelled | failure | null",
  "evidence": "participating_app_reported"
}
```

All keys are required so each version has one exact shape. Nullable values are represented by JSON `null`, not by omitting keys. All identifiers and non-null values are fixed enums or registered constants. `runtime_identifier` is null for runtime families that do not expose a stable, non-user-derived identifier. It must never contain a filesystem path, URL, prompt-derived value, document-derived value, or arbitrary user label. `producer_id` must match a producer registered for the configured App Group; the LocalOCR value in the example is not a universal constant for future participating apps.

Version 1 records contain no prompt, response, filename, path, document identity, field name, extracted value, token text, model input, model output, error message, command argument, URL, or unique user identifier. Generic success, cancellation, or failure is the maximum outcome detail.

## Lifecycle and Concurrency

Each model operation has its own `activity_id` and record:

1. The participating app writes an `active` record immediately before the owned model invocation.
2. A long operation refreshes `heartbeat_at` and `expires_at` no more often than every 15 seconds.
3. The active lease expires 45 seconds after the last valid heartbeat.
4. Guaranteed cleanup rewrites the record as `ended` with a generic outcome on success, cancellation, or failure.
5. The ended record moves atomically from `active` to `recent` and expires after 24 hours.

An active record requires null `ended_at` and `outcome`, and its timestamps must satisfy `started_at <= heartbeat_at < expires_at`. An ended record requires non-null `ended_at` and `outcome`; its `expires_at` becomes the recent-record retention deadline. Records that violate these state invariants are invalid.

Separate files allow concurrent Studio, MCP, CLI, and future iOS operations without shared counters or event ordering assumptions. Duplicate writes for the same activity are idempotent. An end for an unknown or expired activity cannot create an active state.

If a producer crashes, its active file becomes stale and is ignored after lease expiry. If AI Neural Gauge launches during an operation, it reads the current active record immediately. If it launches after completion, it may show the recent content-free result until retention expires.

Writers and readers both remove expired records opportunistically. Cleanup failure does not make an expired record valid.

## Optional macOS Wake Hint

After an atomic ledger change, a macOS producer may post one fixed `DistributedNotificationCenter` notification with `userInfo` set to nil and no activity payload. The notification means only **Rescan the configured ledger**.

The notification is optional, same-session, and rate-limited. A spoofed or duplicated notification can cause only a bounded rescan; it cannot create activity because the ledger remains authoritative. The iOS and iPadOS design does not depend on this notification.

## Data Minimization and Retention

- Active records live only for their heartbeat lease.
- Completed records live for at most 24 hours.
- No multi-day aggregate or permanent history is part of version 1.
- Records are excluded from backup and cloud synchronization.
- Users can clear recent activity immediately.
- Copied diagnostics contain source availability, validation category, and aggregate record counts only; they never include raw records or runtime identifiers.
- LocalOCR generation does not fail when activity reporting fails.
- AI Neural Gauge treats an unavailable, unauthorized, malformed, or unconfigured ledger as unavailable evidence, never as zero model activity.

## Authenticity and Open-source Builds

The App Group entitlement restricts the official ledger to participating targets signed for the approved group. Any official target in that group is trusted to write only the allowlisted contract, so UI provenance remains **App reported**, not cryptographically attributed to one exact executable.

Open-source, ad hoc, or differently signed builds cannot write to or impersonate the official production ledger. They may use an injected temporary ledger for development and tests, but production AI Neural Gauge must not silently accept that as official evidence. If a future developer mode exposes such records, it must be explicitly enabled and labeled **Unverified developer activity**.

Missing entitlement, unavailable container, invalid signature configuration, write failure, malformed data, or unknown schema version all fail closed. No fallback distributed event or Apple-daemon heuristic may restore an activity claim.

## UI and Provenance

Active participating activity is presented without changing process CPU, process memory, or system-health values. Examples:

- **Apple Foundation Models · LocalOCR Studio** — Summarizing · On device · App reported
- **Apple Foundation Models · LocalOCR MCP** — Extracting · On device · App reported
- **Core ML · Participating app** — Inference · On device · App reported

Recent records use explicit past-tense wording such as **Completed 12 minutes ago**. Generic failure may be shown as **Ended with a reported failure**; no error content is available.

The macOS interface keeps process classification, loopback backend status, and participating-app activity visually distinct. The iOS interface states that it covers this developer's participating apps and activity owned by AI Neural Gauge, not every app on the device. Both platforms retain the disclosure **Neural Engine utilization is unavailable**.

No absent source is rendered as a numeric zero or an `Idle` claim. The correct states are **No recent app report**, **Activity sharing unavailable**, **Activity sharing disabled**, or **Activity source not configured**.

## Signing and Entitlement Implications

The approved provisioned App Group entitlement must be applied and independently verified on every participating official code object:

- AI Neural Gauge for macOS;
- future AI Neural Gauge iOS and iPadOS targets;
- LocalOCR Studio;
- `Contents/Helpers/localocr-mcp`;
- `Contents/Helpers/localocr`;
- future LocalOCR iOS and iPadOS targets;
- sandbox and distribution probes used for acceptance.

`localocr-model-bridge` does not require the entitlement unless it later becomes a direct producer of Local AI Activity records.

The nested LocalOCR helpers are signed separately before the containing app is sealed. A provisioned `group.*` entitlement is restricted: the design does not assume that the containing app's profile automatically authorizes a nested standalone executable. The release pipeline must supply the appropriate profile or restricted-entitlement signing configuration to each producer and prove at runtime that macOS validated the entitlement before model activity is reported.

Release verification must inspect each helper's entitlements and validation state, then verify the containing signature, Hardened Runtime, notarization, Gatekeeper assessment, extracted archive, and second-Mac behavior. iOS and iPadOS profiles must contain the same registered App Group capability.

No entitlement or App Group registration change occurs until the identifier gate is approved. Signing, registration, notarization, TestFlight, App Store submission, publication, and device installation remain separate authorization gates.

## Team and Legal-entity Migration

The registered App Group belongs to the Apple Developer account that creates it. Moving AI Neural Gauge and LocalOCR to another legal entity or developer team requires a coordinated migration of every participating app and helper.

The products should transfer together. A mixed-team deployment must fail closed and show no participating-app report rather than accepting an unauthenticated substitute. Because records expire within 24 hours and contain no user content, no ledger data needs migration.

The durable reverse-domain decision must account for ownership independent of a temporary product name or personal Team ID. Release documentation must record the approved group identifier, owning legal entity, Apple team, participating bundle identifiers, and migration procedure.

## Failure Handling

- If AI Neural Gauge is absent, participating model operations continue normally.
- If a producer crashes, its lease expires.
- If AI Neural Gauge starts mid-operation, it reconstructs state from active files.
- If AI Neural Gauge is suspended on iOS, recent records remain available for its next permitted read.
- If a ledger file is malformed or oversized, it is ignored and surfaced only as a safe validation category.
- If the App Group is unavailable, the source is unavailable; the app does not claim inactivity.
- If process metrics are unavailable on macOS, ledger activity may still be displayed as App reported without fabricated CPU or memory.
- If the wake hint is missed, the next normal rescan reads the ledger.

## Acceptance Gates

### Contract and privacy

- Exact-key decoding rejects unknown fields, versions, enum values, invalid identifiers, paths, URLs, and oversized records.
- Privacy tests prove that no content-bearing field exists in the version 1 encoder or decoder.
- Atomic-write, regular-file, symlink, traversal, ownership, `0600`, and `0700` requirements are verified.
- Active and recent retention is tested with an injected clock.

### Lifecycle

- Begin, heartbeat, success, cancellation, failure, duplicate write, unknown end, expiry, crash, and cleanup behavior.
- Concurrent Studio, MCP, CLI, and simulated iOS writers remain independent.
- AI Neural Gauge launch during activity reconstructs active state.
- AI Neural Gauge launch after completion shows only an unexpired recent record.
- A wake notification without a valid record never creates activity.

### Runtime and source boundaries

- Foundation Models, Core ML, MLX, and local-runtime allowlisted records decode and present with correct provenance.
- Unknown runtime families fail closed.
- LocalOCR process classification changes CPU and memory accounting without creating a model-activity record.
- Ollama and LM Studio loopback state remains Backend reported and is not converted to App reported.
- Apple service-daemon activity produces no Foundation Models activity claim.
- Ordinary Vision OCR produces no Local AI Activity record.

### Target coverage

- Real signed LocalOCR Studio summarize, organize, and extract operations appear in AI Neural Gauge.
- Real signed `localocr-mcp` operations appear with MCP producer provenance.
- Real signed `localocr` operations appear with CLI producer provenance.
- A future iOS acceptance fixture proves foreground reconstruction and truthful recent-activity wording without claiming background continuity.

### Distribution

- Every participating macOS executable contains the exact approved App Group entitlement and valid Developer ID signature.
- The signed, notarized, stapled, and extracted macOS distributions pass cross-app acceptance on another Mac.
- Sandbox probes read and write only the approved App Group container.
- iOS and iPadOS provisioning profiles contain the exact approved group and pass device acceptance.
- Release evidence records the approved identifier and demonstrates that no production build uses a placeholder, test group, Team-ID-only group, or unapproved reverse-domain namespace.
