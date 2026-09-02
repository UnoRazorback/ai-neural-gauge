import Darwin
import Foundation
import XCTest
@testable import AI_Neural_Gauge

final class LocalAIActivityLedgerReaderTests: XCTestCase {
    private let now = ledgerDate("2026-08-31T14:10:00Z")

    func testConfigurationHasNoDefaultGroupOrWakeName() {
        let configuration = LocalAIActivityConfiguration(infoDictionary: [:])

        XCTAssertNil(configuration.groupIdentifier)
        XCTAssertNil(configuration.wakeNotificationName)
        XCTAssertTrue(configuration.isEnabled)
        XCTAssertNil(ConfiguredLocalAIActivityContainer(
            configuration: configuration,
            fileManager: .default
        ).containerURL())
    }

    func testConfigurationReadsOnlyExplicitValuesAndDisableFlag() {
        let configuration = LocalAIActivityConfiguration(infoDictionary: [
            "LocalAIActivityAppGroupIdentifier": "group.test.injected",
            "LocalAIActivityWakeNotificationName": "test.local-ai-activity.rescan",
            "LocalAIActivityEnabled": false
        ])

        XCTAssertEqual(configuration.groupIdentifier, "group.test.injected")
        XCTAssertEqual(configuration.wakeNotificationName?.rawValue, "test.local-ai-activity.rescan")
        XCTAssertFalse(configuration.isEnabled)
    }

    func testNoConfiguredURLIsNotConfigured() {
        let snapshot = LocalAIActivityLedgerReader(
            containerLocator: InjectedLedgerContainer(url: nil)
        ).scan(now: now)

        XCTAssertEqual(snapshot, .notConfigured)
    }

    func testInaccessibleContainerAndMissingLedgerTreeAreUnavailable() throws {
        let missingURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("missing-ledger-\(UUID().uuidString)")
        XCTAssertEqual(reader(containerURL: missingURL).scan(now: now), .unavailable)

        let fixture = try TemporaryLedger(createTree: false)
        XCTAssertEqual(fixture.reader.scan(now: now), .unavailable)
    }

    func testLaunchMidOperationReconstructsActiveAndLaunchAfterCompletionReadsRecent() throws {
        let fixture = try TemporaryLedger()
        try fixture.writeActive(id: LedgerIDs.first)

        var snapshot = fixture.reader.scan(now: ledgerDate("2026-08-31T14:00:30Z"))
        XCTAssertEqual(snapshot.active.map(\.activityID), [LedgerIDs.first])
        XCTAssertTrue(snapshot.recent.isEmpty)

        try fixture.writeRecent(id: LedgerIDs.first, outcome: "success")
        try FileManager.default.removeItem(at: fixture.activeURL(for: LedgerIDs.first))
        snapshot = fixture.reader.scan(now: now)

        XCTAssertTrue(snapshot.active.isEmpty)
        XCTAssertEqual(snapshot.recent.map(\.outcome), [.success])
        XCTAssertEqual(snapshot.state, .available(activeCount: 0, recentCount: 1, rejectedCount: 0))
    }

    func testConcurrentRecordsAreStableSorted() throws {
        let fixture = try TemporaryLedger()
        try fixture.writeActive(
            id: LedgerIDs.second,
            startedAt: "2026-08-31T14:00:10Z",
            heartbeatAt: "2026-08-31T14:09:30Z",
            expiresAt: "2026-08-31T14:10:15Z"
        )
        try fixture.writeActive(
            id: LedgerIDs.first,
            startedAt: "2026-08-31T14:00:00Z",
            heartbeatAt: "2026-08-31T14:09:30Z",
            expiresAt: "2026-08-31T14:10:15Z"
        )
        try fixture.writeRecent(
            id: LedgerIDs.third,
            outcome: "success",
            endedAt: "2026-08-31T14:08:00Z",
            expiresAt: "2026-09-01T14:08:00Z"
        )
        try fixture.writeRecent(
            id: LedgerIDs.fourth,
            outcome: "failure",
            endedAt: "2026-08-31T14:09:00Z",
            expiresAt: "2026-09-01T14:09:00Z"
        )

        let snapshot = fixture.reader.scan(now: now)

        XCTAssertEqual(snapshot.active.map(\.activityID), [LedgerIDs.first, LedgerIDs.second])
        XCTAssertEqual(snapshot.recent.map(\.activityID), [LedgerIDs.fourth, LedgerIDs.third])
    }

    // Catches case-variant filenames inflating one semantic UUID into multiple active rows.
    func testCaseVariantActiveDuplicatesAreRejectedFailClosedRegardlessOfEnumerationOrder() {
        let id = LedgerIDs.caseVariant
        let lowercase = LocalAIActivityLedgerRecordCandidate(
            filename: "\(id.uuidString.lowercased()).json",
            record: ledgerRecord(
                id: id,
                state: .active,
                startedAt: ledgerDate("2026-08-31T14:00:00Z")
            )
        )
        let uppercase = LocalAIActivityLedgerRecordCandidate(
            filename: "\(id.uuidString.uppercased()).json",
            record: ledgerRecord(
                id: id,
                state: .active,
                startedAt: ledgerDate("2026-08-31T14:00:10Z")
            )
        )

        for candidates in [[lowercase, uppercase], [uppercase, lowercase]] {
            var counts: [LocalAIActivityValidationError.Category: Int] = [:]

            let records = LocalAIActivityLedgerReader.deduplicatedRecords(
                candidates,
                validationCounts: &counts
            )

            XCTAssertTrue(records.isEmpty)
            XCTAssertEqual(counts, [.invalidIdentifier: 2])
        }
    }

    // Catches a case-variant recent collision choosing an attacker-controlled outcome by directory order.
    func testCaseVariantRecentDuplicatesWithDifferentOutcomesAreRejectedFailClosed() {
        let id = LedgerIDs.caseVariant
        let candidates = [
            LocalAIActivityLedgerRecordCandidate(
                filename: "\(id.uuidString.lowercased()).json",
                record: ledgerRecord(id: id, state: .ended, outcome: .success)
            ),
            LocalAIActivityLedgerRecordCandidate(
                filename: "\(id.uuidString.uppercased()).json",
                record: ledgerRecord(id: id, state: .ended, outcome: .failure)
            )
        ]
        var counts: [LocalAIActivityValidationError.Category: Int] = [:]

        let records = LocalAIActivityLedgerReader.deduplicatedRecords(
            candidates,
            validationCounts: &counts
        )

        XCTAssertTrue(records.isEmpty)
        XCTAssertEqual(counts, [.invalidIdentifier: 2])
    }

    func testExpiredActiveAndRecentAreExcludedAndUnlinkedOnlyAfterValidation() throws {
        let fixture = try TemporaryLedger()
        try fixture.writeActive(id: LedgerIDs.first)
        try fixture.writeRecent(
            id: LedgerIDs.second,
            outcome: "cancelled",
            startedAt: "2026-08-30T14:09:00Z",
            heartbeatAt: "2026-08-30T14:09:30Z",
            endedAt: "2026-08-30T14:09:59Z",
            expiresAt: "2026-08-31T14:09:59Z"
        )
        try fixture.writeRaw(Data("not-json".utf8), directory: .recent, name: "invalid.json")

        let snapshot = fixture.reader.scan(now: now)

        XCTAssertTrue(snapshot.active.isEmpty)
        XCTAssertTrue(snapshot.recent.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: fixture.activeURL(for: LedgerIDs.first).path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: fixture.recentURL(for: LedgerIDs.second).path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: fixture.recentURL(named: "invalid.json").path))
        XCTAssertEqual(snapshot.validationCounts[.invalidIdentifier], 1)
    }

    func testCleanupFailureCannotReviveExpiredActivity() throws {
        let fixture = try TemporaryLedger(removeRecord: { false })
        try fixture.writeActive(id: LedgerIDs.first)

        let first = fixture.reader.scan(now: now)
        let second = fixture.reader.scan(now: now)

        XCTAssertTrue(first.active.isEmpty)
        XCTAssertTrue(second.active.isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: fixture.activeURL(for: LedgerIDs.first).path))
    }

    func testActiveCandidateOverflowBoundsEnumerationAndFailsClosedBeforeOpeningEitherDirectory() throws {
        let removals = LockedLedgerCounter()
        let instrumentation = LedgerReadInstrumentationRecorder()
        let fixture = try TemporaryLedger(removeRecord: {
            removals.increment()
            return false
        })
        for id in [LedgerIDs.first, LedgerIDs.second, LedgerIDs.third] {
            try fixture.writeActive(
                id: id,
                expiresAt: "2026-08-31T14:09:59Z"
            )
        }

        let snapshot = fixture.makeReader(
            maximumCandidateEntriesPerDirectory: 2,
            instrumentation: instrumentation.hooks
        ).scan(now: now)

        XCTAssertEqual(snapshot, .unavailable)
        XCTAssertEqual(instrumentation.enumeratedCount(in: .active), 3)
        XCTAssertEqual(instrumentation.enumeratedCount(in: .recent), 0)
        XCTAssertEqual(instrumentation.openedCount(in: .active), 0)
        XCTAssertEqual(instrumentation.openedCount(in: .recent), 0)
        XCTAssertEqual(removals.value, 0, "overflow must stop before opening or cleaning candidate records")
        for id in [LedgerIDs.first, LedgerIDs.second, LedgerIDs.third] {
            XCTAssertTrue(FileManager.default.fileExists(atPath: fixture.activeURL(for: id).path))
        }
    }

    func testRecentCandidateOverflowBoundsBothDirectoriesAndFailsClosedBeforeOpeningEitherDirectory() throws {
        let instrumentation = LedgerReadInstrumentationRecorder()
        let fixture = try TemporaryLedger()
        try fixture.writeActive(
            id: LedgerIDs.first,
            expiresAt: "2026-08-31T14:10:45Z"
        )
        for id in [LedgerIDs.second, LedgerIDs.third, LedgerIDs.fourth] {
            try fixture.writeRecent(id: id, outcome: "success")
        }

        let snapshot = fixture.makeReader(
            maximumCandidateEntriesPerDirectory: 2,
            instrumentation: instrumentation.hooks
        ).scan(now: now)

        XCTAssertEqual(snapshot, .unavailable)
        XCTAssertEqual(instrumentation.enumeratedCount(in: .active), 1)
        XCTAssertEqual(instrumentation.enumeratedCount(in: .recent), 3)
        XCTAssertEqual(instrumentation.openedCount(in: .active), 0)
        XCTAssertEqual(instrumentation.openedCount(in: .recent), 0)
    }

    func testNoPayloadWakeNotificationRefreshesControllerAndFailsClosedOnRecentOverflow() async throws {
        let timestamp = now
        let instrumentation = LedgerReadInstrumentationRecorder()
        let fixture = try TemporaryLedger()
        try fixture.writeRecent(id: LedgerIDs.first, outcome: "success")
        let reader = fixture.makeReader(
            maximumCandidateEntriesPerDirectory: 2,
            instrumentation: instrumentation.hooks
        )
        let controller = LocalAIActivitySourceController(reader: reader, enabled: true)
        let collector = SnapshotCollector(
            localAIActivityController: controller,
            processSample: { .success([]) },
            coreSample: { .success([]) },
            gpuSample: { .success(.unavailable("GPU unavailable in test")) },
            healthSample: { ledgerHealthSnapshot(now: timestamp) },
            browser: BrowserActivityScanner(commandRunner: { _ in "[]" }),
            ollamaSample: { .idle(backend: .ollama, sampledAt: timestamp) },
            lmStudioSample: { .idle(backend: .lmStudio, sampledAt: timestamp) },
            now: { timestamp }
        )
        let service = await MainActor.run {
            MonitoringService(collector: collector, automaticallyStarts: false)
        }
        await service.pause()
        let center = LedgerWakeNotificationCenter()
        let observer = LocalAIActivityWakeObserver(
            center: center,
            name: Notification.Name("test.local-ai-activity.rescan"),
            now: { timestamp }
        )
        let refreshSignal = LedgerWakeRefreshSignal()
        observer.start {
            Task { @MainActor in
                await service.localAIActivityWakeHintReceived()
                refreshSignal.fulfill()
            }
        }
        defer { observer.stop() }

        await service.refreshNow()
        let initialState = await service.latestSnapshot.localAIActivityState
        XCTAssertEqual(
            initialState,
            .available(activeCount: 0, recentCount: 1, rejectedCount: 0)
        )
        instrumentation.reset()
        try fixture.writeRecent(id: LedgerIDs.second, outcome: "success")
        try fixture.writeRecent(id: LedgerIDs.third, outcome: "success")

        center.postNoPayload()
        await fulfillment(of: [refreshSignal.expectation], timeout: 1)
        let refreshedState = await service.latestSnapshot.localAIActivityState

        XCTAssertEqual(
            refreshedState,
            .unavailable
        )
        XCTAssertEqual(instrumentation.enumeratedCount(in: .active), 0)
        XCTAssertEqual(instrumentation.enumeratedCount(in: .recent), 3)
        XCTAssertEqual(instrumentation.openedCount(in: .active), 0)
        XCTAssertEqual(instrumentation.openedCount(in: .recent), 0)
    }

    func testClearRecentOverflowReturnsAggregateFailureAndTruthfulFailureMessage() throws {
        let fixture = try TemporaryLedger()
        try fixture.writeRecent(id: LedgerIDs.first, outcome: "success")
        let reader = fixture.makeReader(maximumCandidateEntriesPerDirectory: 2)

        XCTAssertEqual(
            reader.scan(now: now).state,
            .available(activeCount: 0, recentCount: 1, rejectedCount: 0)
        )
        try fixture.writeRecent(id: LedgerIDs.second, outcome: "success")
        try fixture.writeRecent(id: LedgerIDs.third, outcome: "success")

        let result = reader.clearRecent(now: now)

        XCTAssertEqual(result.removedCount, 0)
        XCTAssertEqual(result.failedCount, 1)
        XCTAssertEqual(
            LocalAIActivityClearResultPresentation.message(for: result),
            "Some recent activity could not be cleared"
        )
    }

    func testRejectsSymlinkedDirectoryAndTraversalContainer() throws {
        let fixture = try TemporaryLedger()
        let external = try TemporaryLedger()
        try FileManager.default.removeItem(at: fixture.activeDirectory)
        try FileManager.default.createSymbolicLink(
            at: fixture.activeDirectory,
            withDestinationURL: external.activeDirectory
        )
        XCTAssertEqual(fixture.reader.scan(now: now), .unavailable)

        let traversal = URL(
            fileURLWithPath: external.root.path + "/missing/../",
            isDirectory: true
        )
        XCTAssertEqual(reader(containerURL: traversal).scan(now: now), .unavailable)
    }

    func testRejectsSymlinkNonRegularWrongModeWrongOwnerAndOversizedFiles() throws {
        let fixture = try TemporaryLedger()
        let target = fixture.root.appendingPathComponent("outside.json")
        try fixture.writeData(canonicalActiveData(id: LedgerIDs.first), to: target, permissions: 0o600)
        try FileManager.default.createSymbolicLink(
            at: fixture.activeURL(for: LedgerIDs.first),
            withDestinationURL: target
        )

        try FileManager.default.createDirectory(
            at: fixture.activeURL(for: LedgerIDs.second),
            withIntermediateDirectories: false,
            attributes: [.posixPermissions: 0o600]
        )
        try fixture.writeActive(id: LedgerIDs.third, permissions: 0o644)
        try fixture.writeRaw(
            Data(repeating: 0x20, count: LocalAIActivityDecoder.maximumRecordBytes + 1),
            directory: .active,
            name: "\(LedgerIDs.fourth.uuidString).json"
        )

        let snapshot = fixture.reader.scan(now: now)

        XCTAssertTrue(snapshot.active.isEmpty)
        XCTAssertEqual(snapshot.validationCounts[.forbiddenValue], 3)
        XCTAssertEqual(snapshot.validationCounts[.oversized], 1)

        let ownerFixture = try TemporaryLedger()
        try ownerFixture.writeActive(id: LedgerIDs.fifth)
        let wrongOwnerReader = ownerFixture.makeReader(expectedFileOwnerID: geteuid() &+ 1)
        let wrongOwner = wrongOwnerReader.scan(now: ledgerDate("2026-08-31T14:00:30Z"))
        XCTAssertEqual(wrongOwner.validationCounts[.forbiddenValue], 1)
    }

    func testRejectsWrongDirectoryModeAndOwner() throws {
        let fixture = try TemporaryLedger()
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o755],
            ofItemAtPath: fixture.recentDirectory.path
        )
        XCTAssertEqual(fixture.reader.scan(now: now), .unavailable)

        try FileManager.default.setAttributes(
            [.posixPermissions: 0o700],
            ofItemAtPath: fixture.recentDirectory.path
        )
        XCTAssertEqual(
            fixture.makeReader(expectedDirectoryOwnerID: geteuid() &+ 1).scan(now: now),
            .unavailable
        )
    }

    func testRejectsFilenameMismatchDirectoryStateMalformedAndMixedInvalidFiles() throws {
        let fixture = try TemporaryLedger()
        try fixture.writeActive(id: LedgerIDs.first)
        try fixture.writeData(
            canonicalActiveData(id: LedgerIDs.second),
            to: fixture.activeURL(named: "not-a-uuid.json"),
            permissions: 0o600
        )
        try fixture.writeData(
            canonicalActiveData(id: LedgerIDs.third),
            to: fixture.activeURL(for: LedgerIDs.fourth),
            permissions: 0o600
        )
        try fixture.writeData(
            canonicalActiveData(id: LedgerIDs.second),
            to: fixture.recentURL(for: LedgerIDs.second),
            permissions: 0o600
        )
        try fixture.writeRaw(
            Data("{malformed".utf8),
            directory: .recent,
            name: "\(LedgerIDs.fifth.uuidString).json"
        )

        let snapshot = fixture.reader.scan(now: ledgerDate("2026-08-31T14:00:30Z"))

        XCTAssertEqual(snapshot.active.map(\.activityID), [LedgerIDs.first])
        XCTAssertTrue(snapshot.recent.isEmpty)
        XCTAssertEqual(snapshot.validationCounts[.invalidIdentifier], 2)
        XCTAssertEqual(snapshot.validationCounts[.invalidState], 1)
        XCTAssertEqual(snapshot.validationCounts[.malformedJSON], 1)
        XCTAssertEqual(snapshot.state, .available(activeCount: 1, recentCount: 0, rejectedCount: 4))
    }

    func testRecentRecordWinsDuplicateActivityIDWithoutCreatingActiveState() throws {
        let fixture = try TemporaryLedger()
        try fixture.writeActive(
            id: LedgerIDs.first,
            heartbeatAt: "2026-08-31T14:09:30Z",
            expiresAt: "2026-08-31T14:10:15Z"
        )
        try fixture.writeRecent(id: LedgerIDs.first, outcome: "success")

        let snapshot = fixture.reader.scan(now: now)

        XCTAssertTrue(snapshot.active.isEmpty)
        XCTAssertEqual(snapshot.recent.map(\.activityID), [LedgerIDs.first])
        XCTAssertEqual(snapshot.state, .available(activeCount: 0, recentCount: 1, rejectedCount: 0))
    }

    func testClearRecentDeletesOnlyValidatedRecentRegularFiles() throws {
        let fixture = try TemporaryLedger()
        try fixture.writeActive(
            id: LedgerIDs.first,
            heartbeatAt: "2026-08-31T14:09:30Z",
            expiresAt: "2026-08-31T14:10:15Z"
        )
        try fixture.writeRecent(id: LedgerIDs.second, outcome: "success")
        try fixture.writeRaw(
            Data("malformed".utf8),
            directory: .recent,
            name: "\(LedgerIDs.third.uuidString).json"
        )
        let external = fixture.root.appendingPathComponent("external.json")
        try fixture.writeData(canonicalRecentData(id: LedgerIDs.fourth), to: external, permissions: 0o600)
        try FileManager.default.createSymbolicLink(
            at: fixture.recentURL(for: LedgerIDs.fourth),
            withDestinationURL: external
        )

        let result = fixture.reader.clearRecent(now: now)

        XCTAssertEqual(result, .init(removedCount: 1, failedCount: 0))
        XCTAssertTrue(FileManager.default.fileExists(atPath: fixture.activeURL(for: LedgerIDs.first).path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: fixture.recentURL(for: LedgerIDs.second).path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: fixture.recentURL(for: LedgerIDs.third).path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: fixture.recentURL(for: LedgerIDs.fourth).path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: external.path))
    }

    func testClearRecentReportsAggregateFailureWithoutPathOrContent() throws {
        let fixture = try TemporaryLedger(removeRecord: { false })
        try fixture.writeRecent(id: LedgerIDs.first, outcome: "failure")

        let result = fixture.reader.clearRecent(now: now)

        XCTAssertEqual(result, .init(removedCount: 0, failedCount: 1))
        XCTAssertFalse(String(describing: result).contains(fixture.root.path))
        XCTAssertFalse(String(describing: result).contains("failure"))
    }

    func testDisabledControllerShortCircuitsSampleClearAndWakeObservation() async {
        let spy = CountingLedgerReader()
        let controller = LocalAIActivitySourceController(reader: spy, enabled: false)

        let snapshot = await controller.sample(now: now)
        let clearResult = await controller.clearRecent(now: now)
        let wakeEnabled = await controller.isWakeObservationEnabled()

        XCTAssertEqual(snapshot, .disabled)
        XCTAssertEqual(clearResult, .init(removedCount: 0, failedCount: 0))
        XCTAssertFalse(wakeEnabled)
        XCTAssertEqual(spy.scanCount, 0)
        XCTAssertEqual(spy.clearCount, 0)
    }

    func testMissingReaderRemainsNotConfiguredRegardlessOfPreference() async {
        let controller = LocalAIActivitySourceController(reader: nil, enabled: false)
        let disabledSnapshot = await controller.sample(now: now)
        let disabledWakeEnabled = await controller.isWakeObservationEnabled()
        XCTAssertEqual(disabledSnapshot, .notConfigured)
        XCTAssertFalse(disabledWakeEnabled)

        await controller.setEnabled(true)
        let enabledSnapshot = await controller.sample(now: now)
        let enabledWakeEnabled = await controller.isWakeObservationEnabled()
        XCTAssertEqual(enabledSnapshot, .notConfigured)
        XCTAssertFalse(enabledWakeEnabled)
    }

    func testEnablingControllerPermitsReadsAndWakeObservation() async {
        let spy = CountingLedgerReader()
        let controller = LocalAIActivitySourceController(reader: spy, enabled: false)
        await controller.setEnabled(true)

        let snapshot = await controller.sample(now: now)
        let wakeEnabled = await controller.isWakeObservationEnabled()

        XCTAssertEqual(snapshot.state, .available(activeCount: 0, recentCount: 0, rejectedCount: 0))
        XCTAssertTrue(wakeEnabled)
        XCTAssertEqual(spy.scanCount, 1)
    }

    private func reader(containerURL: URL) -> LocalAIActivityLedgerReader {
        LocalAIActivityLedgerReader(containerLocator: InjectedLedgerContainer(url: containerURL))
    }
}

private enum LedgerDirectory {
    case active
    case recent
}

private enum LedgerIDs {
    static let first = UUID(uuidString: "11111111-1111-4111-8111-111111111111")!
    static let second = UUID(uuidString: "22222222-2222-4222-8222-222222222222")!
    static let third = UUID(uuidString: "33333333-3333-4333-8333-333333333333")!
    static let fourth = UUID(uuidString: "44444444-4444-4444-8444-444444444444")!
    static let fifth = UUID(uuidString: "55555555-5555-4555-8555-555555555555")!
    static let caseVariant = UUID(uuidString: "aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee")!
}

private struct InjectedLedgerContainer: LocalAIActivityContainerLocating {
    let url: URL?
    func containerURL() -> URL? { url }
}

private final class CountingLedgerReader: LocalAIActivityLedgerReading, @unchecked Sendable {
    private let lock = NSLock()
    private var storedScanCount = 0
    private var storedClearCount = 0

    var scanCount: Int { lock.withLock { storedScanCount } }
    var clearCount: Int { lock.withLock { storedClearCount } }

    func scan(now: Date) -> LocalAIActivityLedgerSnapshot {
        lock.withLock { storedScanCount += 1 }
        return .init(
            active: [],
            recent: [],
            state: .available(activeCount: 0, recentCount: 0, rejectedCount: 0),
            validationCounts: [:]
        )
    }

    func clearRecent(now: Date) -> LocalAIActivityClearResult {
        lock.withLock { storedClearCount += 1 }
        return .init(removedCount: 0, failedCount: 0)
    }
}

private final class TemporaryLedger {
    let root: URL
    let activeDirectory: URL
    let recentDirectory: URL
    private let removeRecord: (@Sendable () -> Bool)?

    init(
        createTree: Bool = true,
        removeRecord: (@Sendable () -> Bool)? = nil
    ) throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ang-ledger-\(UUID().uuidString)", isDirectory: true)
        activeDirectory = root
            .appendingPathComponent("LocalAIActivity", isDirectory: true)
            .appendingPathComponent("v1", isDirectory: true)
            .appendingPathComponent("active", isDirectory: true)
        recentDirectory = root
            .appendingPathComponent("LocalAIActivity", isDirectory: true)
            .appendingPathComponent("v1", isDirectory: true)
            .appendingPathComponent("recent", isDirectory: true)
        self.removeRecord = removeRecord

        try FileManager.default.createDirectory(
            at: root,
            withIntermediateDirectories: false,
            attributes: [.posixPermissions: 0o700]
        )
        if createTree {
            for directory in [
                root.appendingPathComponent("LocalAIActivity", isDirectory: true),
                root.appendingPathComponent("LocalAIActivity/v1", isDirectory: true),
                activeDirectory,
                recentDirectory
            ] {
                try FileManager.default.createDirectory(
                    at: directory,
                    withIntermediateDirectories: false,
                    attributes: [.posixPermissions: 0o700]
                )
            }
        }
    }

    deinit {
        try? FileManager.default.removeItem(at: root)
    }

    var reader: LocalAIActivityLedgerReader { makeReader() }

    func makeReader(
        expectedFileOwnerID: uid_t = geteuid(),
        expectedDirectoryOwnerID: uid_t = geteuid(),
        maximumCandidateEntriesPerDirectory: Int = 256,
        instrumentation: LocalAIActivityLedgerReadInstrumentation = .init()
    ) -> LocalAIActivityLedgerReader {
        LocalAIActivityLedgerReader(
            containerLocator: InjectedLedgerContainer(url: root),
            decoder: .init(),
            fileManager: .default,
            expectedFileOwnerID: expectedFileOwnerID,
            expectedDirectoryOwnerID: expectedDirectoryOwnerID,
            maximumCandidateEntriesPerDirectory: maximumCandidateEntriesPerDirectory,
            instrumentation: instrumentation,
            removeRecord: removeRecord
        )
    }

    func activeURL(for id: UUID) -> URL { activeURL(named: "\(id.uuidString).json") }
    func recentURL(for id: UUID) -> URL { recentURL(named: "\(id.uuidString).json") }
    func activeURL(named name: String) -> URL { activeDirectory.appendingPathComponent(name) }
    func recentURL(named name: String) -> URL { recentDirectory.appendingPathComponent(name) }

    func writeActive(
        id: UUID,
        startedAt: String = "2026-08-31T14:00:00Z",
        heartbeatAt: String = "2026-08-31T14:00:00Z",
        expiresAt: String = "2026-08-31T14:00:45Z",
        permissions: NSNumber = 0o600
    ) throws {
        try writeData(
            canonicalActiveData(
                id: id,
                startedAt: startedAt,
                heartbeatAt: heartbeatAt,
                expiresAt: expiresAt
            ),
            to: activeURL(for: id),
            permissions: permissions
        )
    }

    func writeRecent(
        id: UUID,
        outcome: String,
        startedAt: String = "2026-08-31T14:00:00Z",
        heartbeatAt: String = "2026-08-31T14:00:30Z",
        endedAt: String = "2026-08-31T14:00:40Z",
        expiresAt: String = "2026-09-01T14:00:40Z"
    ) throws {
        try writeData(
            canonicalRecentData(
                id: id,
                outcome: outcome,
                startedAt: startedAt,
                heartbeatAt: heartbeatAt,
                endedAt: endedAt,
                expiresAt: expiresAt
            ),
            to: recentURL(for: id),
            permissions: 0o600
        )
    }

    func writeRaw(_ data: Data, directory: LedgerDirectory, name: String) throws {
        let url = directory == .active ? activeURL(named: name) : recentURL(named: name)
        try writeData(data, to: url, permissions: 0o600)
    }

    func writeData(_ data: Data, to url: URL, permissions: NSNumber) throws {
        XCTAssertTrue(FileManager.default.createFile(
            atPath: url.path,
            contents: data,
            attributes: [.posixPermissions: permissions]
        ))
        try FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: url.path)
    }

}

private final class LockedLedgerCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0

    var value: Int { lock.withLock { count } }

    func increment() {
        lock.withLock { count += 1 }
    }
}

private final class LedgerReadInstrumentationRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var enumerated: [LocalAIActivityLedgerDirectory: Int] = [:]
    private var opened: [LocalAIActivityLedgerDirectory: Int] = [:]

    var hooks: LocalAIActivityLedgerReadInstrumentation {
        .init(
            didEnumerateCandidate: { [weak self] directory in
                self?.lock.withLock { self?.enumerated[directory, default: 0] += 1 }
            },
            willOpenRecord: { [weak self] directory in
                self?.lock.withLock { self?.opened[directory, default: 0] += 1 }
            }
        )
    }

    func enumeratedCount(in directory: LocalAIActivityLedgerDirectory) -> Int {
        lock.withLock { enumerated[directory, default: 0] }
    }

    func openedCount(in directory: LocalAIActivityLedgerDirectory) -> Int {
        lock.withLock { opened[directory, default: 0] }
    }

    func reset() {
        lock.withLock {
            enumerated = [:]
            opened = [:]
        }
    }
}

private final class LedgerWakeNotificationCenter: LocalAIActivityNotificationCenter, @unchecked Sendable {
    private final class Token: NSObject {}
    private let lock = NSLock()
    private var handlers: [ObjectIdentifier: @Sendable (Notification) -> Void] = [:]

    func addObserver(
        forName name: Notification.Name,
        using handler: @escaping @Sendable (Notification) -> Void
    ) -> NSObjectProtocol {
        let token = Token()
        lock.withLock { handlers[ObjectIdentifier(token)] = handler }
        return token
    }

    func removeObserver(_ token: NSObjectProtocol) {
        _ = lock.withLock { handlers.removeValue(forKey: ObjectIdentifier(token)) }
    }

    func postNoPayload() {
        let callbacks = lock.withLock { Array(handlers.values) }
        let notification = Notification(name: Notification.Name("test.local-ai-activity.rescan"))
        callbacks.forEach { $0(notification) }
    }
}

private final class LedgerWakeRefreshSignal: @unchecked Sendable {
    let expectation = XCTestExpectation(description: "wake notification completes MonitoringService refresh")

    func fulfill() {
        expectation.fulfill()
    }
}

private func ledgerHealthSnapshot(now: Date) -> SystemHealthSnapshot {
    .init(
        timestamp: now,
        systemCPUPercent: 0,
        perCoreCPUPercent: [],
        availableMemoryBytes: 1,
        memoryPressure: .normal,
        swapUsedBytes: 0,
        thermalState: .nominal,
        powerSource: .ac,
        isLowPowerModeEnabled: false,
        batteryChargePercent: nil
    )
}

private func canonicalActiveData(
    id: UUID,
    startedAt: String = "2026-08-31T14:00:00Z",
    heartbeatAt: String = "2026-08-31T14:00:00Z",
    expiresAt: String = "2026-08-31T14:00:45Z"
) -> Data {
    ledgerData([
        "activity_id": id.uuidString,
        "ended_at": NSNull(),
        "evidence": "participating_app_reported",
        "expires_at": expiresAt,
        "heartbeat_at": heartbeatAt,
        "operation": "generation",
        "outcome": NSNull(),
        "platform": "macos",
        "producer_id": "com.rayconsulting.localocr",
        "producer_role": "studio",
        "product_task": "summarize",
        "route": "on_device",
        "runtime_family": "foundation_models",
        "runtime_identifier": "SystemLanguageModel.default",
        "schema_version": 1,
        "started_at": startedAt,
        "state": "active"
    ])
}

private func canonicalRecentData(
    id: UUID,
    outcome: String = "success",
    startedAt: String = "2026-08-31T14:00:00Z",
    heartbeatAt: String = "2026-08-31T14:00:30Z",
    endedAt: String = "2026-08-31T14:00:40Z",
    expiresAt: String = "2026-09-01T14:00:40Z"
) -> Data {
    ledgerData([
        "activity_id": id.uuidString,
        "ended_at": endedAt,
        "evidence": "participating_app_reported",
        "expires_at": expiresAt,
        "heartbeat_at": heartbeatAt,
        "operation": "generation",
        "outcome": outcome,
        "platform": "macos",
        "producer_id": "com.rayconsulting.localocr",
        "producer_role": "studio",
        "product_task": "summarize",
        "route": "on_device",
        "runtime_family": "foundation_models",
        "runtime_identifier": "SystemLanguageModel.default",
        "schema_version": 1,
        "started_at": startedAt,
        "state": "ended"
    ])
}

private func ledgerData(_ object: [String: Any]) -> Data {
    try! JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
}

private func ledgerDate(_ value: String) -> Date {
    ISO8601DateFormatter().date(from: value)!
}

private func ledgerRecord(
    id: UUID,
    state: LocalAIState,
    startedAt: Date = ledgerDate("2026-08-31T14:00:00Z"),
    outcome: LocalAIOutcome? = nil
) -> LocalAIActivityRecord {
    let endedAt = state == .ended ? ledgerDate("2026-08-31T14:00:40Z") : nil
    return LocalAIActivityRecord(
        schemaVersion: 1,
        activityID: id,
        producerID: "com.rayconsulting.localocr",
        producerRole: .studio,
        platform: .macos,
        runtimeFamily: .foundationModels,
        runtimeIdentifier: "SystemLanguageModel.default",
        route: .onDevice,
        operation: .generation,
        productTask: .summarize,
        state: state,
        startedAt: startedAt,
        heartbeatAt: ledgerDate("2026-08-31T14:00:30Z"),
        expiresAt: state == .ended
            ? ledgerDate("2026-09-01T14:00:40Z")
            : ledgerDate("2026-08-31T14:01:15Z"),
        endedAt: endedAt,
        outcome: outcome,
        evidence: .participatingAppReported
    )
}
