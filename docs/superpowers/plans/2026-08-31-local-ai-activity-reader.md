# Local AI Activity Reader Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a fail-closed, content-free Local AI Activity reader to AI Neural Gauge so macOS can classify LocalOCR processes and present active or recent participating-app model work without claiming system-wide or per-app Neural Engine visibility.

**Architecture:** Keep process classification, loopback backend sampling, and participating-app reporting as independent evidence sources. Decode a strict v1 contract from an injected App Group container, scan atomic per-operation leases into safe source state, map valid records into app-reported workload presentation, and use an optional no-payload macOS notification only to request a coalesced rescan. Production App Group configuration and entitlements remain disabled until their separate authorization gate.

**Tech Stack:** Swift 6, Foundation, SwiftUI, DistributedNotificationCenter on macOS, XCTest/XCUI, Xcode at `/Applications/Xcode.app/Contents/Developer`.

**Spec:** `docs/superpowers/specs/2026-08-31-apple-foundation-model-activity-design.md` at approved commit `2245dab`

## Global Constraints

- The App Group lease ledger is the only source of truth for participating-app activity; a notification can request only a rescan.
- Version 1 accepts only `foundation_models`, `core_ml`, `mlx`, and `local_runtime` runtime families.
- Nonparticipating applications remain invisible, and the UI must retain the disclosure `Neural Engine utilization is unavailable`.
- Never infer Foundation Models activity from `aned`, `modelmanagerd`, `modelcatalogd`, `GenerativeExperiencesSafetyInferenceProvider`, or another Apple service process.
- LocalOCR process classification changes visible CPU and memory accounting but never creates model activity.
- Every v1 key is required; nullable fields use JSON `null`; unknown keys, versions, enums, producers, identifiers, invalid timestamps, oversized records, symlinks, and non-regular files fail closed.
- Active leases expire 45 seconds after the last valid heartbeat; recent ended records expire after at most 24 hours.
- Reader diagnostics expose only configuration state, safe validation categories, and aggregate counts; never raw records, runtime identifiers, paths, URLs, prompts, responses, filenames, document data, errors, or extracted values.
- Missing or inaccessible configuration means `Activity source not configured` or `Activity sharing unavailable`, never zero activity or device idle.
- No network transport, iCloud synchronization, analytics, telemetry, Apple-daemon heuristic, or unverified developer-ledger fallback is added.
- Production code receives the App Group identifier through configuration and must not hard-code a candidate identifier or Team-ID-only group.
- `/Applications/Xcode.app/Contents/Developer` is the executable test toolchain for this plan; changing toolchains is a separate environment decision.
- Registration, entitlement application, signing, notarization, TestFlight, installation, merge, publication, and release are independent authorization gates and are not performed by this plan.

---

## File and Responsibility Map

### New production files

- `AI Neural Gauge/LocalAIActivity/LocalAIActivityContract.swift` — exact v1 value types, allowlisted enums, invariants, and registered producer descriptions.
- `AI Neural Gauge/LocalAIActivity/LocalAIActivityDecoder.swift` — size-capped exact-key JSON decoding and fail-closed validation categories.
- `AI Neural Gauge/LocalAIActivity/LocalAIActivityLedgerReader.swift` — injected-container filesystem scan, regular-file and permissions checks, active/recent retention, and safe aggregate state.
- `AI Neural Gauge/LocalAIActivity/LocalAIActivitySourceController.swift` — shared actor that gates reads/clears from user settings and keeps disabled/not-configured states distinct.
- `AI Neural Gauge/LocalAIActivity/LocalAIActivityWakeObserver.swift` — optional no-payload macOS rescan hint with injectable notification center.
- `AI Neural Gauge/LocalAIActivity/LocalAIActivityPresentation.swift` — deterministic, content-free mapping into workload and UI wording.

### Existing production files modified

- `AI Neural Gauge/Classification/AIProcessClassifier.swift:3-161` — exact LocalOCR Studio, `localocr`, and `localocr-mcp` recognition without broad substring matches.
- `AI Neural Gauge/Monitoring/Models.swift:79-163,208-260` — add app-reported provenance and safe Local AI Activity source state to snapshots.
- `AI Neural Gauge/Workloads/WorkloadActivity.swift:5-91` — add a concurrent-safe Local AI Activity kind, source ID, and explicit provenance.
- `AI Neural Gauge/Permissions/SourceAvailability.swift:97-266` — inject and sample the ledger independently of Ollama and LM Studio.
- `AI Neural Gauge/Monitoring/SnapshotCollector.swift:12-111` — carry ledger state and app-reported activity without changing process metrics or backend state.
- `AI Neural Gauge/Monitoring/MonitoringService.swift:21-186` — accept bounded wake-triggered forced refreshes through existing refresh coalescing.
- `AI Neural Gauge/App/AINeuralGaugeApp.swift:8-83` — build configuration-gated reader/wake dependencies and stop observation at app teardown.
- `AI Neural Gauge/MenuBar/CompactStatusView.swift:3-178` — show distinct active/recent app-reported activity and truthful absent-source wording.
- `AI Neural Gauge/Dashboard/AdvancedDiagnosticsView.swift` — show the Local AI Activity source separately from backend/process evidence.
- `AI Neural Gauge/Support/DiagnosticsReport.swift:60-138` — add safe ledger state and aggregate counts only.
- `AI Neural Gauge/Settings/AppSettings.swift:37-124` — persist the user's participating-app activity-sharing preference.
- `AI Neural Gauge/Settings/MonitoringSettingsView.swift:14-50` — expose enable/disable and clear-recent controls with truthful disclosure.
- `AI Neural Gauge.xcodeproj/project.pbxproj` — add production, test, and fixture resources to their exact targets without adding production entitlements.
- `README.md` and `PRIVACY.md` — disclose participating-app visibility, content-free retention, and unavailable ANE utilization.

### New tests and fixtures

- `AI Neural GaugeTests/LocalAIActivityContractTests.swift`
- `AI Neural GaugeTests/LocalAIActivityLedgerReaderTests.swift`
- `AI Neural GaugeTests/LocalAIActivityCrossAppIntegrationTests.swift`
- `AI Neural GaugeTests/LocalAIActivityPresentationTests.swift`
- `AI Neural GaugeTests/LocalAIActivityWakeObserverTests.swift`
- `AI Neural GaugeTests/Fixtures/LocalAIActivity/v1/localocr-foundation-models-active.json`

### Existing tests modified

- `AI Neural GaugeTests/AIProcessClassifierTests.swift`
- `AI Neural GaugeTests/SourceAvailabilityTests.swift`
- `AI Neural GaugeTests/SnapshotCollectorTests.swift`
- `AI Neural GaugeTests/MonitoringServiceTests.swift`
- `AI Neural GaugeTests/GaugeFormatterTests.swift`
- `AI Neural GaugeTests/DiagnosticsReportTests.swift`
- `AI Neural GaugeUITests/AINeuralGaugeUITests.swift`

---

### Task 1: Exact LocalOCR Process Classification

**Files:**
- Modify: `AI Neural Gauge/Classification/AIProcessClassifier.swift:3-161`
- Modify: `AI Neural GaugeTests/AIProcessClassifierTests.swift:4-198`

**Interfaces:**
- Consumes: `ProcessRecord.commandName: String` and `ProcessRecord.arguments: String`.
- Produces: `AIProcessClassifier.classify(_:) -> [ClassifiedProcess]` entries with `rootName == "LocalOCR Studio"`, `"LocalOCR MCP"`, or `"LocalOCR CLI"` only for exact recognized app/executable forms.
- Boundary: classification affects process CPU/RAM only and produces no `LocalAIActivityRecord`.

- [ ] **Step 1: Write exact-match and false-positive tests**

```swift
func testClassifiesExactLocalOCRTargetsWithoutCreatingGenericMatches() {
    let records = [
        record(pid: 201, ppid: 1, commandName: "LocalOCR Studio", arguments: "/Applications/LocalOCR Studio.app/Contents/MacOS/LocalOCR Studio"),
        record(pid: 202, ppid: 1, commandName: "localocr-mcp", arguments: "/Applications/LocalOCR Studio.app/Contents/Helpers/localocr-mcp"),
        record(pid: 203, ppid: 1, commandName: "localocr", arguments: "/Applications/LocalOCR Studio.app/Contents/Helpers/localocr"),
        record(pid: 204, ppid: 1, commandName: "localocr-backup", arguments: "/tmp/localocr-backup"),
        record(pid: 205, ppid: 1, commandName: "python3", arguments: "python3 /tmp/localocr-mcp-notes.py")
    ]

    let names = Dictionary(uniqueKeysWithValues: AIProcessClassifier().classify(records).map { ($0.record.pid, $0.rootName) })
    XCTAssertEqual(names[201], "LocalOCR Studio")
    XCTAssertEqual(names[202], "LocalOCR MCP")
    XCTAssertEqual(names[203], "LocalOCR CLI")
    XCTAssertNil(names[204])
    XCTAssertNil(names[205])
}
```

- [ ] **Step 2: Run the focused test and verify RED**

Run:

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
xcodebuild test -project "AI Neural Gauge.xcodeproj" -scheme "AI Neural Gauge" \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ang-local-ai-task1-red \
  -only-testing:'AI Neural GaugeTests/AIProcessClassifierTests/testClassifiesExactLocalOCRTargetsWithoutCreatingGenericMatches'
```

Expected: FAIL because the three exact LocalOCR records are not classified with their required canonical names.

- [ ] **Step 3: Add exact executable/app match helpers**

```swift
private enum ExactKnownProcess: String {
    case localOCRStudio = "LocalOCR Studio"
    case localOCRMCP = "LocalOCR MCP"
    case localOCRCLI = "LocalOCR CLI"
}

private func exactKnownProcess(for record: ProcessRecord) -> ExactKnownProcess? {
    let executable = URL(fileURLWithPath: record.arguments.split(separator: " ").first.map(String.init) ?? "").lastPathComponent
    if record.commandName == "LocalOCR Studio" || executable == "LocalOCR Studio" { return .localOCRStudio }
    if record.commandName == "localocr-mcp" || executable == "localocr-mcp" { return .localOCRMCP }
    if record.commandName == "localocr" || executable == "localocr" { return .localOCRCLI }
    return nil
}
```

Call this helper before token matching and preserve exact names through `productName(for:matchedToken:)`. Do not add `localocr` to `knownTokens` or `weakArgumentTokens` because substring matching would classify unrelated files.

- [ ] **Step 4: Run the full classifier suite and verify GREEN**

Run the Task 1 command without the method suffix.

Expected: all `AIProcessClassifierTests` pass, including existing false-positive coverage.

- [ ] **Step 5: Commit the classification slice**

```bash
git add "AI Neural Gauge/Classification/AIProcessClassifier.swift" \
  "AI Neural GaugeTests/AIProcessClassifierTests.swift"
git commit -m "feat: classify exact LocalOCR processes"
```

---

### Task 2: Strict Version 1 Contract Decoder and Golden Fixture

**Files:**
- Create: `AI Neural Gauge/LocalAIActivity/LocalAIActivityContract.swift`
- Create: `AI Neural Gauge/LocalAIActivity/LocalAIActivityDecoder.swift`
- Create: `AI Neural GaugeTests/LocalAIActivityContractTests.swift`
- Create: `AI Neural GaugeTests/Fixtures/LocalAIActivity/v1/localocr-foundation-models-active.json`
- Modify: `AI Neural Gauge.xcodeproj/project.pbxproj`

**Interfaces:**
- Produces: `LocalAIActivityRecord`, `LocalAIProducerRole`, `LocalAIPlatform`, `LocalAIRuntimeFamily`, `LocalAIRoute`, `LocalAIOperation`, `LocalAIProductTask`, `LocalAIState`, `LocalAIOutcome`, and `LocalAIActivityEvidence` as `String`, `Codable`, `Sendable` enums.
- Produces: `LocalAIActivityDecoder.decode(_ data: Data, now: Date) -> Result<LocalAIActivityRecord, LocalAIActivityValidationError>`.
- Produces: `LocalAIActivityValidationError.Category` with only `oversized`, `malformedJSON`, `unknownSchema`, `unexpectedKeys`, `invalidIdentifier`, `unknownProducer`, `invalidEnum`, `invalidTimestamp`, `invalidState`, and `forbiddenValue`.
- Consumes: registered producer map `com.rayconsulting.localocr` to display title `LocalOCR` and allowed roles `studio`, `mcp`, `cli`, `ios_app`.

- [ ] **Step 1: Commit the exact cross-repository golden JSON shape as a test resource**

```json
{"activity_id":"11111111-1111-4111-8111-111111111111","ended_at":null,"evidence":"participating_app_reported","expires_at":"2026-08-31T14:00:45Z","heartbeat_at":"2026-08-31T14:00:00Z","operation":"generation","outcome":null,"platform":"macos","producer_id":"com.rayconsulting.localocr","producer_role":"studio","product_task":"summarize","route":"on_device","runtime_family":"foundation_models","runtime_identifier":"SystemLanguageModel.default","schema_version":1,"started_at":"2026-08-31T14:00:00Z","state":"active"}
```

Save it with one trailing newline. This file is the reader mirror of LocalOCR's canonical `tests/LocalOCRIntelligenceTests/Fixtures/LocalAIActivity/v1/localocr-foundation-models-active.json` and is the named cross-repository interoperability handshake.

- [ ] **Step 2: Write RED tests for valid decoding, exact keys, enums, identifiers, and content-bearing values**

```swift
func testDecodesCanonicalLocalOCRFoundationModelsFixture() throws {
    let data = try fixture("localocr-foundation-models-active")
    let record = try XCTUnwrap(try LocalAIActivityDecoder().decode(data, now: date("2026-08-31T14:00:30Z")).get())
    XCTAssertEqual(record.runtimeFamily, .foundationModels)
    XCTAssertEqual(record.runtimeIdentifier, "SystemLanguageModel.default")
    XCTAssertEqual(record.producerRole, .studio)
    XCTAssertEqual(record.state, .active)
}

func testRejectsUnknownKeysAndPathOrURLRuntimeIdentifiers() {
    XCTAssertEqual(category(jsonAdding: ["prompt": "secret"]), .unexpectedKeys)
    XCTAssertEqual(category(replacing: ["runtime_identifier": "/Users/example/model"]), .forbiddenValue)
    XCTAssertEqual(category(replacing: ["runtime_identifier": "https://example.test/model"]), .forbiddenValue)
}
```

Add table-driven cases for schema `2`, each unknown enum, non-UUID activity ID, unregistered producer, missing required key, omitted nullable key, active records with outcome/ended time, ended records without outcome/ended time, timestamps beyond five minutes of `now`, timestamps before 2024-01-01, `started_at > heartbeat_at`, `heartbeat_at >= expires_at`, and data larger than `16_384` bytes.

- [ ] **Step 3: Run the contract suite and verify RED**

Run:

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
xcodebuild test -project "AI Neural Gauge.xcodeproj" -scheme "AI Neural Gauge" \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ang-local-ai-task2-red \
  -only-testing:'AI Neural GaugeTests/LocalAIActivityContractTests'
```

Expected: compile failure because `LocalAIActivityDecoder` and the v1 contract types do not exist.

- [ ] **Step 4: Implement the exact contract types and a two-phase exact-key decoder**

```swift
struct LocalAIActivityRecord: Equatable, Sendable {
    let schemaVersion: Int
    let activityID: UUID
    let producerID: String
    let producerRole: LocalAIProducerRole
    let platform: LocalAIPlatform
    let runtimeFamily: LocalAIRuntimeFamily
    let runtimeIdentifier: String?
    let route: LocalAIRoute
    let operation: LocalAIOperation
    let productTask: LocalAIProductTask?
    let state: LocalAIState
    let startedAt: Date
    let heartbeatAt: Date
    let expiresAt: Date
    let endedAt: Date?
    let outcome: LocalAIOutcome?
    let evidence: LocalAIActivityEvidence
}

struct LocalAIActivityDecoder: Sendable {
    static let maximumRecordBytes = 16_384
    func decode(_ data: Data, now: Date) -> Result<LocalAIActivityRecord, LocalAIActivityValidationError>
}
```

First parse `JSONSerialization.jsonObject` as `[String: Any]`, require the key set to equal the 17 schema keys exactly, then decode a private `RawV1Record` whose enum-shaped fields remain strings until allowlist validation, using `JSONDecoder` with `.iso8601`. Validate registered producer/role pairs, fixed `SystemLanguageModel.default` only for Foundation Models, null identifier for families without a registered stable identifier, the state invariants, a lower timestamp bound of `2024-01-01T00:00:00Z`, and no timestamp more than five minutes after `now` except a valid lease/retention expiry derived from its heartbeat or ended time.

- [ ] **Step 5: Add project entries and run the contract suite GREEN**

Add both production files to the app and unit-test host compilation, add the JSON fixture to the unit-test Resources phase, then rerun Task 2 with `/tmp/ang-local-ai-task2-green`.

Expected: all valid and rejection cases pass; no raw decoded value appears in an error description.

- [ ] **Step 6: Commit the contract slice**

```bash
git add "AI Neural Gauge/LocalAIActivity/LocalAIActivityContract.swift" \
  "AI Neural Gauge/LocalAIActivity/LocalAIActivityDecoder.swift" \
  "AI Neural GaugeTests/LocalAIActivityContractTests.swift" \
  "AI Neural GaugeTests/Fixtures/LocalAIActivity/v1/localocr-foundation-models-active.json" \
  "AI Neural Gauge.xcodeproj/project.pbxproj"
git commit -m "feat: decode strict local AI activity contract"
```

---

### Task 3: Secure App Group Lease Ledger Reader

**Files:**
- Create: `AI Neural Gauge/LocalAIActivity/LocalAIActivityLedgerReader.swift`
- Create: `AI Neural Gauge/LocalAIActivity/LocalAIActivitySourceController.swift`
- Create: `AI Neural GaugeTests/LocalAIActivityLedgerReaderTests.swift`
- Create: `AI Neural GaugeTests/LocalAIActivityCrossAppIntegrationTests.swift`
- Modify: `AI Neural Gauge.xcodeproj/project.pbxproj`

**Interfaces:**
- Consumes: `LocalAIActivityDecoder.decode(_:now:)` from Task 2.
- Produces: `LocalAIActivityConfiguration(groupIdentifier: String?, wakeNotificationName: Notification.Name?, isEnabled: Bool)`, `LocalAIActivityContainerLocating.containerURL() -> URL?`, and `ConfiguredLocalAIActivityContainer(configuration:fileManager:)` with no default group identifier.
- Produces: `LocalAIActivityLedgerReading.scan(now:) -> LocalAIActivityLedgerSnapshot` and `clearRecent(now:) -> LocalAIActivityClearResult`.
- Produces: `LocalAIActivityLedgerSnapshot(active: [LocalAIActivityRecord], recent: [LocalAIActivityRecord], state: LocalAIActivitySourceState, validationCounts: [LocalAIActivityValidationError.Category: Int])`.
- Produces: `LocalAIActivitySourceState` cases `.notConfigured`, `.disabled`, `.unavailable`, and `.available(activeCount: Int, recentCount: Int, rejectedCount: Int)`.
- Produces: actor `LocalAIActivitySourceController.sample(now:) async`, `setEnabled(_:)`, and `clearRecent(now:) async`; when disabled it does not call the ledger reader.

- [ ] **Step 1: Write RED filesystem and lifecycle tests using an injected temporary container**

```swift
func testLaunchMidOperationReconstructsActiveAndLaunchAfterCompletionReadsRecent() throws {
    let fixture = try TemporaryLedger()
    try fixture.writeCanonicalActive(id: canonicalID, permissions: 0o600)
    var result = fixture.reader.scan(now: date("2026-08-31T14:00:30Z"))
    XCTAssertEqual(result.active.map(\.activityID), [canonicalID])

    try fixture.moveCanonicalToRecent(outcome: .success, endedAt: date("2026-08-31T14:00:40Z"))
    result = fixture.reader.scan(now: date("2026-08-31T14:10:00Z"))
    XCTAssertTrue(result.active.isEmpty)
    XCTAssertEqual(result.recent.map(\.outcome), [.success])
}
```

Add explicit cases for no configured URL, inaccessible container, missing `LocalAIActivity/v1` tree, two concurrent active files, expired active ignored, 24-hour recent ignored, cleanup failure not reviving expired data, symlinked directory/file, filename not equal to `<activity-id>.json`, non-regular file, file over 16 KB, file mode other than `0600`, directory mode other than `0700`, traversal attempts, duplicate activity ID across active/recent, malformed JSON, and mixed valid/invalid files returning valid activity plus safe rejection counts.

Add `LocalAIActivityCrossAppIntegrationTests.testReadsProducerPhaseFromInjectedContainer()`. It reads `LOCAL_AI_ACTIVITY_ACCEPTANCE_CONTAINER`, `LOCAL_AI_ACTIVITY_ACCEPTANCE_EXPECTATION`, and `LOCAL_AI_ACTIVITY_ACCEPTANCE_NOW`; calls `XCTSkip` when the three-variable harness is absent; injects the directory and parsed UTC date into the reader; and asserts exact states `active`, `recent_success`, `recent_cancelled`, `recent_failure`, or `expired_recent`. It must never resolve a real App Group container.

- [ ] **Step 2: Run the ledger suite and verify RED**

Run:

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
xcodebuild test -project "AI Neural Gauge.xcodeproj" -scheme "AI Neural Gauge" \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ang-local-ai-task3-red \
  -only-testing:'AI Neural GaugeTests/LocalAIActivityLedgerReaderTests'
```

Expected: compile failure because `LocalAIActivityLedgerReader` and its source-state types do not exist.

- [ ] **Step 3: Implement container resolution and secure directory enumeration**

```swift
protocol LocalAIActivityContainerLocating: Sendable {
    func containerURL() -> URL?
}

protocol LocalAIActivityLedgerReading: Sendable {
    func scan(now: Date) -> LocalAIActivityLedgerSnapshot
    func clearRecent(now: Date) -> LocalAIActivityClearResult
}

struct LocalAIActivityLedgerReader: LocalAIActivityLedgerReading, Sendable {
    let containerLocator: any LocalAIActivityContainerLocating
    let decoder: LocalAIActivityDecoder
    let fileManager: FileManager
    func scan(now: Date) -> LocalAIActivityLedgerSnapshot
}

actor LocalAIActivitySourceController {
    init(reader: (any LocalAIActivityLedgerReading)?, enabled: Bool)
    func sample(now: Date) -> LocalAIActivityLedgerSnapshot
    func setEnabled(_ enabled: Bool)
    func clearRecent(now: Date) -> LocalAIActivityClearResult
}
```

`LocalAIActivityConfiguration` reads optional Info.plist keys `LocalAIActivityAppGroupIdentifier`, `LocalAIActivityWakeNotificationName`, and `LocalAIActivityEnabled`; absent keys produce `.notConfigured`, and an explicit false enable flag produces `.disabled`. Resolve only `LocalAIActivity/v1/active` and `recent` beneath the injected container. Use resource values with `.isRegularFileKey`, `.isSymbolicLinkKey`, and `.fileSizeKey`; reject links before opening; use `open(..., O_RDONLY | O_NOFOLLOW)` plus `fstat` on macOS to confirm regular files, mode `0600`, owner equal to the current effective UID, and size at most 16 KB. Validate directory owner/mode `0700`. Read through the descriptor, decode, confirm filename UUID equals `activityID`, enforce directory/state agreement, deduplicate by activity ID, sort active by `startedAt` and recent by `endedAt`, and opportunistically unlink only already-validated expired records inside the configured directories. `clearRecent(now:)` removes only validated regular recent records beneath that directory, reports aggregate removed/failed counts, never follows links, and never touches active records. The controller owns the user's enabled state; `.disabled` short-circuits before any filesystem read and disables wake observation, while a missing configured reader remains `.notConfigured` regardless of the preference.

- [ ] **Step 4: Run the ledger suite GREEN and inspect leaked fixture paths**

Run Task 3 with `/tmp/ang-local-ai-task3-green`, then:

```bash
rg -n '/Users/|file://|https?://' /tmp/ang-local-ai-task3-green/Logs/Test/*.xcresult 2>/dev/null && exit 1 || true
```

Expected: all ledger tests pass; the scan result exposes categories/counts but no fixture path or raw JSON value.

- [ ] **Step 5: Commit the ledger slice**

```bash
git add "AI Neural Gauge/LocalAIActivity/LocalAIActivityLedgerReader.swift" \
  "AI Neural Gauge/LocalAIActivity/LocalAIActivitySourceController.swift" \
  "AI Neural GaugeTests/LocalAIActivityLedgerReaderTests.swift" \
  "AI Neural GaugeTests/LocalAIActivityCrossAppIntegrationTests.swift" \
  "AI Neural Gauge.xcodeproj/project.pbxproj"
git commit -m "feat: read local AI activity lease ledger"
```

---

### Task 4: Workload Sampling, Provenance, and Active/Recent Mapping

**Files:**
- Create: `AI Neural Gauge/LocalAIActivity/LocalAIActivityPresentation.swift`
- Create: `AI Neural GaugeTests/LocalAIActivityPresentationTests.swift`
- Modify: `AI Neural Gauge/Monitoring/Models.swift:79-163,208-260`
- Modify: `AI Neural Gauge/Workloads/WorkloadActivity.swift:5-91`
- Modify: `AI Neural Gauge/Permissions/SourceAvailability.swift:97-266`
- Modify: `AI Neural Gauge/Monitoring/SnapshotCollector.swift:12-111`
- Modify: `AI Neural GaugeTests/GaugeFormatterTests.swift`
- Modify: `AI Neural GaugeTests/SourceAvailabilityTests.swift`
- Modify: `AI Neural GaugeTests/SnapshotCollectorTests.swift`
- Modify: `AI Neural Gauge.xcodeproj/project.pbxproj`

**Interfaces:**
- Consumes: `LocalAIActivityLedgerReading.scan(now:)` and `LocalAIActivityLedgerSnapshot` from Task 3.
- Produces: `MetricProvenance.appReported` with title `App reported` and accessibility text `Reported by a participating app`.
- Produces: `WorkloadActivity.Kind.localAIActivity`, `WorkloadActivity.sourceID: String?`, and `WorkloadActivity.provenance: MetricProvenance` while preserving existing initializer call sites through defaults.
- Produces: `LocalAIActivityPresentation.activities(from:now:) -> [WorkloadActivity]` and `sourceAvailability(from:) -> SourceAvailability`.
- Produces: `WorkloadSample.localAIActivityState` and `DashboardSnapshot.localAIActivityState`.
- Produces: `SnapshotCollector.init(localAIActivityController:)` so the default production collector and `WorkloadSourceSampler` share the same controller later held by `AppModel`.

- [ ] **Step 1: Write RED mapping and separation tests**

```swift
func testMapsActiveFoundationModelsRecordWithAppReportedProvenance() {
    let activity = LocalAIActivityPresentation.activities(from: .activeFixture, now: now).first
    XCTAssertEqual(activity?.sourceID, canonicalID.uuidString)
    XCTAssertEqual(activity?.kind, .localAIActivity)
    XCTAssertEqual(activity?.title, "Apple Foundation Models · LocalOCR Studio")
    XCTAssertEqual(activity?.detailNote, "Summarizing · On device · Active")
    XCTAssertEqual(activity?.provenance, .appReported)
}

func testRecentFailureUsesPastTenseWithoutErrorContent() {
    let activity = LocalAIActivityPresentation.activities(from: .recentFailureFixture, now: now).first
    XCTAssertEqual(activity?.detailNote, "Summarizing · On device · Ended with a reported failure · Completed 12 minutes ago")
}
```

Add cases for all four runtime families, all roles, all operations/product tasks, concurrent UUIDs remaining distinct, no model identifier exposed in copied diagnostics, `.notConfigured` not becoming `.available`, process classification not creating activity, Ollama/LM Studio remaining `.backendReported`, and Apple service process names producing no Local AI Activity.

- [ ] **Step 2: Run the focused suites and verify RED**

Run:

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
xcodebuild test -project "AI Neural Gauge.xcodeproj" -scheme "AI Neural Gauge" \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ang-local-ai-task4-red \
  -only-testing:'AI Neural GaugeTests/LocalAIActivityPresentationTests' \
  -only-testing:'AI Neural GaugeTests/SourceAvailabilityTests' \
  -only-testing:'AI Neural GaugeTests/SnapshotCollectorTests' \
  -only-testing:'AI Neural GaugeTests/GaugeFormatterTests'
```

Expected: compile failures for `.appReported`, `.localAIActivity`, and `localAIActivityState`.

- [ ] **Step 3: Add explicit provenance and collision-free workload identity**

```swift
public let sourceID: String?
public let provenance: MetricProvenance
public var id: String { sourceID ?? "\(kind.rawValue):\(title)" }

public init(..., sourceID: String? = nil, provenance: MetricProvenance? = nil) {
    self.sourceID = sourceID
    self.provenance = provenance ?? kind.provenance
}
```

Add `.appReported` wording to `MetricProvenance`; add `.localAIActivity` and return `.appReported` for it. Preserve every existing backend/session/browser provenance test.

- [ ] **Step 4: Add an injected ledger closure to `WorkloadSourceSampler`**

```swift
private let localAIActivitySample: @Sendable (Date) async -> LocalAIActivityLedgerSnapshot

public init(
    ...,
    localAIActivitySample: @escaping @Sendable (Date) async -> LocalAIActivityLedgerSnapshot = { _ in .notConfigured }
)
```

Ask the shared `LocalAIActivitySourceController` for a sample on every normal workload sample because it is local bounded filesystem state, append mapped activities independently of `refreshLocalModels`, publish source key `localAIActivity`, and carry the safe state into `WorkloadSample`. The controller must return `.disabled` without touching the filesystem when the user preference is off. Do not alter the 15-second Ollama/LM Studio polling limit.

Change `SnapshotCollector`'s production initializer to accept a controller, construct `WorkloadSourceSampler(localAIActivitySample: { now in await controller.sample(now: now) })`, and retain the existing fully injected test initializer. A no-argument initializer uses a controller with no reader and therefore reports `.notConfigured`, preserving deterministic behavior before the production configuration gate.

- [ ] **Step 5: Carry state through `SnapshotCollector` without changing resource totals**

Set `DashboardSnapshot.localAIActivityState` and append activities, but leave `summary`, `aiCPUPercent`, `aiMemoryBytes`, `hasActiveLocalModel`, and backend states derived exactly as before. Add an assertion that an app-reported active lease with no process sample produces activity but zero fabricated CPU/memory.

- [ ] **Step 6: Run Task 4 suites GREEN**

Rerun Task 4 with `/tmp/ang-local-ai-task4-green`.

Expected: all four suites pass; backend and process evidence remain independent.

- [ ] **Step 7: Commit the workload integration slice**

```bash
git add "AI Neural Gauge/LocalAIActivity/LocalAIActivityPresentation.swift" \
  "AI Neural Gauge/Monitoring/Models.swift" "AI Neural Gauge/Workloads/WorkloadActivity.swift" \
  "AI Neural Gauge/Permissions/SourceAvailability.swift" "AI Neural Gauge/Monitoring/SnapshotCollector.swift" \
  "AI Neural GaugeTests/LocalAIActivityPresentationTests.swift" \
  "AI Neural GaugeTests/GaugeFormatterTests.swift" "AI Neural GaugeTests/SourceAvailabilityTests.swift" \
  "AI Neural GaugeTests/SnapshotCollectorTests.swift" "AI Neural Gauge.xcodeproj/project.pbxproj"
git commit -m "feat: surface app-reported local AI activity"
```

---

### Task 5: Optional No-Payload Wake Hint and Bounded Rescan

**Files:**
- Create: `AI Neural Gauge/LocalAIActivity/LocalAIActivityWakeObserver.swift`
- Create: `AI Neural GaugeTests/LocalAIActivityWakeObserverTests.swift`
- Modify: `AI Neural Gauge/Monitoring/MonitoringService.swift:21-186`
- Modify: `AI Neural Gauge/App/AINeuralGaugeApp.swift:8-83`
- Modify: `AI Neural Gauge/App/AppModel.swift:23-45`
- Modify: `AI Neural GaugeTests/MonitoringServiceTests.swift`
- Modify: `AI Neural Gauge.xcodeproj/project.pbxproj`

**Interfaces:**
- Consumes: optional configured `Notification.Name`; no production default name exists before the App Group gate.
- Consumes: one shared `LocalAIActivitySourceController` injected into `SnapshotCollector`, `AppModel`, and the wake callback.
- Produces: `LocalAIActivityWakeObserving.start(onWake:)`, `stop()`, and `LocalAIActivityWakeObserver` backed by injected `DistributedNotificationCenter` abstraction.
- Produces: `MonitoringService.localAIActivityWakeHintReceived() async`, which uses the existing forced-refresh coalescing and a one-second minimum wake-rescan interval.
- Produces: stored `AppModel.localAIActivityController: LocalAIActivitySourceController` injected through the initializer.

- [ ] **Step 1: Write RED tests proving notification payloads are ignored and cannot create state**

```swift
func testWakeRequestsOneBoundedRescanAndNeverCarriesActivity() async {
    let center = TestWakeNotificationCenter()
    let observer = LocalAIActivityWakeObserver(center: center, name: .init("test.local-ai-activity.rescan"))
    let calls = LockedCounter()
    observer.start { calls.increment() }
    center.post(userInfo: ["activity": "forged"])
    center.post(userInfo: nil)
    XCTAssertEqual(calls.value, 1)
}
```

Add tests for missed notification followed by normal scan, duplicate notifications inside one second, notification with no valid ledger record, observer stop/removal, disabled observer when no name is configured, and wake arriving during an in-flight monitoring refresh.

- [ ] **Step 2: Run wake and monitoring suites RED**

Run:

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
xcodebuild test -project "AI Neural Gauge.xcodeproj" -scheme "AI Neural Gauge" \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ang-local-ai-task5-red \
  -only-testing:'AI Neural GaugeTests/LocalAIActivityWakeObserverTests' \
  -only-testing:'AI Neural GaugeTests/MonitoringServiceTests'
```

Expected: compile failure because the wake observer and service entry point do not exist.

- [ ] **Step 3: Implement a payload-blind observer**

```swift
protocol LocalAIActivityWakeObserving: AnyObject {
    func start(onWake: @escaping @Sendable () -> Void)
    func stop()
}

final class LocalAIActivityWakeObserver: LocalAIActivityWakeObserving {
    init(center: LocalAIActivityNotificationCenter, name: Notification.Name?)
}
```

Register only when `name` is non-nil. The callback must not inspect `object` or `userInfo`; debounce on a serial lock/queue and invoke only a rescan closure. In `AINeuralGaugeApp`, retain the observer for app lifetime and configure it only from injected build/runtime configuration that is absent until the production identifier gate.

In `AINeuralGaugeApp.init`, construct `AppSettings` first, read `LocalAIActivityConfiguration` from the bundle, build `ConfiguredLocalAIActivityContainer` only when an identifier is present, then create one `LocalAIActivitySourceController(reader:enabled:)`. Pass that same actor to `SnapshotCollector(localAIActivityController:)` and `AppModel(localAIActivityController:)`. Start the wake observer only when both the configuration name is present and `settings.localAIActivityEnabled` is true; settings changes stop or restart observation without changing the identifier.

- [ ] **Step 4: Route wake scans through existing refresh coalescing**

```swift
public func localAIActivityWakeHintReceived() async {
    await refresh(rescheduleAfterward: !isPaused, forceWorkloads: true)
}
```

Keep pause semantics: a wake may refresh the ledger once while paused but must not resume scheduled monitoring. Verify an in-flight non-forced refresh queues at most one forced follow-up through `forcedRefreshPending`.

- [ ] **Step 5: Run Task 5 suites GREEN and commit**

Rerun Task 5 with `/tmp/ang-local-ai-task5-green`.

Expected: all wake and coalescing tests pass; forged payload data never reaches a snapshot.

```bash
git add "AI Neural Gauge/LocalAIActivity/LocalAIActivityWakeObserver.swift" \
  "AI Neural Gauge/Monitoring/MonitoringService.swift" "AI Neural Gauge/App/AINeuralGaugeApp.swift" \
  "AI Neural Gauge/App/AppModel.swift" \
  "AI Neural GaugeTests/LocalAIActivityWakeObserverTests.swift" \
  "AI Neural GaugeTests/MonitoringServiceTests.swift" "AI Neural Gauge.xcodeproj/project.pbxproj"
git commit -m "feat: rescan ledger from optional wake hints"
```

---

### Task 6: Truthful UI, Diagnostics, and Privacy Disclosure

**Files:**
- Modify: `AI Neural Gauge/MenuBar/CompactStatusView.swift:3-178`
- Modify: `AI Neural Gauge/Dashboard/AdvancedDiagnosticsView.swift`
- Modify: `AI Neural Gauge/Support/DiagnosticsReport.swift:60-138`
- Modify: `AI Neural Gauge/App/AppModel.swift:21-241`
- Modify: `AI Neural Gauge/Settings/AppSettings.swift:37-124`
- Modify: `AI Neural Gauge/Settings/MonitoringSettingsView.swift:14-50`
- Modify: `AI Neural GaugeTests/AppSettingsTests.swift`
- Modify: `AI Neural GaugeTests/DiagnosticsReportTests.swift`
- Modify: `AI Neural GaugeUITests/AINeuralGaugeUITests.swift`
- Modify: `README.md`
- Modify: `PRIVACY.md`

**Interfaces:**
- Consumes: `DashboardSnapshot.activities`, `DashboardSnapshot.localAIActivityState`, and `MetricProvenance.appReported` from Task 4.
- Produces: active/recent UI rows with identifiers `menu.localAIActivity`, `dashboard.localAIActivity`, and `diagnostics.localAIActivitySource`.
- Produces: `DiagnosticsLocalAIActivityState` containing only state plus active/recent/rejected counts.
- Produces: `AppSettings.localAIActivityEnabled: Bool`, `AppModel.setLocalAIActivityEnabled(_:) async`, and `AppModel.clearRecentLocalAIActivity() async -> LocalAIActivityClearResult`, both delegating to the shared `LocalAIActivitySourceController`.

- [ ] **Step 1: Add RED diagnostics allowlist and UI fixture assertions**

```swift
func testDiagnosticsIncludeOnlySafeLocalAIActivityAggregates() {
    let report = DiagnosticsReport.render(context: .fixtureWithLocalAIActivity)
    XCTAssertTrue(report.contains("Local AI Activity: available; active 1; recent 2; rejected 1"))
    XCTAssertFalse(report.contains("SystemLanguageModel.default"))
    XCTAssertFalse(report.contains("11111111-1111"))
    XCTAssertFalse(report.contains("com.rayconsulting.localocr"))
}
```

Add an XCUI fixture with one active and one recent record and assert exact accessible text: `Apple Foundation Models, LocalOCR Studio, Summarizing, On device, Active, App reported` and `Apple Foundation Models, LocalOCR MCP, Extracting, On device, Completed 12 minutes ago, App reported`. Add empty-state fixtures for `Activity source not configured`, `Activity sharing unavailable`, `Activity sharing disabled`, and `No recent app report`. Assert the screen still contains `Neural Engine utilization is unavailable`.

Add `AppSettingsTests` proving the user preference defaults to enabled, persists an explicit disable, and still leaves an absent configured source as `.notConfigured` rather than idle. Add a clear-recent test proving the action removes validated recent records, preserves active records, and reports only aggregate removed/failed counts.

- [ ] **Step 2: Run diagnostics and UI tests RED**

Run:

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
xcodebuild test -project "AI Neural Gauge.xcodeproj" -scheme "AI Neural Gauge" \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ang-local-ai-task6-red \
  -only-testing:'AI Neural GaugeTests/DiagnosticsReportTests' \
  -only-testing:'AI Neural GaugeUITests/AINeuralGaugeUITests/testLocalAIActivityProvenanceAndEmptyStates'
```

Expected: unit compile/assertion failure for the missing diagnostics state and UI failure because the Local AI Activity rows do not exist.

- [ ] **Step 3: Add distinct app-reported presentation without replacing backend/process rows**

```swift
private var appReportedActivities: [WorkloadActivity] {
    snapshot.activities.filter { $0.provenance == .appReported }
}
```

Render one bounded summary in the compact menu and all active plus the five most recent records in Advanced Diagnostics. Use active present tense and recent past tense from `LocalAIActivityPresentation`; display no CPU, RAM, tokens, prompt, response, runtime identifier, or ANE percentage on these rows. Keep Ollama/LM Studio in their existing `Backend reported` row and process resource totals in their existing sections.

- [ ] **Step 4: Extend copied diagnostics with aggregate state only**

```swift
enum DiagnosticsLocalAIActivityState: Equatable, Sendable {
    case notConfigured
    case disabled
    case unavailable
    case available(active: Int, recent: Int, rejected: Int)
}
```

Render exactly one line from that enum. Do not pass records into `DiagnosticsContext`.

- [ ] **Step 5: Add user controls without weakening fail-closed configuration**

Add a `Participating app activity` section to `MonitoringSettingsView` with a toggle bound to `localAIActivityEnabled`, a `Clear Recent Activity` button enabled only when the configured reader reports recent records, and disclosure that disabling the feature stops reads but does not prove model inactivity. The toggle gates scans and wake observation; it does not change the production App Group identifier. The clear button calls `clearRecent(now:)`, refreshes the snapshot, and displays only `Cleared N recent activity records` or `Some recent activity could not be cleared`.

- [ ] **Step 6: Update product documentation with exact visibility and retention language**

Add these statements to both README/help-facing limitations and `PRIVACY.md`:

- `Participating apps can report content-free on-device model activity through a shared local ledger.`
- `Apps that do not participate are invisible to this feature.`
- `AI Neural Gauge does not measure per-app Neural Engine utilization.`
- `Active records expire with a 45-second lease; recent completion records expire within 24 hours and can be cleared.`
- `The ledger contains no prompts, responses, filenames, paths, document content, extracted values, or error messages and is not synchronized through iCloud.`
- `On iOS and iPadOS, participating-app records can be read only while AI Neural Gauge is in the foreground or during system-granted background execution; delivery is not immediate, continuous, or complete while the app is suspended.`

- [ ] **Step 7: Run Task 6 GREEN and commit**

Rerun Task 6 with `/tmp/ang-local-ai-task6-green`.

Expected: unit and UI fixture tests pass with exact provenance and truthful empty states.

```bash
git add "AI Neural Gauge/MenuBar/CompactStatusView.swift" \
  "AI Neural Gauge/Dashboard/AdvancedDiagnosticsView.swift" \
  "AI Neural Gauge/Support/DiagnosticsReport.swift" \
  "AI Neural Gauge/App/AppModel.swift" \
  "AI Neural Gauge/Settings/AppSettings.swift" "AI Neural Gauge/Settings/MonitoringSettingsView.swift" \
  "AI Neural GaugeTests/AppSettingsTests.swift" \
  "AI Neural GaugeTests/DiagnosticsReportTests.swift" \
  "AI Neural GaugeUITests/AINeuralGaugeUITests.swift" README.md PRIVACY.md
git commit -m "feat: present truthful local AI activity"
```

---

### Task 7: Cross-Repository Contract and Full Regression Gate

**Files:**
- Verify: `AI Neural GaugeTests/LocalAIActivityCrossAppIntegrationTests.swift`
- Verify: `AI Neural GaugeTests/Fixtures/LocalAIActivity/v1/localocr-foundation-models-active.json`
- Compare: `/Users/scott/Developer/localocr-worktrees/apple-foundation-activity-signal/tests/LocalOCRIntelligenceTests/Fixtures/LocalAIActivity/v1/localocr-foundation-models-active.json`

**Interfaces:**
- Consumes: LocalOCR producer's canonical v1 fixture and AI Neural Gauge's mirrored fixture.
- Produces: the exact handshake `byte-for-byte fixture equality + LocalOCR encoder equality + AI Neural Gauge strict decoder acceptance`.
- Produces: coordinated injected-ledger acceptance using `LOCAL_AI_ACTIVITY_ACCEPTANCE_CONTAINER`, `LOCAL_AI_ACTIVITY_ACCEPTANCE_EXPECTATION`, and `LOCAL_AI_ACTIVITY_ACCEPTANCE_NOW`, with no production entitlement or distribution mutation.

- [ ] **Step 1: Verify the golden fixtures are byte-for-byte identical**

Run:

```bash
cmp \
  "AI Neural GaugeTests/Fixtures/LocalAIActivity/v1/localocr-foundation-models-active.json" \
  "/Users/scott/Developer/localocr-worktrees/apple-foundation-activity-signal/tests/LocalOCRIntelligenceTests/Fixtures/LocalAIActivity/v1/localocr-foundation-models-active.json"
```

Expected: exit 0 and no output. A difference blocks integration; do not normalize or regenerate either fixture from the reader repository.

- [ ] **Step 2: Run the strict reader/privacy suites**

Run:

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
xcodebuild test -project "AI Neural Gauge.xcodeproj" -scheme "AI Neural Gauge" \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ang-local-ai-contract-gate \
  -only-testing:'AI Neural GaugeTests/LocalAIActivityContractTests' \
  -only-testing:'AI Neural GaugeTests/LocalAIActivityLedgerReaderTests' \
  -only-testing:'AI Neural GaugeTests/LocalAIActivityPresentationTests' \
  -only-testing:'AI Neural GaugeTests/LocalAIActivityWakeObserverTests' \
  -only-testing:'AI Neural GaugeTests/LocalAIActivityCrossAppIntegrationTests' \
  -only-testing:'AI Neural GaugeTests/AIProcessClassifierTests' \
  -only-testing:'AI Neural GaugeTests/DiagnosticsReportTests'
```

Expected: all selected tests pass with zero failures.

- [ ] **Step 3: Run the complete AI Neural Gauge unit and UI scheme**

Run:

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
xcodebuild test -project "AI Neural Gauge.xcodeproj" -scheme "AI Neural Gauge" \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ang-local-ai-full-green
```

Expected: `** TEST SUCCEEDED **` for all unit and UI targets; existing Ollama, LM Studio, notification, menu-bar, dashboard, privacy, and accessibility tests remain green.

- [ ] **Step 4: Run source scans for prohibited heuristics, identifiers, and content fields**

Run:

```bash
if rg -n 'aned|modelmanagerd|modelcatalogd|GenerativeExperiencesSafetyInferenceProvider|group\.[A-Za-z0-9.-]+\.local-ai-activity' \
  'AI Neural Gauge' README.md PRIVACY.md; then exit 1; fi
if rg -n '"(prompt|response|filename|document_text|extracted_value|error_message)"' \
  'AI Neural Gauge/LocalAIActivity'; then exit 1; fi
```

Expected: both scans exit 0 with no matches. The approved spec may name prohibited daemons; production source may not.

- [ ] **Step 5: Execute the coordinated injected-container acceptance sequence**

Run the producer-owned verifier, which creates one temporary directory, exports the three exact acceptance variables, asks phase-specific LocalOCR integration tests to write active/success/cancelled/failure/expired states into that directory, and invokes `LocalAIActivityCrossAppIntegrationTests` after each phase:

```bash
cd /Users/scott/Developer/localocr-worktrees/apple-foundation-activity-signal
ANG_WORKTREE=/Users/scott/Developer/ai-neural-gauge/.worktrees/apple-foundation-monitoring \
  scripts/verify-local-ai-activity-interoperability.sh
```

Expected: byte-for-byte fixture comparison passes; Studio, MCP, CLI, success, failure, cancellation, concurrency, crash-expiry, and recent-retention states are accepted by the reader without a real App Group, production entitlement, model invocation, or document.

- [ ] **Step 6: Record the final implementation verification commit**

If Steps 1-5 require no corrections, do not create an empty commit. Run `git status --short` and expect no uncommitted implementation changes. If a verified defect was corrected, return to the task that owns that file, repeat its exact focused GREEN command and exact `git add` command, and use that task's commit message; never stage unrelated worktree changes.

---

## Separate Authorization Gates After Implementation

These gates are deliberately not checkbox implementation tasks because each requires Scott's fresh approval and evidence from the completed code:

1. **Durable identity gate:** approve the legal owner, reverse-domain namespace, exact `group.<durable-reverse-domain>.local-ai-activity` identifier, and migration record.
2. **Apple registration gate:** register that exact App Group in the approved Apple Developer team; do not register a test guess or Team-ID-only group.
3. **Entitlement gate:** apply and verify the exact entitlement independently on AI Neural Gauge and every participating LocalOCR app/helper, with failure remaining closed.
4. **Signing gate:** create signed development/distribution probes and inspect every code object's entitlements, profiles, designated requirements, and Hardened Runtime.
5. **Distribution acceptance gate:** separately authorize notarization for macOS and TestFlight/device provisioning for future iOS/iPadOS; validate extracted artifacts and another Mac/device.
6. **Installation gate:** separately approve replacing an installed copy on each Mac or device.
7. **Integration gate:** separately approve merging each feature branch after both repositories are green and the fixture handshake passes.
8. **Publication gate:** separately approve release notes, GitHub publication, tester announcement, App Store submission, or any public release.

No gate inherits authorization from the gate before it.
