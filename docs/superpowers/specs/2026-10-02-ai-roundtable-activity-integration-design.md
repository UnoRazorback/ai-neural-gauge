# AI Roundtable Activity Integration Design

**Date:** 2026-10-02
**Status:** Approved by Scott on 2026-10-02
**Gauge source baseline:** `feature/dashboard-redesign` at `b92aa8b474886b4af3dca7c69337318812c439c0`
**Roundtable workspace:** `~/Documents/ChatGPT/Round Table`
**Initial platform:** macOS on Scott's MacBook Pro

## Goal

Attribute AI Roundtable model work truthfully in AI Neural Gauge without weakening the existing LocalOCR activity boundary. Gauge must show the Roundtable participant, panel role, phase, execution route, lifecycle state, and related Mac process resources when those facts are explicitly reported. Reporting remains content-free and best-effort: a monitoring failure must never interrupt a panel response.

The initial integration covers:

- Gemma 4 26B A4B Q8 as the local strategic architect and synthesizer;
- GPT-OSS 120B MXFP4 as the local contrarian and reasoning analyst;
- Claude Fable 5.1 as the cloud independent reviewer;
- answer, critique, and Gemma synthesis phases;
- model loading separately from response generation;
- success, failure, cancellation, helper shutdown, runner crash, and expired-heartbeat behavior.

Codex GPT-6 Astra remains the moderator outside the panel. Gauge does not report moderator activity until Codex supplies a supported signal.

## Verified Starting Point

The installed Gauge is version 0.3.1 build 5. It is Developer ID signed by team `DZ8B5454ZN`, notarized, stapled, and entitled for App Group `DZ8B5454ZN.com.rayconsulting.local-ai-activity`. Its operator-console strings, build number, entitlement, and activity configuration match the `feature/dashboard-redesign` lineage, which contains the Local AI Activity reader and descends from the accepted activity implementation. The installed app does not embed a Git commit, so this is a functional source match rather than cryptographic commit proof.

The existing Local AI Activity v1 reader is intentionally narrower than this feature:

- it registers only producer `com.rayconsulting.localocr`;
- producer roles are LocalOCR Studio, MCP, CLI, and iOS app;
- product tasks are summarize, organize, and extract;
- routes are on-device and on-device loopback;
- runtime families are on-device families only;
- the strict record has exactly 17 fields.

The v1 contract cannot truthfully encode Roundtable roles, phases, model loading, or Claude cloud inference. It remains unchanged.

The Roundtable runner launches one owned `llama-server` at a time on an ephemeral numeric `127.0.0.1` port, verifies health and model identity, performs one completion, and terminates only that child. It does not attach to or stop the shared LocalOCR/UnifiedLocalChat service on port 8080. Claude Fable uses a fresh authenticated Claude CLI call with tools disabled and session persistence off.

## Product Truthfulness Boundary

Gauge may combine independent evidence without conflating it:

1. **macOS sampled** process CPU and memory;
2. **backend reported** state from supported local runtimes;
3. **app reported** lifecycle state from a registered producer.

Roundtable activity is **App reported**. The signed helper proves that a strict record passed through the supported reporting component. It does not prove the semantic correctness of the Python caller against a malicious process running as the same logged-in user. App Group entitlements, fixed producer identity, file ownership checks, private permissions, fixed enums, and bounded input reduce accidental or cross-application spoofing; they are not a security boundary against the account owner.

Gauge must not claim:

- that process presence proves inference;
- that a loaded model is generating;
- that cloud Fable is local;
- that Mac GPU or Neural Engine use belongs to a particular Roundtable model;
- that all local or cloud AI work is visible;
- that Codex moderation occurred without a supported producer signal.

## Architecture

The integration has four components.

### 1. Signed Gauge Reporter Helper

Gauge adds a command-line helper target named `ai-gauge-reporter`. The helper is embedded in the signed Gauge application bundle, signed before the outer app, hardened, and entitled for the same App Group as Gauge. Its producer identity is compiled as `com.rayconsulting.ai-roundtable`; callers cannot select or override a producer ID.

The helper communicates over standard input and standard output using bounded newline-delimited JSON. It does not accept network connections, scan ports, read prompts, inspect transcript files, or expose arbitrary filesystem paths. It exits when its input closes or after an explicit shutdown.

The supported location is discovered from the installed Gauge bundle. The Roundtable skill may receive an explicit absolute helper path from configuration. It must not copy the helper out of the signed app, substitute an unsigned binary, or search unrelated application bundles.

### 2. AI Activity v2 Ledger

The existing `LocalAIActivity/v1` ledger and 17-field schema remain the source of truth for LocalOCR. Roundtable uses a separate versioned root in the same App Group container:

```text
AIActivity/
  v2/
    active/
      <activity-id>.json
    recent/
      <activity-id>.json
```

Directory permissions are `0700`; record permissions are `0600`. The helper reuses the proven secure ledger rules: bounded files, `O_NOFOLLOW`, owner checks, UUID filenames, complete temporary files, atomic rename, mutation serialization, compare-and-swap updates, directory synchronization, and fail-closed decoding.

Gauge reads v1 and v2 independently. Failure or corruption in one channel does not suppress valid records from the other. Diagnostics report only channel state and rejection counts, never record content or filenames.

### 3. Roundtable Python Adapter

The runner gains a small telemetry adapter that owns the helper subprocess and translates runner lifecycle events into the strict helper protocol. All adapter operations are best-effort and bounded. If the helper is missing, cannot start, times out, rejects an event, closes its pipe, or crashes, the adapter becomes a no-op and model work proceeds unchanged.

The adapter does not alter panel roles, independent first-round inputs, reciprocal critique routing, synthesis inputs, transcripts, existing failure visibility, model identity checks, or exit-status rules.

### 4. Gauge Reader, Presentation, and Process Association

Gauge validates AI Activity v2 records against a registered producer profile and maps them to `WorkloadActivity` with `App reported` provenance. The operator console and menu-bar details may show the participant, role, phase, stage, route, and active/recent outcome.

For local active records only, Gauge may associate an owned `llama-server` process by PID plus process start identity. Association changes the display attribution of the already sampled process to AI Roundtable. It does not create another process record or add CPU or memory a second time. Recent records never relabel a live process.

## Strict AI Activity v2 Record

Every record contains exactly these 22 keys:

```json
{
  "schema_version": 2,
  "activity_id": "UUID",
  "session_id": "UUID",
  "producer_id": "com.rayconsulting.ai-roundtable",
  "producer_role": "orchestrator",
  "platform": "macos",
  "participant": "gemma | gpt_oss | fable",
  "participant_role": "strategic_architect_synthesizer | contrarian_reasoning_analyst | independent_reviewer",
  "phase": "answer | critique | synthesis",
  "stage": "loading | generation",
  "runtime_family": "llama_cpp | claude",
  "runtime_identifier": "gemma_4_26b_a4b_q8 | gpt_oss_120b_mxfp4 | claude_fable_5_1",
  "route": "on_device_loopback | cloud",
  "runtime_pid": "positive integer or null",
  "runtime_started_at": "ISO-8601 timestamp or null",
  "state": "active | ended",
  "started_at": "ISO-8601 timestamp",
  "heartbeat_at": "ISO-8601 timestamp",
  "expires_at": "ISO-8601 timestamp",
  "ended_at": "ISO-8601 timestamp or null",
  "outcome": "success | cancelled | failure | null",
  "evidence": "participating_app_reported"
}
```

The decoder rejects unknown versions, missing or additional keys, duplicate JSON members, malformed UUIDs, invalid timestamps, unknown enums, unsupported combinations, oversized files, insecure file metadata, and expired records.

### Combination Allowlist

| Participant | Role | Runtime | Route | Allowed phases | Allowed stages |
|---|---|---|---|---|---|
| `gemma` | `strategic_architect_synthesizer` | `gemma_4_26b_a4b_q8` on `llama_cpp` | `on_device_loopback` | answer, critique, synthesis | loading, generation |
| `gpt_oss` | `contrarian_reasoning_analyst` | `gpt_oss_120b_mxfp4` on `llama_cpp` | `on_device_loopback` | answer, critique | loading, generation |
| `fable` | `independent_reviewer` | `claude_fable_5_1` on `claude` | `cloud` | answer, critique | generation |

Local records require `runtime_pid` and `runtime_started_at`. Cloud records require both fields to be null. Fable loading and Fable synthesis are invalid. GPT-OSS synthesis is invalid. No free-text participant, role, model, phase, stage, route, outcome, or evidence values are accepted.

Active records have null `ended_at` and `outcome`. Their `expires_at` is exactly 45 seconds after `heartbeat_at`. Ended records have both `ended_at` and a non-null outcome; their `expires_at` is exactly 24 hours after `ended_at`.

## Helper Protocol

Each request and response is one UTF-8 JSON object followed by a newline. A line is rejected above 8 KiB. Requests contain an opaque UUID `request_id` used only to pair a response; it is never written to the ledger.

### Start Session

```json
{"request_id":"UUID","command":"start_session"}
```

Success returns a new random `session_id`. The session ID contains no user-derived value and only correlates content-free records from one runner invocation.

### Begin Activity

```json
{
  "request_id":"UUID",
  "command":"begin",
  "session_id":"UUID",
  "participant":"gemma",
  "phase":"answer",
  "stage":"loading",
  "runtime_pid":12345,
  "loopback_port":54321
}
```

The helper derives role, runtime family, runtime identifier, route, producer fields, platform, timestamps, evidence, and state from the allowlist. Callers cannot supply those record fields. The response returns a random `activity_id`.

`loopback_port` is an ephemeral validation input only. It must be an integer from 1024 through 65535 and is interpreted only as `127.0.0.1`. It is never persisted or displayed. The helper does not scan the LAN, enumerate listeners, attach to a server, poll generation endpoints, or assume that a listening process is performing inference.

For a local begin, the helper resolves `runtime_pid`, requires the executable basename `llama-server`, captures its process start identity through macOS process APIs, and stores the PID plus start identity in the record. Failure to validate produces no activity record. A later Gauge association requires the same PID and process start identity, preventing stale PID reuse from relabeling another process.

Fable begin requests omit `runtime_pid` and `loopback_port`.

### Heartbeat

The helper owns heartbeats. It renews every open activity at 15-second intervals while the session pipe remains open. The Python runner does not need a timer and cannot choose lease durations. Heartbeat failures are isolated per activity and reported only as bounded protocol status; they do not terminate the helper or runner.

### End Activity

```json
{"request_id":"UUID","command":"end","activity_id":"UUID","outcome":"success | cancelled | failure"}
```

The helper atomically publishes an ended record in `recent/`. It never accepts error text. Unknown or already-ended activity IDs fail closed and do not affect other activities.

### Shutdown and Unexpected Exit

```json
{"request_id":"UUID","command":"shutdown"}
```

On orderly shutdown, no operations may remain open. On standard-input EOF, helper-detected runner loss, or catchable termination, the helper attempts to end open operations as `failure` or `cancelled` according to the received termination condition. If the helper cannot write or both processes are killed, the last active lease expires within 45 seconds. Gauge then removes it from active presentation and must not leave a stale “generating” state.

## Runner Lifecycle Mapping

### Local Gemma and GPT-OSS

1. Allocate an ephemeral numeric loopback port exactly as today.
2. Launch the owned `llama-server`.
3. Begin `loading` with the child PID and port.
4. Keep loading active while `/health` is unavailable.
5. Verify `/v1/models` returns the expected runner alias.
6. End loading as success.
7. Begin `generation` immediately before `/v1/chat/completions`.
8. End generation according to response validation, cancellation, or failure.
9. Terminate only the owned child using the existing `finally` logic.

Server launch failure before a PID exists produces no fabricated loading record. A process that is merely running after loading completes is not shown as generating.

### Claude Fable

1. Begin cloud `generation` immediately before invoking the authenticated Claude CLI.
2. Keep the activity active while the CLI call runs.
3. Verify the returned model identity remains exactly `claude-fable-5-1`.
4. End as success only after the existing successful, nonempty final-response checks pass.
5. End as cancellation or failure without including stdout, stderr, prompts, response text, costs, or exception strings in telemetry.

### Phase Mapping

The runner supplies only the existing `answer`, `critique`, or `synthesis` phase. It does not derive phases from prompt text. Gemma synthesis remains the only supported synthesis combination. The pending moderator-review section and later Codex review do not create activity records.

## Python Adapter Behavior

The adapter exposes a narrow context-manager interface:

```python
with gauge.activity(participant="gemma", phase="answer", stage="loading",
                    runtime_pid=proc.pid, loopback_port=port):
    wait_for_verified_model()

with gauge.activity(participant="gemma", phase="answer", stage="generation",
                    runtime_pid=proc.pid, loopback_port=port):
    result = request_completion()

with gauge.activity(participant="fable", phase="critique", stage="generation"):
    result = invoke_claude()
```

The adapter converts normal return to success, `KeyboardInterrupt` and cancellation signals to cancelled, and other escaping exceptions to failure before re-raising them unchanged. Reporter startup and protocol errors are suppressed after recording only a local bounded availability flag. Existing Roundtable `events.jsonl` and transcript behavior remain authoritative for the panel run and are not replaced by Gauge telemetry.

## UI Representation

Gauge adds an app-reported AI Activity presentation that can represent local and cloud routes without renaming the existing LocalOCR v1 channel.

Examples:

- `AI Roundtable · Gemma 4 26B A4B Q8`
  - `Strategic architect and synthesizer · Answer · Loading · Local loopback · Active`
- `AI Roundtable · GPT-OSS 120B MXFP4`
  - `Contrarian and reasoning analyst · Critique · Generation · Local loopback · Completed just now`
- `AI Roundtable · Claude Fable 5.1`
  - `Independent reviewer · Critique · Generation · Cloud · Ended with a reported failure`

The app uses human-readable titles in presentation code, not free-text ledger values. Active and recent records carry `App reported` provenance. Failed and cancelled outcomes are visible without raw errors. Expired active leases disappear and increment only a content-free rejection/expiry diagnostic.

The activity UI does not show the ephemeral port, PID, process start identity, session UUID, activity UUID, or App Group path.

## Resource Accounting

The v2 record carries no CPU, memory, GPU, token, duration-cost, or accelerator-usage value.

Gauge continues to sample process CPU and memory once from macOS. During an active local Roundtable record, the process-association layer may relabel the matching `llama-server` group as `AI Roundtable — <participant>` while preserving the original sampled values. The related app-reported activity card describes lifecycle and model identity but contributes zero additional resource values.

If process identity cannot be validated, Gauge still shows the app-reported activity but leaves the process under its ordinary `llama.cpp (process observed)` classification. It never guesses by model filename, command arguments, port number, or network scan.

Fable's Claude CLI may appear separately in process sampling as a local client process. Gauge must not describe that process resource usage as Claude model compute or cloud GPU usage.

Whole-Mac GPU telemetry remains whole-Mac telemetry. No Roundtable UI string may say that a model used a measured percentage of the GPU or Neural Engine.

## Privacy and Data Minimization

The helper and v2 ledger prohibit:

- prompts, answers, critiques, synthesis, or moderator text;
- brief names, session folder names, filenames, document paths, or model file paths;
- command lines, environment variables, credentials, authentication state, or account identifiers;
- stdout, stderr, raw exceptions, stack traces, exit messages, costs, tokens, or response payloads;
- endpoint hostnames, LAN addresses, or persisted loopback ports.

Allowed values are fixed enums, random UUIDs, validated local process identity, lifecycle timestamps, and outcomes. Records are local, excluded from backup, never synchronized through iCloud, and retained for at most 24 hours after completion.

Copied Gauge diagnostics contain only source availability, active/recent/rejected counts, registered producer identifiers, and validation-category counts. They never include record bodies or identifiers.

## Roundtable Repository Safety

The Roundtable Git repository currently has no commits. Before implementation, establish a content-minimized baseline commit that includes reusable source, tests, and public-safe integration documentation only.

At minimum, Git must ignore:

- `sessions/` and generated transcripts;
- `inventory/` and machine/account inventories;
- `__pycache__/` and `*.pyc`;
- local test outputs and logs;
- credentials and environment files.

The private source PDF, private context notes, test briefs, and existing session artifacts remain untouched on disk and are excluded from a public or shared repository unless Scott separately reviews and authorizes each class. Creating the baseline must not delete, move, rewrite, or commit those files.

After the safe baseline, runner implementation occurs in an isolated worktree. The installed skill is updated only from a verified runner commit, with rollback to the previous installed skill copy.

## Signing and Packaging

The helper is a nested signed executable. Release packaging must:

1. build the Gauge app and helper from the same reviewed source commit;
2. sign the helper with Developer ID team `DZ8B5454ZN` and the App Group entitlement;
3. embed the signed helper at a stable app-bundle path;
4. sign the outer Gauge app after embedding the helper;
5. verify both designated requirements, entitlements, team identity, hardened runtime, and nested-code integrity;
6. notarize and staple the exact packaged app;
7. verify Gatekeeper and the immutable package checksum.

A passing source build is not signing proof. A signed artifact is not installation proof. Installation is not live Roundtable acceptance. Merge, tag, publication, and release remain separate authorization gates.

## Test Strategy

### Gauge Source Tests

- v1 LocalOCR golden fixtures continue to decode byte-for-byte unchanged.
- v2 decoder accepts every valid allowlisted participant/phase/stage combination.
- v2 rejects unknown producers, extra keys, duplicate keys, free-text values, invalid timestamps, invalid process identity combinations, cloud PID fields, local records without PID identity, and forbidden participant combinations.
- ledger security, atomic replacement, lease renewal, expiry, recent retention, concurrency, bounded enumeration, and v1/v2 failure isolation are covered.
- presentation tests cover active, success, failure, cancellation, cloud, local loopback, loading, generation, answer, critique, and synthesis.
- process-association tests prove one sampled process contributes resources exactly once, PID reuse is rejected, ended records do not relabel processes, and association failure falls back truthfully.
- privacy tests scan encoded records, diagnostics, helper responses, and UI strings for forbidden content.
- LocalOCR reader and UI regression tests remain green.

### Helper Tests

- strict JSON-Line framing, size bounds, request/response correlation, and unknown-command rejection;
- fixed producer identity and derived record fields;
- automatic 15-second heartbeat and exact 45-second lease;
- success, failure, cancellation, EOF, catchable termination, helper crash, and uncatchable crash expiry;
- numeric loopback validation, no LAN host input, local PID/executable/start-identity validation, and no port persistence;
- concurrent operation isolation and orderly shutdown requirements;
- reporting failure never changes a supplied model-operation result.

### Roundtable Tests

- exact helper request sequences for local loading and generation;
- Fable cloud generation with no local runtime fields;
- correct answer, critique, and synthesis phase mapping;
- existing three independent answers, reciprocal critiques, Gemma synthesis, transcript, role, failure, and exit-status tests remain unchanged in meaning;
- absent, rejecting, slow, or crashed helper does not change model calls or panel result;
- exception and cancellation paths end the matching activity without exposing raw exceptions;
- runner crash leaves no active record beyond the lease.

### Cross-Repository Interoperability

Both repositories share immutable safe golden fixtures for one local active record, one cloud active record, and ended success/failure/cancelled records. Tests compare canonical bytes and decode the other side's fixture. The fixtures contain only fixed enums, UUIDs, timestamps, and synthetic PIDs.

### Installed-App Acceptance

Installed acceptance uses the exact signed and notarized candidate on the MacBook Pro and records its source commit, Xcode identity, signature identity, entitlements, notarization ID, checksum, installed path, and rollback app.

The acceptance sequence demonstrates:

1. LocalOCR Studio activity still appears through v1.
2. Gemma loading appears as loading, then ends before generation begins.
3. Gemma generation appears as AI Roundtable local-loopback activity and its `llama-server` resources are counted once.
4. GPT-OSS repeats the same lifecycle on a different ephemeral port without using or disturbing port 8080.
5. Fable appears as cloud activity and never as local inference.
6. Answer, critique, and Gemma synthesis labels match the actual runner calls.
7. Success becomes a recent completed record.
8. Injected failure and cancellation show safe outcomes.
9. Orderly runner loss ends open records where possible.
10. Forced runner/helper crash removes active generation within 45 seconds.
11. No stale “generating” state remains after exit.
12. Gauge shows no per-model GPU or Neural Engine metric.
13. Ledger files and copied diagnostics contain no brief, prompt, answer, filename, path, credential, port, or raw exception.
14. Existing Roundtable role assignments, independent inputs, transcripts, model identity checks, failure handling, and port-8080 isolation still pass.

## Rollback

Rollback is explicit and independently reversible:

- restore the previous installed Gauge app bundle;
- restore the previous installed Roundtable skill directory;
- stop any running reporter helper;
- leave v1 LocalOCR records untouched;
- remove only v2 records created by the integration after verifying the exact App Group path and record root;
- retain source branches, signed candidates, checksums, and acceptance evidence.

The runner remains functional if the helper is absent after rollback because reporting is best-effort.

## Authorization Gates

The following are separate gates:

1. approve this written specification;
2. write and approve a test-first implementation plan;
3. establish the content-minimized Roundtable Git baseline;
4. implement Gauge and helper source changes;
5. implement Roundtable runner changes;
6. pass focused and full source tests in both repositories;
7. build and verify an unsigned or development-signed candidate;
8. authorize Developer ID signing and notarization;
9. authorize installation over the current MacBook Pro app and skill;
10. run installed-app acceptance;
11. decide integration into the long-lived Gauge and Roundtable branches;
12. separately authorize any push, pull request, tag, publication, campaign, or public release.

Approval of one gate does not imply approval of later gates.

## Source Implementation Status — 2026-10-03

The Gauge reader, strict v2 contract, secure lease writer, bounded reporter protocol, lifecycle controller, exact process association, App-reported presentation, diagnostics, embedded helper target, and nested-signing release checks are implemented on the feature branch. Focused source tests and an unsigned application build verify the source integration and helper embedding.

This status is source/build evidence only. It does not establish a signed or notarized release, installation on any Mac, a configured Roundtable client, live reporter interoperability, merge, tag, publication, or public release. Those remain the separate authorization and acceptance gates above.
