import Darwin
import Foundation
import XCTest
@testable import AI_Neural_Gauge

final class AIActivityFileStoreTests: XCTestCase {
    func testBeginCreatesSecureTreeAndAtomicallyPublishesCanonicalRecord() throws {
        let fixture = try FileStoreFixture()
        let record = fileStoreRecord(id: FileStoreIDs.first)

        try fixture.store.begin(record)

        for directory in [fixture.aiActivityDirectory, fixture.v2Directory, fixture.activeDirectory, fixture.recentDirectory] {
            XCTAssertEqual(try permissions(at: directory), 0o700)
        }
        let activeURL = fixture.activeURL(FileStoreIDs.first)
        XCTAssertEqual(try permissions(at: activeURL), 0o600)
        XCTAssertEqual(try decodedRecord(at: activeURL), record)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: fixture.activeDirectory.path), ["\(FileStoreIDs.first.uuidString).json"])
        XCTAssertGreaterThanOrEqual(fixture.instrumentation.syncedDirectories, 1)
    }

    func testHeartbeatUsesCurrentActiveRecordAndRefreshesExactLease() throws {
        let fixture = try FileStoreFixture()
        try fixture.store.begin(fileStoreRecord(id: FileStoreIDs.first))
        let heartbeat = fileStoreDate("2026-10-02T14:00:15Z")

        try fixture.store.heartbeat(activityID: FileStoreIDs.first, at: heartbeat)

        let record = try decodedRecord(at: fixture.activeURL(FileStoreIDs.first))
        XCTAssertEqual(record.heartbeatAt, heartbeat)
        XCTAssertEqual(record.expiresAt, heartbeat.addingTimeInterval(45))
        XCTAssertEqual(record.state, .active)
        XCTAssertNil(record.endedAt)
        XCTAssertNil(record.outcome)
    }

    func testEndPublishesRecentBeforeRemovingActive() throws {
        let fixture = try FileStoreFixture()
        try fixture.store.begin(fileStoreRecord(id: FileStoreIDs.first))
        let endedAt = fileStoreDate("2026-10-02T14:00:20Z")

        try fixture.store.end(activityID: FileStoreIDs.first, outcome: .success, at: endedAt)

        XCTAssertFalse(FileManager.default.fileExists(atPath: fixture.activeURL(FileStoreIDs.first).path))
        let record = try decodedRecord(at: fixture.recentURL(FileStoreIDs.first))
        XCTAssertEqual(record.state, .ended)
        XCTAssertEqual(record.endedAt, endedAt)
        XCTAssertEqual(record.outcome, .success)
        XCTAssertEqual(record.expiresAt, endedAt.addingTimeInterval(24 * 60 * 60))
        XCTAssertGreaterThanOrEqual(fixture.instrumentation.syncedDirectories, 3)
    }

    func testRefusesSymlinkAndExistingMismatchedActivityWithoutFollowingTarget() throws {
        let fixture = try FileStoreFixture()
        try fixture.store.begin(fileStoreRecord(id: FileStoreIDs.second))
        try FileManager.default.removeItem(at: fixture.activeURL(FileStoreIDs.second))
        let target = fixture.root.appendingPathComponent("outside.json")
        let sentinel = Data("do-not-touch".utf8)
        XCTAssertTrue(FileManager.default.createFile(
            atPath: target.path,
            contents: sentinel,
            attributes: [.posixPermissions: 0o600]
        ))
        try FileManager.default.createSymbolicLink(
            at: fixture.activeURL(FileStoreIDs.first),
            withDestinationURL: target
        )

        XCTAssertThrowsError(try fixture.store.begin(fileStoreRecord(id: FileStoreIDs.first)))
        XCTAssertEqual(try Data(contentsOf: target), sentinel)

        try FileManager.default.removeItem(at: fixture.activeURL(FileStoreIDs.first))
        try fixture.store.begin(fileStoreRecord(id: FileStoreIDs.first))
        XCTAssertThrowsError(try fixture.store.begin(fileStoreRecord(
            id: FileStoreIDs.first,
            sessionID: FileStoreIDs.otherSession
        )))
    }

    func testFailedPublicationCleansUniqueTemporaryFileAndKeepsPriorActiveRecord() throws {
        let instrumentation = FileStoreInstrumentation()
        let fixture = try FileStoreFixture(
            instrumentation: instrumentation,
            shouldPublish: { operation in operation != .heartbeat }
        )
        let original = fileStoreRecord(id: FileStoreIDs.first)
        try fixture.store.begin(original)

        XCTAssertThrowsError(try fixture.store.heartbeat(
            activityID: FileStoreIDs.first,
            at: fileStoreDate("2026-10-02T14:00:15Z")
        ))

        XCTAssertEqual(try decodedRecord(at: fixture.activeURL(FileStoreIDs.first)), original)
        let names = try FileManager.default.contentsOfDirectory(atPath: fixture.activeDirectory.path)
        XCTAssertEqual(names, ["\(FileStoreIDs.first.uuidString).json"])
    }

    func testCompareAndSwapRejectsActiveRecordChangedBeforeHeartbeatPublication() throws {
        let instrumentation = FileStoreInstrumentation()
        let tamper = FileStoreTamper()
        let fixture = try FileStoreFixture(
            instrumentation: instrumentation,
            beforePublish: { operation in
                try tamper.replaceRecordIfHeartbeat(operation)
            }
        )
        tamper.url = fixture.activeURL(FileStoreIDs.first)
        try fixture.store.begin(fileStoreRecord(id: FileStoreIDs.first))

        XCTAssertThrowsError(try fixture.store.heartbeat(
            activityID: FileStoreIDs.first,
            at: fileStoreDate("2026-10-02T14:00:15Z")
        ))
    }

    func testConcurrentDistinctBeginsRemainCompleteAndIndependent() throws {
        let fixture = try FileStoreFixture()
        let queue = DispatchQueue(label: "file-store-test", attributes: .concurrent)
        let group = DispatchGroup()
        let failures = LockedFileStoreFailures()
        for id in [FileStoreIDs.first, FileStoreIDs.second] {
            group.enter()
            queue.async {
                defer { group.leave() }
                do { try fixture.store.begin(fileStoreRecord(id: id)) }
                catch { failures.append(error) }
            }
        }
        XCTAssertEqual(group.wait(timeout: .now() + 2), .success)
        XCTAssertTrue(failures.values.isEmpty)
        XCTAssertEqual(try decodedRecord(at: fixture.activeURL(FileStoreIDs.first)).activityID, FileStoreIDs.first)
        XCTAssertEqual(try decodedRecord(at: fixture.activeURL(FileStoreIDs.second)).activityID, FileStoreIDs.second)
    }
}

private final class FileStoreFixture {
    let root: URL
    let instrumentation: FileStoreInstrumentation
    let store: SecureAIActivityFileStore

    init(
        instrumentation: FileStoreInstrumentation = .init(),
        shouldPublish: @escaping @Sendable (AIActivityFileStoreOperation) -> Bool = { _ in true },
        beforePublish: @escaping @Sendable (AIActivityFileStoreOperation) throws -> Void = { _ in }
    ) throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ai-activity-store-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(
            at: root,
            withIntermediateDirectories: false,
            attributes: [.posixPermissions: 0o700]
        )
        self.instrumentation = instrumentation
        store = SecureAIActivityFileStore(
            containerURL: root,
            instrumentation: instrumentation.hooks,
            shouldPublish: shouldPublish,
            beforePublish: beforePublish
        )
    }

    deinit { try? FileManager.default.removeItem(at: root) }

    var aiActivityDirectory: URL { root.appendingPathComponent("AIActivity", isDirectory: true) }
    var v2Directory: URL { aiActivityDirectory.appendingPathComponent("v2", isDirectory: true) }
    var activeDirectory: URL { v2Directory.appendingPathComponent("active", isDirectory: true) }
    var recentDirectory: URL { v2Directory.appendingPathComponent("recent", isDirectory: true) }
    func activeURL(_ id: UUID) -> URL { activeDirectory.appendingPathComponent("\(id.uuidString).json") }
    func recentURL(_ id: UUID) -> URL { recentDirectory.appendingPathComponent("\(id.uuidString).json") }
}

private final class FileStoreInstrumentation: @unchecked Sendable {
    private let lock = NSLock()
    private var syncCount = 0

    var hooks: AIActivityFileStoreInstrumentation {
        .init(didSynchronizeDirectory: { [weak self] in
            self?.lock.withLock { self?.syncCount += 1 }
        })
    }

    var syncedDirectories: Int { lock.withLock { syncCount } }
}

private final class LockedFileStoreFailures: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: [Error] = []
    func append(_ error: Error) { lock.withLock { stored.append(error) } }
    var values: [Error] { lock.withLock { stored } }
}

private final class FileStoreTamper: @unchecked Sendable {
    private let lock = NSLock()
    private var storedURL: URL?

    var url: URL? {
        get { lock.withLock { storedURL } }
        set { lock.withLock { storedURL = newValue } }
    }

    func replaceRecordIfHeartbeat(_ operation: AIActivityFileStoreOperation) throws {
        guard operation == .heartbeat, let url else { return }
        try Data("changed".utf8).write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
}

private enum FileStoreIDs {
    static let first = UUID(uuidString: "22222222-2222-4222-8222-222222222222")!
    static let second = UUID(uuidString: "55555555-5555-4555-8555-555555555555")!
    static let session = UUID(uuidString: "33333333-3333-4333-8333-333333333333")!
    static let otherSession = UUID(uuidString: "88888888-8888-4888-8888-888888888888")!
}

private func fileStoreRecord(
    id: UUID,
    sessionID: UUID = FileStoreIDs.session
) -> AIActivityRecord {
    AIActivityRecord(
        schemaVersion: 2,
        activityID: id,
        sessionID: sessionID,
        producerID: RoundtableProducerProfile.producerID,
        producerRole: .orchestrator,
        platform: .macos,
        participant: .gemma,
        participantRole: .strategicArchitectSynthesizer,
        phase: .answer,
        stage: .generation,
        runtimeFamily: .llamaCpp,
        runtimeIdentifier: .gemma4_26BA4BQ8,
        route: .onDeviceLoopback,
        runtimePID: 43_210,
        runtimeStartedAt: fileStoreDate("2026-10-02T13:59:50Z"),
        state: .active,
        startedAt: fileStoreDate("2026-10-02T13:59:55Z"),
        heartbeatAt: fileStoreDate("2026-10-02T14:00:00Z"),
        expiresAt: fileStoreDate("2026-10-02T14:00:45Z"),
        endedAt: nil,
        outcome: nil,
        evidence: .participatingAppReported
    )
}

private func decodedRecord(at url: URL) throws -> AIActivityRecord {
    try AIActivityDecoder().decode(
        Data(contentsOf: url),
        now: fileStoreDate("2026-10-02T14:01:00Z")
    ).get()
}

private func permissions(at url: URL) throws -> Int {
    let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
    return (attributes[.posixPermissions] as? NSNumber)?.intValue ?? -1
}

private func fileStoreDate(_ value: String) -> Date {
    ISO8601DateFormatter().date(from: value)!
}
