# Safe Polling and App Sandbox Spike Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Eliminate noisy local-model polling and produce an evidence-based compatibility report for every collector running in an App Sandbox build.

**Architecture:** Keep the direct app’s system-monitoring scheduler unchanged at five seconds on AC and fifteen seconds on battery, but move Ollama and LM Studio behind an independently cached fifteen-second workload schedule. Add a separate sandboxed probe target that runs the same collectors once, records supported/restricted states without fabricated data, and writes a deterministic report inside its sandbox container.

**Tech Stack:** Swift 6, SwiftUI, XCTest, Xcode 27 beta 4, macOS 13+, App Sandbox entitlements, URLSession, security-scoped file access.

## Global Constraints

- System metrics never sample more frequently than every five seconds.
- Ollama and LM Studio never poll more frequently than every fifteen seconds.
- Manual refresh refreshes all available sources but coalesces concurrent requests.
- The Mac App Store probe uses App Sandbox and requests no root privileges.
- No StoreKit, direct-license, analytics, or production feature gating is added in this plan.
- Existing direct-distribution behavior remains available while sandbox compatibility is measured.
- Tests use injected clients and clocks; they never require a running Ollama or LM Studio server.
- Set `XCODE_BETA_PATH` to the required Xcode beta app and use `DEVELOPER_DIR="$XCODE_BETA_PATH/Contents/Developer"` for all `xcodebuild` verification.

---

### Task 1: Remove the two-second system sampling option

**Files:**
- Modify: `AI Neural Gauge/Settings/AppSettings.swift`
- Modify: `AI Neural Gauge/Settings/SettingsView.swift`
- Modify: `AI Neural GaugeTests/AppSettingsTests.swift`

**Interfaces:**
- Consumes: existing `AppSettings.acRefreshSeconds`.
- Produces: AC intervals restricted to `5`, `15`, or `30`; previously stored `2` migrates to `5`.

- [ ] **Step 1: Add a failing migration test**

Add to `AppSettingsTests`:

```swift
@MainActor
func testLegacyTwoSecondACIntervalMigratesToFiveSeconds() {
    let store = MemorySettingsStore(values: ["acRefreshSeconds": 2])
    let settings = AppSettings(store: store)

    XCTAssertEqual(settings.acRefreshSeconds, 5)
}
```

- [ ] **Step 2: Run the focused test and verify failure**

Run:

```bash
DEVELOPER_DIR="$XCODE_BETA_PATH/Contents/Developer" \
xcodebuild test \
  -project "AI Neural Gauge.xcodeproj" \
  -scheme "AI Neural Gauge" \
  -destination "platform=macOS,arch=arm64" \
  -derivedDataPath /tmp/ai-neural-gauge-polling \
  -only-testing:"AI Neural GaugeTests/AppSettingsTests/testLegacyTwoSecondACIntervalMigratesToFiveSeconds"
```

Expected: FAIL because `2` is currently accepted.

- [ ] **Step 3: Restrict settings and update the picker**

Change the allowed AC values in `AppSettings.init`:

```swift
acRefreshSeconds = Self.interval(
    from: store.object(forKey: Keys.acRefreshSeconds),
    allowed: [5, 15, 30],
    defaultValue: 5
)
```

Replace the AC picker options with:

```swift
Text("5 seconds").tag(5)
Text("15 seconds").tag(15)
Text("30 seconds").tag(30)
```

- [ ] **Step 4: Run settings tests**

Run:

```bash
DEVELOPER_DIR="$XCODE_BETA_PATH/Contents/Developer" \
xcodebuild test \
  -project "AI Neural Gauge.xcodeproj" \
  -scheme "AI Neural Gauge" \
  -destination "platform=macOS,arch=arm64" \
  -derivedDataPath /tmp/ai-neural-gauge-polling \
  -only-testing:"AI Neural GaugeTests/AppSettingsTests"
```

Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add \
  "AI Neural Gauge/Settings/AppSettings.swift" \
  "AI Neural Gauge/Settings/SettingsView.swift" \
  "AI Neural GaugeTests/AppSettingsTests.swift"
git commit -m "fix: remove two-second monitoring interval"
```

---

### Task 2: Separate local-model polling from dashboard refresh

**Files:**
- Modify: `AI Neural Gauge/Permissions/SourceAvailability.swift`
- Modify: `AI Neural GaugeTests/SourceAvailabilityTests.swift`

**Interfaces:**
- Produces:

```swift
public protocol LocalModelSampling: Sendable {
    func sample() -> [WorkloadActivity]
}

public actor WorkloadSourceSampler {
    public init(
        browser: BrowserActivityScanner = BrowserActivityScanner(),
        ollamaSample: @escaping @Sendable () -> [WorkloadActivity],
        lmStudioSample: @escaping @Sendable () -> [WorkloadActivity],
        localModelInterval: TimeInterval = 15
    )
    public func sample(now: Date = .now, forceLocalModels: Bool = false) async -> WorkloadSample
}
```

- Local-model results are cached for at least 15 seconds.
- Session and browser sources may refresh with each five-second dashboard refresh.

- [ ] **Step 1: Add failing invocation-count tests**

Add an actor-backed counter fixture and these tests:

```swift
private final class InvocationCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0

    func incrementSynchronously() {
        lock.lock()
        count += 1
        lock.unlock()
    }

    func valueSynchronously() -> Int {
        lock.lock()
        defer { lock.unlock() }
        return count
    }
}

func testLocalModelSourcesPollAtMostOncePerFifteenSeconds() async {
    let counter = InvocationCounter()
    let sampler = WorkloadSourceSampler(
        browser: BrowserActivityScanner(commandRunner: { _ in "[]" }),
        ollamaSample: {
            counter.incrementSynchronously()
            return []
        },
        lmStudioSample: { [] },
        localModelInterval: 15
    )

    _ = await sampler.sample(now: Date(timeIntervalSince1970: 0))
    _ = await sampler.sample(now: Date(timeIntervalSince1970: 5))
    _ = await sampler.sample(now: Date(timeIntervalSince1970: 10))
    _ = await sampler.sample(now: Date(timeIntervalSince1970: 15))

    XCTAssertEqual(counter.valueSynchronously(), 2)
}

func testForcedLocalModelRefreshBypassesElapsedInterval() async {
    let counter = InvocationCounter()
    let sampler = WorkloadSourceSampler(
        browser: BrowserActivityScanner(commandRunner: { _ in "[]" }),
        ollamaSample: {
            counter.incrementSynchronously()
            return []
        },
        lmStudioSample: { [] }
    )

    _ = await sampler.sample(now: Date(timeIntervalSince1970: 0))
    _ = await sampler.sample(
        now: Date(timeIntervalSince1970: 5),
        forceLocalModels: true
    )

    XCTAssertEqual(counter.valueSynchronously(), 2)
}
```

The fixture must use `NSLock`, not an unawaited actor call, because the injected sampling closure is synchronous.

- [ ] **Step 2: Run the focused tests and verify compile failure**

Run:

```bash
DEVELOPER_DIR="$XCODE_BETA_PATH/Contents/Developer" \
xcodebuild test \
  -project "AI Neural Gauge.xcodeproj" \
  -scheme "AI Neural Gauge" \
  -destination "platform=macOS,arch=arm64" \
  -derivedDataPath /tmp/ai-neural-gauge-polling \
  -only-testing:"AI Neural GaugeTests/SourceAvailabilityTests"
```

Expected: FAIL because the injected clients and forced-refresh parameter do not exist.

- [ ] **Step 3: Implement independent caches**

Replace the single combined five-second cache with:

```swift
private var lastLocalModelSampleAt = Date.distantPast
private var cachedLocalModels: [WorkloadActivity] = []
private let localModelInterval: TimeInterval
private let ollamaSample: @Sendable () -> [WorkloadActivity]
private let lmStudioSample: @Sendable () -> [WorkloadActivity]
```

Inside `sample`, calculate:

```swift
let shouldPollLocalModels =
    forceLocalModels ||
    now.timeIntervalSince(lastLocalModelSampleAt) >= localModelInterval

if shouldPollLocalModels {
    let ollamaSample = self.ollamaSample
    let lmStudioSample = self.lmStudioSample
    cachedLocalModels = await Self.offMain {
        ollamaSample() + lmStudioSample()
    }
    lastLocalModelSampleAt = now
}
```

Always combine the current session/browser results with `cachedLocalModels`. Clamp `localModelInterval` with `max(15, localModelInterval)`.

- [ ] **Step 4: Run workload-source tests**

Use the Task 2 test command. Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add \
  "AI Neural Gauge/Permissions/SourceAvailability.swift" \
  "AI Neural GaugeTests/SourceAvailabilityTests.swift"
git commit -m "fix: cap local model polling at fifteen seconds"
```

---

### Task 3: Coalesce concurrent manual workload refreshes

**Files:**
- Modify: `AI Neural Gauge/Permissions/SourceAvailability.swift`
- Modify: `AI Neural Gauge/Monitoring/SnapshotCollector.swift`
- Modify: `AI Neural Gauge/Monitoring/MonitoringService.swift`
- Modify: `AI Neural GaugeTests/SourceAvailabilityTests.swift`
- Modify: `AI Neural GaugeTests/MonitoringServiceTests.swift`

**Interfaces:**
- Produces:

```swift
public protocol SnapshotCollecting: Sendable {
    func collect(forceWorkloads: Bool) async -> DashboardSnapshot
}
```

- Scheduled refresh calls `collect(forceWorkloads: false)`.
- User-triggered refresh calls `collect(forceWorkloads: true)`.
- Concurrent callers share one in-flight local-model `Task`.

- [ ] **Step 1: Add a failing concurrency test**

Add:

```swift
func testConcurrentForcedRefreshesShareOneLocalModelRequest() async {
    let counter = InvocationCounter()
    let gate = DispatchSemaphore(value: 0)
    let sampler = WorkloadSourceSampler(
        browser: BrowserActivityScanner(commandRunner: { _ in "[]" }),
        ollamaSample: {
            counter.incrementSynchronously()
            gate.wait()
            return []
        },
        lmStudioSample: { [] }
    )

    async let first = sampler.sample(now: .now, forceLocalModels: true)
    async let second = sampler.sample(now: .now, forceLocalModels: true)
    while counter.valueSynchronously() < 1 { await Task.yield() }
    gate.signal()
    _ = await (first, second)

    XCTAssertEqual(counter.valueSynchronously(), 1)
}
```

- [ ] **Step 2: Verify the test fails**

Run the Task 2 focused test command. Expected: FAIL with two invocations.

- [ ] **Step 3: Add one in-flight local-model task**

Add:

```swift
private var localModelTask: Task<[WorkloadActivity], Never>?
```

When polling is required, reuse `localModelTask` if present. Otherwise create it, await its value, update the cache and timestamp, then set it to `nil`.

Thread `forceWorkloads` from `MonitoringService.refreshNow()` through `SnapshotCollector.collect(forceWorkloads:)` into `WorkloadSourceSampler.sample(forceLocalModels:)`. Preserve the existing `refreshTask` coalescing for whole snapshots.

- [ ] **Step 4: Update collector fixtures and run monitoring tests**

Update every `SnapshotCollecting` fixture to accept `forceWorkloads`, ignoring it when irrelevant.

Run:

```bash
DEVELOPER_DIR="$XCODE_BETA_PATH/Contents/Developer" \
xcodebuild test \
  -project "AI Neural Gauge.xcodeproj" \
  -scheme "AI Neural Gauge" \
  -destination "platform=macOS,arch=arm64" \
  -derivedDataPath /tmp/ai-neural-gauge-polling \
  -only-testing:"AI Neural GaugeTests/SourceAvailabilityTests" \
  -only-testing:"AI Neural GaugeTests/MonitoringServiceTests" \
  -only-testing:"AI Neural GaugeTests/SnapshotCollectorTests"
```

Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add \
  "AI Neural Gauge/Permissions/SourceAvailability.swift" \
  "AI Neural Gauge/Monitoring/SnapshotCollector.swift" \
  "AI Neural Gauge/Monitoring/MonitoringService.swift" \
  "AI Neural GaugeTests/SourceAvailabilityTests.swift" \
  "AI Neural GaugeTests/MonitoringServiceTests.swift" \
  "AI Neural GaugeTests/SnapshotCollectorTests.swift"
git commit -m "feat: coalesce manual workload refreshes"
```

---

### Task 4: Add the App Sandbox probe target

**Files:**
- Create: `AI Neural Gauge/Permissions/SandboxProbeModels.swift`
- Create: `AI Neural Gauge Sandbox Probe/AppSandboxProbeApp.swift`
- Create: `AI Neural Gauge Sandbox Probe/SandboxProbeRunner.swift`
- Create: `AI Neural Gauge Sandbox Probe/Resources/Info.plist`
- Create: `AI Neural Gauge Sandbox Probe/Resources/AI-Neural-Gauge-Sandbox.entitlements`
- Create: `AI Neural GaugeTests/SandboxProbeRunnerTests.swift`
- Modify: `AI Neural Gauge.xcodeproj/project.pbxproj`
- Create: `AI Neural Gauge.xcodeproj/xcshareddata/xcschemes/AI Neural Gauge Sandbox Probe.xcscheme`

**Interfaces:**
- Produces:

```swift
public enum ProbeStatus: String, Codable, Sendable {
    case supported
    case permissionRequired
    case restricted
    case unavailable
}

public struct CollectorProbeResult: Codable, Equatable, Sendable {
    public let collector: String
    public let status: ProbeStatus
    public let detail: String
}

public struct SandboxProbeReport: Codable, Equatable, Sendable {
    public let generatedAt: Date
    public let results: [CollectorProbeResult]
}
```

- Product bundle identifier: `com.scottray.ai-neural-gauge.sandbox-probe`.
- The probe target is not a shipping App Store product.

- [ ] **Step 1: Add report-classification tests**

Test exact mappings:

```swift
func testPermissionDeniedMapsToPermissionRequired() {
    XCTAssertEqual(
        SandboxProbeClassification.status(for: .permissionDenied(message: "denied")),
        .permissionRequired
    )
}

func testFailedSourceMapsToRestricted() {
    XCTAssertEqual(
        SandboxProbeClassification.status(for: .failed(message: "Operation not permitted")),
        .restricted
    )
}
```

- [ ] **Step 2: Run the new test and verify it fails to compile**

Run:

```bash
DEVELOPER_DIR="$XCODE_BETA_PATH/Contents/Developer" \
xcodebuild test \
  -project "AI Neural Gauge.xcodeproj" \
  -scheme "AI Neural Gauge" \
  -destination "platform=macOS,arch=arm64" \
  -derivedDataPath /tmp/ai-neural-gauge-sandbox \
  -only-testing:"AI Neural GaugeTests/SandboxProbeRunnerTests"
```

Expected: FAIL because the probe types do not exist.

- [ ] **Step 3: Implement deterministic report generation**

Put `ProbeStatus`, `CollectorProbeResult`, `SandboxProbeReport`, and the pure
`SandboxProbeClassification.status(for:)` mapping in
`AI Neural Gauge/Permissions/SandboxProbeModels.swift`, and add that shared
file to both the main app and probe targets. `SandboxProbeRunner.run()` must
sample each collector once and emit results for:

```swift
[
    "process-list",
    "system-cpu",
    "per-core-cpu",
    "memory-pressure",
    "swap",
    "gpu",
    "power",
    "thermal",
    "ollama",
    "lm-studio",
    "claude-code-sessions",
    "codex-sessions",
    "browser-automation",
    "notifications",
    "launch-at-login"
]
```

Write JSON using:

```swift
let directory = try FileManager.default.url(
    for: .applicationSupportDirectory,
    in: .userDomainMask,
    appropriateFor: nil,
    create: true
)
let output = directory.appendingPathComponent("sandbox-probe.json")
try JSONEncoder.probeEncoder.encode(report).write(
    to: output,
    options: .atomic
)
```

The probe app shows the report in a selectable SwiftUI list and includes “Run Again” and “Reveal Report Location” controls.

- [ ] **Step 4: Configure the sandbox target**

The entitlements file contains:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>com.apple.security.app-sandbox</key>
    <true/>
    <key>com.apple.security.network.client</key>
    <true/>
    <key>com.apple.security.files.user-selected.read-only</key>
    <true/>
</dict>
</plist>
```

Add the target, product, source/resource build phases, Debug/Release configurations, and shared scheme. Set:

```text
CODE_SIGN_ENTITLEMENTS = AI Neural Gauge Sandbox Probe/Resources/AI-Neural-Gauge-Sandbox.entitlements
ENABLE_HARDENED_RUNTIME = YES
GENERATE_INFOPLIST_FILE = NO
INFOPLIST_FILE = AI Neural Gauge Sandbox Probe/Resources/Info.plist
PRODUCT_BUNDLE_IDENTIFIER = com.scottray.ai-neural-gauge.sandbox-probe
SWIFT_STRICT_CONCURRENCY = complete
```

- [ ] **Step 5: Build and verify the sandbox entitlement**

Run:

```bash
DEVELOPER_DIR="$XCODE_BETA_PATH/Contents/Developer" \
xcodebuild build \
  -project "AI Neural Gauge.xcodeproj" \
  -scheme "AI Neural Gauge Sandbox Probe" \
  -configuration Debug \
  -destination "platform=macOS,arch=arm64" \
  -derivedDataPath /tmp/ai-neural-gauge-sandbox

codesign -d --entitlements - \
  "/tmp/ai-neural-gauge-sandbox/Build/Products/Debug/AI Neural Gauge Sandbox Probe.app"
```

Expected: build succeeds and output contains `com.apple.security.app-sandbox = true`.

- [ ] **Step 6: Commit**

```bash
git add \
  "AI Neural Gauge/Permissions/SandboxProbeModels.swift" \
  "AI Neural Gauge Sandbox Probe" \
  "AI Neural GaugeTests/SandboxProbeRunnerTests.swift" \
  "AI Neural Gauge.xcodeproj/project.pbxproj" \
  "AI Neural Gauge.xcodeproj/xcshareddata/xcschemes/AI Neural Gauge Sandbox Probe.xcscheme"
git commit -m "feat: add App Sandbox collector probe"
```

---

### Task 5: Run the sandbox probe and record the feature matrix

**Files:**
- Create: `docs/app-store-sandbox-compatibility.md`
- Modify: `PRIVACY.md`
- Modify: `README.md`

**Interfaces:**
- Consumes: `SandboxProbeReport`.
- Produces: a dated evidence table with one row for every collector.

- [ ] **Step 1: Launch the sandbox probe**

Run:

```bash
open "/tmp/ai-neural-gauge-sandbox/Build/Products/Debug/AI Neural Gauge Sandbox Probe.app"
```

Exercise optional permissions only through the probe’s buttons. Do not grant Full Disk Access.

- [ ] **Step 2: Capture the generated report**

Locate the probe container with:

```bash
find "$HOME/Library/Containers/com.scottray.ai-neural-gauge.sandbox-probe" \
  -name sandbox-probe.json \
  -print
```

Copy only the result states and generic diagnostic text into `docs/app-store-sandbox-compatibility.md`. Do not commit usernames, absolute paths, process arguments, or session content.

- [ ] **Step 3: Document polling behavior**

Add this table to `PRIVACY.md`:

| Source | Endpoint or API | Default interval | Minimum interval |
|---|---|---:|---:|
| System metrics | Local macOS APIs | 5s AC / 15s battery | 5s |
| Ollama | `127.0.0.1:11434/api/ps` | 15s | 15s |
| LM Studio | `127.0.0.1:1234/api/v0/models` | 15s | 15s |

Explain that manual refresh is immediate and concurrent refreshes are coalesced.

- [ ] **Step 4: Run privacy and path scans**

Run:

```bash
rg -n \
  '/Users/[^e]|scottray@|BEGIN (RSA |EC |OPENSSH )?PRIVATE KEY|api[_-]?key|password' \
  README.md PRIVACY.md docs/app-store-sandbox-compatibility.md
```

Expected: no personal paths, credentials, or private keys.

- [ ] **Step 5: Commit**

```bash
git add README.md PRIVACY.md docs/app-store-sandbox-compatibility.md
git commit -m "docs: record sandbox compatibility and polling policy"
```

---

### Task 6: Full verification and decision gate

**Files:**
- Modify only if verification finds a defect in files already covered by Tasks 1–5.

**Interfaces:**
- Produces: a go/no-go decision for Plan 2, the production dual-target capability architecture.

- [ ] **Step 1: Run the complete test suite**

```bash
DEVELOPER_DIR="$XCODE_BETA_PATH/Contents/Developer" \
xcodebuild test \
  -project "AI Neural Gauge.xcodeproj" \
  -scheme "AI Neural Gauge" \
  -destination "platform=macOS,arch=arm64" \
  -derivedDataPath /tmp/ai-neural-gauge-final
```

Expected: all unit and UI tests pass.

- [ ] **Step 2: Build both products**

```bash
DEVELOPER_DIR="$XCODE_BETA_PATH/Contents/Developer" \
xcodebuild build \
  -project "AI Neural Gauge.xcodeproj" \
  -scheme "AI Neural Gauge" \
  -configuration Release \
  -derivedDataPath /tmp/ai-neural-gauge-final

DEVELOPER_DIR="$XCODE_BETA_PATH/Contents/Developer" \
xcodebuild build \
  -project "AI Neural Gauge.xcodeproj" \
  -scheme "AI Neural Gauge Sandbox Probe" \
  -configuration Release \
  -derivedDataPath /tmp/ai-neural-gauge-final
```

Expected: both builds succeed.

- [ ] **Step 3: Verify product entitlements**

```bash
codesign -d --entitlements - \
  "/tmp/ai-neural-gauge-final/Build/Products/Release/AI Neural Gauge Sandbox Probe.app"

codesign -d --entitlements - \
  "/tmp/ai-neural-gauge-final/Build/Products/Release/AI Neural Gauge.app"
```

Expected: probe is sandboxed; direct app is not accidentally sandboxed.

- [ ] **Step 4: Apply the decision gate**

Proceed to the production dual-target plan only when:

- The compatibility document has one result for every required collector.
- At least system CPU, memory pressure, power, thermal state, and loopback model status work in the sandbox.
- Restricted collectors have a truthful unavailable or permission-required state.
- The direct app retains its current diagnostics.
- No local endpoint exceeds the fifteen-second polling floor.

If a required baseline collector fails, revise the App Store product scope in the design spec before starting StoreKit.

- [ ] **Step 5: Confirm the worktree is clean**

Run:

```bash
git status --short
```

Expected: no output. If verification exposed a defect, return to the task
that owns the affected file, add a reproducing test, fix it, rerun that
task’s checks, and commit those exact files before repeating Task 6.
