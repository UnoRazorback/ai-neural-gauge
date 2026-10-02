# AI Roundtable Gauge Reporter Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a signed, content-free AI Roundtable reporter and independent AI Activity v2 reader to AI Neural Gauge without changing LocalOCR's strict v1 contract or double-counting process resources.

**Architecture:** Keep `LocalAIActivity/v1` untouched for LocalOCR. Add a separate `AIActivity/v2` contract and ledger in the same configured App Group, an embedded `ai-gauge-reporter` helper that owns leases and validates fixed Roundtable combinations, and a Gauge reader that presents app-reported lifecycle evidence independently from process/backend evidence. Associate active local records with an already sampled `llama-server` only when PID and process-start identity match.

**Tech Stack:** Swift 6, Foundation, SwiftUI, Darwin `libproc`, XCTest/XCUI, Xcode 27 at `/Applications/Xcode.app/Contents/Developer`.

**Spec:** `docs/superpowers/specs/2026-10-02-ai-roundtable-activity-integration-design.md` at approved commit `f1f9e87`

## Global Constraints

- `LocalAIActivity/v1`, its exact 17-field schema, and LocalOCR behavior remain unchanged.
- AI Roundtable records live only under `AIActivity/v2/{active,recent}` and have exactly the 22 fields in the approved spec.
- The compiled producer is always `com.rayconsulting.ai-roundtable`; protocol callers cannot override producer, role, platform, runtime, route, evidence, timestamps, lease duration, or retention.
- Only the three approved participant/role/runtime/route/phase/stage combinations are accepted.
- No prompt, response, brief, transcript, file path, model path, exception text, stdout, stderr, cost, token count, or port is persisted or displayed.
- A loopback port is bounded validation input only and is never stored. The helper never scans a network or attaches to a server.
- App-reported activity never fabricates CPU, memory, GPU, Neural Engine, token, or cost values.
- An active local record may relabel one already sampled process only when PID and process-start identity match; it never creates or duplicates a process sample. Recent and cloud records never relabel processes.
- The helper owns 15-second heartbeats and exact 45-second active expiry. Ended records expire exactly 24 hours after `ended_at`.
- v1 and v2 scan independently; corruption or unavailability in one source never suppresses valid state from the other.
- Helper/protocol/ledger failures fail closed and never expose record contents or filenames in diagnostics.
- The existing App Group identifier is consumed from signed product configuration. This plan does not introduce another identifier.
- Signing, installation, notarization, live Roundtable execution, merge, tag, publication, and release are separate authorization gates.
- Use `/Applications/Xcode.app/Contents/Developer`; use a fresh task-specific Derived Data directory for every RED/GREEN command.

## Review Focus

- Exact schema and allowlist enforcement, including duplicate-key and extra-key rejection.
- Atomic filesystem semantics and cleanup after EOF, cancellation, helper crash, and expired leases.
- PID-reuse defense through process-start identity.
- Zero change to LocalOCR v1 results and zero resource double counting.
- Helper embedding/signing topology without treating an unsigned build as release evidence.

---

## File and Responsibility Map

### New shared/app files

- `AI Neural Gauge/AIActivity/AIActivityContract.swift` — exact v2 value types and fixed Roundtable profile.
- `AI Neural Gauge/AIActivity/AIActivityDecoder.swift` — bounded exact-key decoder and validation categories.
- `AI Neural Gauge/AIActivity/AIActivityLedgerReader.swift` — injected-container active/recent scanner.
- `AI Neural Gauge/AIActivity/AIActivitySourceController.swift` — actor isolating v2 source state from v1.
- `AI Neural Gauge/AIActivity/AIActivityPresentation.swift` — content-free `WorkloadActivity` mapping.
- `AI Neural Gauge/AIActivity/RuntimeProcessIdentity.swift` — PID/executable/start-time resolver abstraction.
- `AI Neural Gauge/AIActivity/RoundtableProcessAttribution.swift` — PID-plus-start-time relabeling.

### New helper files

- `AI Gauge Reporter/AIActivityFileStore.swift` — secure atomic v2 ledger mutations.
- `AI Gauge Reporter/ReporterProtocol.swift` — bounded JSON Lines request/response decoder.
- `AI Gauge Reporter/ReporterSession.swift` — session/activity state, heartbeats, and cleanup.
- `AI Gauge Reporter/main.swift` — standard-input loop and exit handling.
- `AI Gauge Reporter/AI-Gauge-Reporter.entitlements` — shared App Group entitlement.
- `AI Gauge Reporter/Info.plist` — helper metadata and configured group identifier.

### New tests and fixture

- `AI Neural GaugeTests/Fixtures/AIActivity/v2/roundtable-gemma-answer-generation-active.json`
- `AI Neural GaugeTests/AIActivityContractTests.swift`
- `AI Neural GaugeTests/AIActivityLedgerReaderTests.swift`
- `AI Neural GaugeTests/AIActivityFileStoreTests.swift`
- `AI Neural GaugeTests/ReporterProtocolTests.swift`
- `AI Neural GaugeTests/ReporterSessionTests.swift`
- `AI Neural GaugeTests/RoundtableProcessAttributionTests.swift`
- `AI Neural GaugeTests/AIActivityPresentationTests.swift`
- `AI Neural GaugeTests/AIActivityCrossRepoIntegrationTests.swift`

### Existing files modified

- `AI Neural Gauge/Monitoring/Models.swift:11-75,137-285`
- `AI Neural Gauge/Workloads/WorkloadActivity.swift:5-91`
- `AI Neural Gauge/Permissions/SourceAvailability.swift:97-266`
- `AI Neural Gauge/Monitoring/SnapshotCollector.swift:12-167`
- `AI Neural Gauge/App/AINeuralGaugeApp.swift:3-118`
- `AI Neural Gauge/Dashboard/DashboardPresentation.swift:9-62,220-251`
- `AI Neural Gauge/Dashboard/OperatorConsoleSections.swift:75-195`
- `AI Neural Gauge/MenuBar/CompactStatusView.swift:43-183`
- `AI Neural Gauge/Support/DiagnosticsReport.swift:114-170`
- `AI Neural Gauge/Resources/Info.plist`
- `AI Neural Gauge.xcodeproj/project.pbxproj`
- `scripts/build-release.sh`
- `scripts/verify-release.sh`
- `README.md`
- `PRIVACY.md`

---

### Task 1: Strict v2 Contract, Decoder, and Cross-Repository Fixture

**Files:**
- Create: `AI Neural Gauge/AIActivity/AIActivityContract.swift`
- Create: `AI Neural Gauge/AIActivity/AIActivityDecoder.swift`
- Create: `AI Neural GaugeTests/AIActivityContractTests.swift`
- Create: `AI Neural GaugeTests/Fixtures/AIActivity/v2/roundtable-gemma-answer-generation-active.json`
- Modify: `AI Neural Gauge.xcodeproj/project.pbxproj`

**Interfaces:**
- `AIActivityDecoder.decode(_ data: Data, now: Date) -> Result<AIActivityRecord, AIActivityValidationError>`
- `AIActivityRecord` exposes exactly the 22 typed fields from the spec.
- `RoundtableProducerProfile.validate(_:) -> AIActivityValidationError?`
- Validation categories are safe aggregates only: `oversized`, `malformedJSON`, `unknownSchema`, `unexpectedKeys`, `duplicateKeys`, `invalidIdentifier`, `invalidTimestamp`, `invalidEnum`, `unsupportedCombination`, and `invalidLifecycle`.

- [ ] **Step 1: Add the byte-for-byte canonical interoperability fixture**

Save the following UTF-8 bytes with one trailing newline. The Roundtable producer plan must mirror these bytes exactly:

```json
{"activity_id":"22222222-2222-4222-8222-222222222222","ended_at":null,"evidence":"participating_app_reported","expires_at":"2026-10-02T14:00:45Z","heartbeat_at":"2026-10-02T14:00:00Z","outcome":null,"participant":"gemma","participant_role":"strategic_architect_synthesizer","phase":"answer","platform":"macos","producer_id":"com.rayconsulting.ai-roundtable","producer_role":"orchestrator","route":"on_device_loopback","runtime_family":"llama_cpp","runtime_identifier":"gemma_4_26b_a4b_q8","runtime_pid":43210,"runtime_started_at":"2026-10-02T13:59:50Z","schema_version":2,"session_id":"33333333-3333-4333-8333-333333333333","stage":"generation","started_at":"2026-10-02T13:59:55Z","state":"active"}
```

- [ ] **Step 2: Write RED tests for the canonical fixture and every strict boundary**

```swift
func testDecodesCanonicalRoundtableFixtureWithExactlyTwentyTwoKeys() throws {
    let data = try fixture("roundtable-gemma-answer-generation-active")
    let record = try AIActivityDecoder().decode(data, now: date("2026-10-02T14:00:15Z")).get()
    XCTAssertEqual(record.participant, .gemma)
    XCTAssertEqual(record.phase, .answer)
    XCTAssertEqual(record.stage, .generation)
    XCTAssertEqual(record.runtimePID, 43_210)
}
```

Add table-driven rejection tests for all missing/extra/duplicate keys, schema 1 or 3, unknown enums, malformed UUIDs/timestamps, path/URL/control-character values, PID zero, non-null cloud PID, null local PID/start time, unsupported participant combinations, Fable loading/synthesis, GPT-OSS synthesis, active records with end/outcome, ended records without end/outcome, lease not exactly 45 seconds, retention not exactly 24 hours, and payloads above 16 KiB.

- [ ] **Step 3: Run the focused test and verify RED**

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
xcodebuild test -project "AI Neural Gauge.xcodeproj" -scheme "AI Neural Gauge" \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ang-roundtable-task1-red \
  -only-testing:'AI Neural GaugeTests/AIActivityContractTests'
```

Expected: compile failure because `AIActivityDecoder` and v2 types do not exist.

- [ ] **Step 4: Implement the exact contract and two-phase decoder**

Decode first to an exact JSON-member map that detects duplicate and unexpected keys, then decode typed values. Keep profile derivation explicit:

```swift
enum RoundtableParticipant: String, Codable, Sendable { case gemma, gptOSS = "gpt_oss", fable }

struct RoundtableCombination: Equatable, Sendable {
    let role: AIActivityParticipantRole
    let runtimeFamily: AIActivityRuntimeFamily
    let runtimeIdentifier: AIActivityRuntimeIdentifier
    let route: AIActivityRoute
    let phases: Set<AIActivityPhase>
    let stages: Set<AIActivityStage>
}

enum RoundtableProducerProfile {
    static let producerID = "com.rayconsulting.ai-roundtable"
    static func combination(for participant: RoundtableParticipant) -> RoundtableCombination {
        switch participant {
        case .gemma:
            RoundtableCombination(
                role: .strategicArchitectSynthesizer,
                runtimeFamily: .llamaCpp,
                runtimeIdentifier: .gemma4_26BA4BQ8,
                route: .onDeviceLoopback,
                phases: [.answer, .critique, .synthesis],
                stages: [.loading, .generation]
            )
        case .gptOSS:
            RoundtableCombination(
                role: .contrarianReasoningAnalyst,
                runtimeFamily: .llamaCpp,
                runtimeIdentifier: .gptOSS120BMXFP4,
                route: .onDeviceLoopback,
                phases: [.answer, .critique],
                stages: [.loading, .generation]
            )
        case .fable:
            RoundtableCombination(
                role: .independentReviewer,
                runtimeFamily: .claude,
                runtimeIdentifier: .claudeFable5_1,
                route: .cloud,
                phases: [.answer, .critique],
                stages: [.generation]
            )
        }
    }
}
```

Do not reuse or loosen `LocalAIActivityDecoder`.

- [ ] **Step 5: Run the full contract suite and verify GREEN**

Run the Step 3 command with `/tmp/ang-roundtable-task1-green`.

Expected: all `AIActivityContractTests` pass and existing `LocalAIActivityContractTests` still pass.

- [ ] **Step 6: Commit the contract slice**

```bash
git add "AI Neural Gauge/AIActivity" \
  "AI Neural GaugeTests/AIActivityContractTests.swift" \
  "AI Neural GaugeTests/Fixtures/AIActivity/v2/roundtable-gemma-answer-generation-active.json" \
  "AI Neural Gauge.xcodeproj/project.pbxproj"
git commit -m "feat: define strict Roundtable activity contract"
```

---

### Task 2: Independent, Fail-Closed v2 Ledger Reader

**Files:**
- Create: `AI Neural Gauge/AIActivity/AIActivityLedgerReader.swift`
- Create: `AI Neural Gauge/AIActivity/AIActivitySourceController.swift`
- Create: `AI Neural GaugeTests/AIActivityLedgerReaderTests.swift`
- Modify: `AI Neural Gauge.xcodeproj/project.pbxproj`

**Interfaces:**
- `AIActivityContainerLocating.containerURL() throws -> URL`
- `AIActivityLedgerReading.read(now: Date) async -> AIActivityLedgerSnapshot`
- `AIActivityLedgerSnapshot(active: [AIActivityRecord], recent: [AIActivityRecord], state: AIActivitySourceState, rejectedCount: Int)`
- `AIActivitySourceController.sample(now:)` never invokes or mutates v1 state.

- [ ] **Step 1: Write RED filesystem and isolation tests**

Cover injected temporary containers, `0700` directories, `0600` regular files, symlinks/nonregular files, non-UUID filenames, oversized records, partial temporary files, expired active records, recent records older than 24 hours, deterministic ordering, aggregate rejection counts, missing container, and one corrupt v2 file alongside a valid v1 fixture.

- [ ] **Step 2: Run the reader suite and verify RED**

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
xcodebuild test -project "AI Neural Gauge.xcodeproj" -scheme "AI Neural Gauge" \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ang-roundtable-task2-red \
  -only-testing:'AI Neural GaugeTests/AIActivityLedgerReaderTests'
```

Expected: compile failure because the v2 reader types do not exist.

- [ ] **Step 3: Implement metadata-first scanning with injected container resolution**

Reuse security behavior, not v1 schema code. Open only exact `<UUID>.json` regular files below `AIActivity/v2/active` or `recent`, reject symlinks and wrong ownership/permissions, cap bytes before decode, and never log a path or payload.

- [ ] **Step 4: Run v2 and v1 reader suites and verify GREEN**

Run Task 2 with both selectors:

```bash
  -only-testing:'AI Neural GaugeTests/AIActivityLedgerReaderTests' \
  -only-testing:'AI Neural GaugeTests/LocalAIActivityLedgerReaderTests'
```

Expected: both suites pass independently.

- [ ] **Step 5: Commit the reader slice**

```bash
git add "AI Neural Gauge/AIActivity/AIActivityLedgerReader.swift" \
  "AI Neural Gauge/AIActivity/AIActivitySourceController.swift" \
  "AI Neural GaugeTests/AIActivityLedgerReaderTests.swift" \
  "AI Neural Gauge.xcodeproj/project.pbxproj"
git commit -m "feat: read independent Roundtable activity ledger"
```

---

### Task 3: Secure Atomic Ledger Writer

**Files:**
- Create: `AI Gauge Reporter/AIActivityFileStore.swift`
- Create: `AI Neural GaugeTests/AIActivityFileStoreTests.swift`
- Modify: `AI Neural Gauge.xcodeproj/project.pbxproj`

**Interfaces:**
- `AIActivityFileStoring.begin(_ record: AIActivityRecord) throws`
- `AIActivityFileStoring.heartbeat(activityID: UUID, at: Date) throws`
- `AIActivityFileStoring.end(activityID: UUID, outcome: AIActivityOutcome, at: Date) throws`
- `SecureAIActivityFileStore(containerURL:fileManager:)` is actor-isolated or serialized.

- [ ] **Step 1: Write RED mutation tests**

Test `0700` directory creation, `0600` records, unique temp files, complete-file atomic rename, `O_NOFOLLOW`, owner checks, UUID filenames, directory synchronization, compare-and-swap heartbeats, active-to-recent transition, idempotent cleanup after a failed rename, concurrent distinct activities, and refusal to overwrite a symlink or an existing mismatched activity.

- [ ] **Step 2: Run focused tests and verify RED**

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
xcodebuild test -project "AI Neural Gauge.xcodeproj" -scheme "AI Neural Gauge" \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ang-roundtable-task3-red \
  -only-testing:'AI Neural GaugeTests/AIActivityFileStoreTests'
```

Expected: compile failure because `SecureAIActivityFileStore` does not exist.

- [ ] **Step 3: Implement the minimal atomic store**

Construct records from typed inputs, encode sorted keys, write using file-descriptor APIs, `fsync` the file, rename within the same directory, and `fsync` the directory. Never accept a caller-provided URL or filename.

- [ ] **Step 4: Run focused tests and verify GREEN**

Run Step 2 with `/tmp/ang-roundtable-task3-green`.

- [ ] **Step 5: Commit the writer slice**

```bash
git add "AI Gauge Reporter/AIActivityFileStore.swift" \
  "AI Neural GaugeTests/AIActivityFileStoreTests.swift" \
  "AI Neural Gauge.xcodeproj/project.pbxproj"
git commit -m "feat: write secure Roundtable activity leases"
```

---

### Task 4: Runtime Process Identity and PID-Reuse Defense

**Files:**
- Create: `AI Neural Gauge/AIActivity/RuntimeProcessIdentity.swift`
- Create: `AI Neural Gauge/AIActivity/RoundtableProcessAttribution.swift`
- Create: `AI Neural GaugeTests/RoundtableProcessAttributionTests.swift`
- Modify: `AI Neural Gauge/Monitoring/Models.swift:11-75`
- Modify: `AI Neural Gauge.xcodeproj/project.pbxproj`

**Interfaces:**
- `RuntimeProcessIdentity(executableBasename: String, startedAt: Date)`
- `RuntimeProcessIdentityResolving.resolve(pid: pid_t) throws -> RuntimeProcessIdentity`
- `SystemRuntimeProcessIdentityResolver` uses `proc_pidpath` and `proc_pidinfo` with `PROC_PIDTBSDINFO` and a `proc_bsdinfo` buffer.
- `RoundtableProcessAttribution.relabel(processes:records:resolver:) -> [ClassifiedProcess]`

- [ ] **Step 1: Write RED identity and attribution tests**

Test exact `llama-server` basename, matching PID/start time within timestamp precision, PID reuse, executable mismatch, missing process, cloud record, ended record, two records targeting one process, and preservation of aggregate CPU/memory sums and process count.

- [ ] **Step 2: Run focused tests and verify RED**

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
xcodebuild test -project "AI Neural Gauge.xcodeproj" -scheme "AI Neural Gauge" \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ang-roundtable-task4-red \
  -only-testing:'AI Neural GaugeTests/RoundtableProcessAttributionTests'
```

Expected: compile failure because the resolver and attribution types do not exist.

- [ ] **Step 3: Implement exact active-local association**

Resolve identity at association time. Return the original process unchanged on every uncertainty. Relabel only `rootName`/reason to `AI Roundtable · <participant>`; retain the original `ProcessRecord` and metric values.

- [ ] **Step 4: Run focused tests and verify GREEN**

Run Step 2 with `/tmp/ang-roundtable-task4-green`.

- [ ] **Step 5: Commit the attribution slice**

```bash
git add "AI Neural Gauge/AIActivity/RuntimeProcessIdentity.swift" \
  "AI Neural Gauge/AIActivity/RoundtableProcessAttribution.swift" \
  "AI Neural GaugeTests/RoundtableProcessAttributionTests.swift" \
  "AI Neural Gauge/Monitoring/Models.swift" \
  "AI Neural Gauge.xcodeproj/project.pbxproj"
git commit -m "feat: attribute verified Roundtable runtime processes"
```

---

### Task 5: Bounded Helper Protocol and Derived Allowlist

**Files:**
- Create: `AI Gauge Reporter/ReporterProtocol.swift`
- Create: `AI Neural GaugeTests/ReporterProtocolTests.swift`
- Modify: `AI Neural Gauge.xcodeproj/project.pbxproj`

**Interfaces:**
- Requests: `start_session`, `begin`, `end`, `shutdown` with an opaque UUID `request_id`.
- `ReporterRequestDecoder.decode(line:) -> Result<ReporterRequest, ReporterProtocolError>` rejects lines over 8 KiB and exact-key violations.
- `ReporterResponse` echoes only `request_id`, status, and generated `session_id` or `activity_id`; errors contain bounded codes, not caller data.
- `RoundtableRecordFactory.makeBeginRecord(participant:phase:stage:runtimePID:loopbackPort:sessionID:now:)` derives every non-input field.

- [ ] **Step 1: Write RED protocol matrix tests**

Test exact keys per command, duplicate/extra keys, invalid UTF-8/JSON, line length, request/session/activity UUIDs, positive local PID, numeric port 1024–65535, Fable null local inputs, fixed participant mappings, forbidden combinations, caller attempts to inject producer/runtime/timestamps/evidence, and safe response codes.

- [ ] **Step 2: Run protocol tests and verify RED**

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
xcodebuild test -project "AI Neural Gauge.xcodeproj" -scheme "AI Neural Gauge" \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ang-roundtable-task5-red \
  -only-testing:'AI Neural GaugeTests/ReporterProtocolTests'
```

Expected: compile failure because the reporter protocol types do not exist.

- [ ] **Step 3: Implement exact command DTOs and record derivation**

Use closed enums and explicit switches. Do not deserialize a full `AIActivityRecord` from standard input. Validate local PID through the injected `RuntimeProcessIdentityResolving` and store the captured start time; never persist the port.

- [ ] **Step 4: Run protocol tests and verify GREEN**

Run Step 2 with `/tmp/ang-roundtable-task5-green`.

- [ ] **Step 5: Commit the protocol slice**

```bash
git add "AI Gauge Reporter/ReporterProtocol.swift" \
  "AI Neural GaugeTests/ReporterProtocolTests.swift" \
  "AI Neural Gauge.xcodeproj/project.pbxproj"
git commit -m "feat: add bounded Roundtable reporter protocol"
```

---

### Task 6: Session Lifecycle, Helper Main Loop, and Heartbeats

**Files:**
- Create: `AI Gauge Reporter/ReporterSession.swift`
- Create: `AI Gauge Reporter/main.swift`
- Create: `AI Neural GaugeTests/ReporterSessionTests.swift`
- Modify: `AI Neural Gauge.xcodeproj/project.pbxproj`

**Interfaces:**
- `ReporterSession.start() -> UUID`
- `ReporterSession.begin(_:) async throws -> UUID`
- `ReporterSession.end(activityID:outcome:) async throws`
- `ReporterSession.shutdown(reason:) async` closes all open activities.
- Injected `Clock` and `HeartbeatScheduling` make 15/45-second behavior deterministic in tests.

- [ ] **Step 1: Write RED lifecycle tests**

Cover unique sessions/activities, concurrent operations, 15-second renewal, exact 45-second expiry, success/failure/cancel end, duplicate/unknown end, heartbeat failure isolated to one activity, orderly shutdown refusal with open operations until they are ended, EOF -> failure, interrupt -> cancelled, uncaught protocol error isolation, writer failure, and double shutdown.

- [ ] **Step 2: Run session tests and verify RED**

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
xcodebuild test -project "AI Neural Gauge.xcodeproj" -scheme "AI Neural Gauge" \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ang-roundtable-task6-red \
  -only-testing:'AI Neural GaugeTests/ReporterSessionTests'
```

Expected: compile failure because `ReporterSession` does not exist.

- [ ] **Step 3: Implement session state and the JSON Lines main loop**

The main loop reads at most 8 KiB per line, emits one response per accepted request, stops on EOF, and sends no record content to stderr. Signal handling may request actor cleanup, but lease expiry remains the guaranteed crash fallback.

- [ ] **Step 4: Run session and protocol suites and verify GREEN**

Run Task 6 selecting both `ReporterSessionTests` and `ReporterProtocolTests`.

- [ ] **Step 5: Commit the lifecycle slice**

```bash
git add "AI Gauge Reporter/ReporterSession.swift" "AI Gauge Reporter/main.swift" \
  "AI Neural GaugeTests/ReporterSessionTests.swift" \
  "AI Neural Gauge.xcodeproj/project.pbxproj"
git commit -m "feat: manage Roundtable reporter lifecycles"
```

---

### Task 7: Gauge Sampling, Presentation, and Resource Accounting

**Files:**
- Create: `AI Neural Gauge/AIActivity/AIActivityPresentation.swift`
- Create: `AI Neural GaugeTests/AIActivityPresentationTests.swift`
- Modify: `AI Neural Gauge/Workloads/WorkloadActivity.swift:5-91`
- Modify: `AI Neural Gauge/Permissions/SourceAvailability.swift:97-266`
- Modify: `AI Neural Gauge/Monitoring/SnapshotCollector.swift:12-167`
- Modify: `AI Neural Gauge/Monitoring/Models.swift:137-285`
- Modify: `AI Neural GaugeTests/SourceAvailabilityTests.swift`
- Modify: `AI Neural GaugeTests/SnapshotCollectorTests.swift`
- Modify: `AI Neural Gauge.xcodeproj/project.pbxproj`

**Interfaces:**
- Add `WorkloadActivity.Kind.aiActivity = "AI Activity"`; keep `.localAIActivity` unchanged.
- `AIActivityPresentation.activities(from:now:) -> [WorkloadActivity]` uses `.appReported` provenance.
- Snapshot carries `aiActivityState` separately from `localAIActivityState`.
- `SnapshotCollector` samples both controllers independently, then applies active-local attribution once.

- [ ] **Step 1: Write RED presentation and collector tests**

Assert titles for Gemma/GPT-OSS/Fable, roles, answer/critique/synthesis, loading/generation, local/cloud route, active/recent outcomes, app-reported provenance, no fabricated metrics, source unavailable versus empty, independent v1/v2 failure states, exact process metric totals before/after attribution, and no relabeling for Fable/recent/mismatched identity.

- [ ] **Step 2: Run focused suites and verify RED**

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
xcodebuild test -project "AI Neural Gauge.xcodeproj" -scheme "AI Neural Gauge" \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ang-roundtable-task7-red \
  -only-testing:'AI Neural GaugeTests/AIActivityPresentationTests' \
  -only-testing:'AI Neural GaugeTests/SourceAvailabilityTests' \
  -only-testing:'AI Neural GaugeTests/SnapshotCollectorTests'
```

Expected: compile failures for v2 snapshot/presentation properties.

- [ ] **Step 3: Implement the minimal independent sample path**

Compose v2 beside v1; do not merge source states. Map cloud Fable to `.cloud`, local participants to `.local`, and keep all token/memory fields null. Apply process attribution to the single classified-process array before grouping.

- [ ] **Step 4: Run focused suites and verify GREEN**

Run Step 2 with `/tmp/ang-roundtable-task7-green` and also run `WorkloadActivityTests`.

- [ ] **Step 5: Commit the sampling slice**

```bash
git add "AI Neural Gauge/AIActivity/AIActivityPresentation.swift" \
  "AI Neural GaugeTests/AIActivityPresentationTests.swift" \
  "AI Neural Gauge/Workloads/WorkloadActivity.swift" \
  "AI Neural Gauge/Permissions/SourceAvailability.swift" \
  "AI Neural Gauge/Monitoring/SnapshotCollector.swift" \
  "AI Neural Gauge/Monitoring/Models.swift" \
  "AI Neural GaugeTests/SourceAvailabilityTests.swift" \
  "AI Neural GaugeTests/SnapshotCollectorTests.swift" \
  "AI Neural Gauge.xcodeproj/project.pbxproj"
git commit -m "feat: present Roundtable activity without double counting"
```

---

### Task 8: App Composition, Operator Console, Menu Bar, and Safe Diagnostics

**Files:**
- Modify: `AI Neural Gauge/App/AINeuralGaugeApp.swift:3-118`
- Modify: `AI Neural Gauge/Dashboard/DashboardPresentation.swift:9-62,220-251`
- Modify: `AI Neural Gauge/Dashboard/OperatorConsoleSections.swift:75-195`
- Modify: `AI Neural Gauge/MenuBar/CompactStatusView.swift:43-183`
- Modify: `AI Neural Gauge/Support/DiagnosticsReport.swift:114-170`
- Modify: `AI Neural GaugeTests/DashboardPresentationTests.swift`
- Modify: `AI Neural GaugeTests/DiagnosticsReportTests.swift`
- Modify: `AI Neural GaugeUITests/AINeuralGaugeUITests.swift`

**Interfaces:**
- Operator console labels Roundtable rows `App reported` and displays participant, role, phase, stage, route, and bounded state.
- Menu bar shows at most one active Roundtable row before one recent row; it never replaces higher-priority health warnings.
- Diagnostics expose v2 configuration state and accepted/rejected aggregate counts only.

- [ ] **Step 1: Write RED semantic/UI tests**

Add deterministic fixtures for local Gemma generation, cloud Fable critique, recent failure, v2 unavailable with v1 available, and no activity. Assert exact truth wording, accessibility identifiers, warning precedence, absence of CPU/GPU/ANE attribution text, and diagnostics free of IDs, filenames, ports, paths, prompts, and record JSON.

- [ ] **Step 2: Run focused tests and verify RED**

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
xcodebuild test -project "AI Neural Gauge.xcodeproj" -scheme "AI Neural Gauge" \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ang-roundtable-task8-red \
  -only-testing:'AI Neural GaugeTests/DashboardPresentationTests' \
  -only-testing:'AI Neural GaugeTests/DiagnosticsReportTests'
```

Expected: failing assertions because no v2 UI/source exists.

- [ ] **Step 3: Add v2 composition and bounded presentation**

Use the existing configured App Group URL to create an independent v2 controller. Keep v1 settings behavior unchanged. Prefer compact text such as `Gemma · synthesis · generating` and `Fable · critique · cloud`, with full role/provenance in the dashboard.

- [ ] **Step 4: Run unit and targeted UI tests and verify GREEN**

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
xcodebuild test -project "AI Neural Gauge.xcodeproj" -scheme "AI Neural Gauge" \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ang-roundtable-task8-green \
  -only-testing:'AI Neural GaugeTests/DashboardPresentationTests' \
  -only-testing:'AI Neural GaugeTests/DiagnosticsReportTests' \
  -only-testing:'AI Neural GaugeUITests/AINeuralGaugeUITests/testRoundtableActivityProvenance'
```

- [ ] **Step 5: Commit the UI slice**

```bash
git add "AI Neural Gauge/App/AINeuralGaugeApp.swift" \
  "AI Neural Gauge/Dashboard/DashboardPresentation.swift" \
  "AI Neural Gauge/Dashboard/OperatorConsoleSections.swift" \
  "AI Neural Gauge/MenuBar/CompactStatusView.swift" \
  "AI Neural Gauge/Support/DiagnosticsReport.swift" \
  "AI Neural GaugeTests/DashboardPresentationTests.swift" \
  "AI Neural GaugeTests/DiagnosticsReportTests.swift" \
  "AI Neural GaugeUITests/AINeuralGaugeUITests.swift"
git commit -m "feat: show truthful Roundtable activity status"
```

---

### Task 9: Embed the Reporter and Verify Unsigned Packaging Topology

**Files:**
- Create: `AI Gauge Reporter/AI-Gauge-Reporter.entitlements`
- Create: `AI Gauge Reporter/Info.plist`
- Modify: `AI Neural Gauge/Resources/Info.plist`
- Modify: `AI Neural Gauge.xcodeproj/project.pbxproj`
- Modify: `scripts/build-release.sh`
- Modify: `scripts/verify-release.sh`
- Create: `AI Neural GaugeTests/AIActivityCrossRepoIntegrationTests.swift`

**Interfaces:**
- Native target product: `ai-gauge-reporter` (`com.apple.product-type.tool`).
- App copy phase destination: `Contents/Helpers/ai-gauge-reporter`.
- The tool target sets `CREATE_INFOPLIST_SECTION_IN_BINARY = YES` and compiles `AI Gauge Reporter/Info.plist` into the Mach-O so the signed helper can read the same App Group configuration without a caller-supplied identifier.
- Helper and app resolve the same configured App Group; helper fails closed if missing.
- Release verification checks helper presence, executable bit, Team ID/signing order, hardened runtime, and exact App Group entitlement after a signed build.

- [ ] **Step 1: Write RED project/package verification tests**

Add source-level tests that inspect the built Debug app, require exactly one helper at the supported path, execute `start_session`/`shutdown` against an injected temporary container configuration, and verify the canonical v2 fixture decodes. Add script checks that reject a missing/unsigned helper in a release archive.

- [ ] **Step 2: Run an unsigned Debug build and verify RED**

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
xcodebuild build -project "AI Neural Gauge.xcodeproj" -scheme "AI Neural Gauge" \
  -configuration Debug -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ang-roundtable-task9-red CODE_SIGNING_ALLOWED=NO
test -x '/tmp/ang-roundtable-task9-red/Build/Products/Debug/AI Neural Gauge.app/Contents/Helpers/ai-gauge-reporter'
```

Expected: the final `test -x` fails because the helper target/copy phase does not exist.

- [ ] **Step 3: Add helper target, dependency, copy phase, and configuration**

Compile shared contract/store/protocol/session sources into the helper, exclude `main.swift` from app/tests, and include testable helper sources in the unit-test target. Make the helper target a dependency, enable the embedded Info-plist section, and copy its product into `Contents/Helpers`.

- [ ] **Step 4: Run unsigned topology and interoperability checks and verify GREEN**

Repeat Step 2 with `/tmp/ang-roundtable-task9-green`, then run:

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
xcodebuild test -project "AI Neural Gauge.xcodeproj" -scheme "AI Neural Gauge" \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ang-roundtable-task9-tests \
  -only-testing:'AI Neural GaugeTests/AIActivityCrossRepoIntegrationTests'
```

Expected: helper exists at the one supported path, protocol round-trip passes, and the 22-field fixture matches.

- [ ] **Step 5: Commit the packaging slice**

```bash
git add "AI Gauge Reporter" "AI Neural Gauge/Resources/Info.plist" \
  "AI Neural Gauge.xcodeproj/project.pbxproj" \
  "scripts/build-release.sh" "scripts/verify-release.sh" \
  "AI Neural GaugeTests/AIActivityCrossRepoIntegrationTests.swift"
git commit -m "build: embed signed Roundtable reporter helper"
```

---

### Task 10: Privacy Documentation and Full Source Verification

**Files:**
- Modify: `README.md`
- Modify: `PRIVACY.md`
- Modify: `docs/superpowers/specs/2026-10-02-ai-roundtable-activity-integration-design.md`

**Interfaces:**
- Documentation distinguishes `macOS sampled`, `backend reported`, and `app reported` evidence.
- Documentation states nonparticipating apps remain invisible and no per-app GPU/ANE metric exists.
- Documentation lists the content-free 24-hour recent retention and user-visible source state.

- [ ] **Step 1: Add a failing privacy vocabulary scan**

```bash
test "$(rg -n 'AI Roundtable|app reported|24 hours|Neural Engine' README.md PRIVACY.md | wc -l | tr -d ' ')" -ge 4
```

Expected: failure because the required Roundtable disclosures are absent.

- [ ] **Step 2: Write the minimal disclosure and operator guidance**

Describe what is visible, what is not, how expiry works, how to disable/remove the helper integration, and why a reported lifecycle is not hardware attribution. Do not claim analytics, global model detection, or App Store availability.

- [ ] **Step 3: Run full source verification**

```bash
git diff --check
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
xcodebuild test -project "AI Neural Gauge.xcodeproj" -scheme "AI Neural Gauge" \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ang-roundtable-full-tests
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
xcodebuild build -project "AI Neural Gauge.xcodeproj" -scheme "AI Neural Gauge" \
  -configuration Release -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ang-roundtable-release-unsigned CODE_SIGNING_ALLOWED=NO
```

Expected: all unit/UI tests pass and the unsigned Release build succeeds. This is source/build evidence only, not signing or release evidence.

- [ ] **Step 4: Commit documentation**

```bash
git add README.md PRIVACY.md docs/superpowers/specs/2026-10-02-ai-roundtable-activity-integration-design.md
git commit -m "docs: explain Roundtable activity reporting boundary"
```

---

## Coordinated Integration Acceptance Sequence

Each item is a separate gate. Stop after each gate and retain its evidence.

- [ ] **Gate A — Roundtable safe baseline:** Complete Task 1 of `docs/superpowers/plans/2026-10-02-ai-roundtable-runner-integration.md`; verify no private session/inventory/context artifacts are tracked.
- [ ] **Gate B — Byte handshake:** Compare the two canonical fixture files with `cmp -s`; run Gauge decoder and Python fixture tests; require exact 22-key equality.
- [ ] **Gate C — Source tests:** Run the full Gauge Xcode suite and full Roundtable Python suite from clean checkouts.
- [ ] **Gate D — Unsigned packaging:** Verify the helper is embedded in a fresh unsigned app build. Do not infer signing readiness.
- [ ] **Gate E — Signing authorization:** After Scott explicitly approves, archive/sign the helper first and outer app second; verify Team ID, hardened runtime, App Group entitlement, designated requirement, and nested signature.
- [ ] **Gate F — Notarization authorization:** Submit the exact signed archive, staple it, run Gatekeeper assessment, and preserve archive hash and Apple result.
- [ ] **Gate G — Installation authorization:** Install only the approved artifact; verify version/build/hash/helper path and preserve rollback copy.
- [ ] **Gate H — Live local acceptance:** Run one Gemma and one GPT-OSS operation. Observe loading then generation, PID/start-time process attribution, no duplicate CPU/RAM, success transition, and 24-hour recent state.
- [ ] **Gate I — Live cloud acceptance:** Run Fable. Observe cloud generation with no local process/resource attribution.
- [ ] **Gate J — Failure acceptance:** Kill the helper, kill the runner, interrupt a model call, corrupt one v2 record, and disable source access in controlled tests. Require runner continuity, lease disappearance within 45 seconds, and unaffected v1 LocalOCR activity.
- [ ] **Gate K — Merge authorization:** Review commits and acceptance receipts before merging. Merge is not publication.
- [ ] **Gate L — Tag/release/publication authorization:** Create tags, GitHub release assets, announcement copy, and installed updates only after separate Scott approvals. Preserve hashes and download evidence.

## Final Plan Audit

- [ ] Confirm every v2 schema reference says 22 keys and every v1 reference says 17 keys.
- [ ] Confirm the canonical fixture bytes match the Roundtable plan exactly.
- [ ] Confirm no task adds Apple-daemon heuristics, port scanning, prompts, responses, paths, costs, or error text to telemetry.
- [ ] Confirm no test counts a signed build, notarization, installation, merge, publication, or release as implied by an earlier gate.
- [ ] Confirm all new production interfaces have an injected test boundary and every implementation task starts with a RED test.
- [ ] Confirm `git status --short` is clean after the final planning/implementation commit.
