import Darwin
import Foundation
import XCTest
@testable import AI_Neural_Gauge

final class AIActivityLedgerReaderTests: XCTestCase {
    private let now = activityDate("2026-10-02T14:00:15Z")

    func testMissingContainerIsNotConfiguredAndMissingLedgerIsUnavailable() async throws {
        let missing = AIActivityLedgerReader(containerLocator: InjectedAIActivityContainer(url: nil))
        let missingSnapshot = await missing.read(now: now)
        XCTAssertEqual(missingSnapshot, .notConfigured)

        let root = try makeDirectory(named: "empty")
        let reader = AIActivityLedgerReader(containerLocator: InjectedAIActivityContainer(url: root))
        let unavailableSnapshot = await reader.read(now: now)
        XCTAssertEqual(unavailableSnapshot, .unavailable)
    }

    func testReadsActiveAndRecentWithDeterministicOrderingAndAggregateState() async throws {
        let ledger = try TemporaryAIActivityLedger()
        try ledger.write(.active, id: ActivityIDs.second, replacing: [
            "activity_id": ActivityIDs.second.uuidString.lowercased(),
            "started_at": "2026-10-02T14:00:02Z",
            "heartbeat_at": "2026-10-02T14:00:10Z",
            "expires_at": "2026-10-02T14:00:55Z"
        ])
        try ledger.write(.active, id: ActivityIDs.first)
        try ledger.write(.recent, id: ActivityIDs.third, replacing: endedFields(
            endedAt: "2026-10-02T13:59:00Z",
            expiresAt: "2026-10-03T13:59:00Z"
        ))
        try ledger.write(.recent, id: ActivityIDs.fourth, replacing: endedFields(
            endedAt: "2026-10-02T14:00:00Z",
            expiresAt: "2026-10-03T14:00:00Z"
        ))

        let snapshot = await ledger.reader.read(now: now)

        XCTAssertEqual(snapshot.active.map(\.activityID), [ActivityIDs.first, ActivityIDs.second])
        XCTAssertEqual(snapshot.recent.map(\.activityID), [ActivityIDs.fourth, ActivityIDs.third])
        XCTAssertEqual(snapshot.state, .available(activeCount: 2, recentCount: 2, rejectedCount: 0))
        XCTAssertEqual(snapshot.rejectedCount, 0)
    }

    func testExpiredActiveIsPreservedAsReporterExpiryWhileExpiredRecentIsDropped() async throws {
        let ledger = try TemporaryAIActivityLedger()
        try ledger.write(.active, id: ActivityIDs.first, replacing: [
            "runtime_started_at": "2026-10-02T13:58:50Z",
            "started_at": "2026-10-02T13:58:55Z",
            "heartbeat_at": "2026-10-02T13:59:00Z",
            "expires_at": "2026-10-02T13:59:45Z"
        ])
        try ledger.write(.recent, id: ActivityIDs.second, replacing: endedFields(
            endedAt: "2026-10-01T14:00:00Z",
            expiresAt: "2026-10-02T14:00:00Z"
        ))

        let snapshot = await ledger.reader.read(now: now)

        XCTAssertTrue(snapshot.active.isEmpty)
        XCTAssertTrue(snapshot.recent.isEmpty)
        XCTAssertEqual(snapshot.expired.map(\.activityID), [ActivityIDs.first])
        XCTAssertEqual(snapshot.state, .available(activeCount: 0, recentCount: 1, rejectedCount: 0))
    }

    func testExpiredActiveOlderThanRecentRetentionIsDropped() async throws {
        let ledger = try TemporaryAIActivityLedger()
        try ledger.write(.active, id: ActivityIDs.first, replacing: [
            "runtime_started_at": "2026-09-30T13:58:50Z",
            "started_at": "2026-09-30T13:58:55Z",
            "heartbeat_at": "2026-09-30T13:59:00Z",
            "expires_at": "2026-09-30T13:59:45Z"
        ])

        let snapshot = await ledger.reader.read(now: now)

        XCTAssertTrue(snapshot.expired.isEmpty)
        XCTAssertEqual(snapshot.state, .available(activeCount: 0, recentCount: 0, rejectedCount: 0))
    }

    func testRejectsNonUUIDPartialOversizedSymlinkNonregularAndWrongModeFiles() async throws {
        let ledger = try TemporaryAIActivityLedger()
        try ledger.writeRaw(Data("{".utf8), directory: .active, name: "partial.tmp", permissions: 0o600)
        try ledger.writeRaw(Data("{}".utf8), directory: .active, name: "not-a-uuid.json", permissions: 0o600)
        try ledger.writeRaw(
            Data(repeating: 0x20, count: AIActivityDecoder.maximumRecordBytes + 1),
            directory: .active,
            name: "\(ActivityIDs.first.uuidString).json",
            permissions: 0o600
        )
        try ledger.write(.active, id: ActivityIDs.second, permissions: 0o644)
        try FileManager.default.createDirectory(
            at: ledger.url(.active, name: "\(ActivityIDs.third.uuidString).json"),
            withIntermediateDirectories: false,
            attributes: [.posixPermissions: 0o600]
        )
        let external = ledger.root.appendingPathComponent("outside.json")
        try ledger.writeData(canonicalActivityData(), to: external, permissions: 0o600)
        try FileManager.default.createSymbolicLink(
            at: ledger.url(.active, name: "\(ActivityIDs.fourth.uuidString).json"),
            withDestinationURL: external
        )

        let snapshot = await ledger.reader.read(now: now)

        XCTAssertTrue(snapshot.active.isEmpty)
        XCTAssertEqual(snapshot.rejectedCount, 6)
        XCTAssertEqual(snapshot.state, .available(activeCount: 0, recentCount: 0, rejectedCount: 6))
    }

    func testWrongDirectoryPermissionsFailClosed() async throws {
        let ledger = try TemporaryAIActivityLedger()
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o755],
            ofItemAtPath: ledger.activeDirectory.path
        )

        let snapshot = await ledger.reader.read(now: now)
        XCTAssertEqual(snapshot, .unavailable)
    }

    func testWrongFileAndDirectoryOwnershipFailClosed() async throws {
        let ledger = try TemporaryAIActivityLedger()
        try ledger.write(.active, id: ActivityIDs.first)
        let wrongFileOwner = AIActivityLedgerReader(
            containerLocator: InjectedAIActivityContainer(url: ledger.root),
            expectedFileOwnerID: geteuid() &+ 1
        )
        let fileSnapshot = await wrongFileOwner.read(now: now)
        XCTAssertEqual(fileSnapshot.rejectedCount, 1)
        XCTAssertTrue(fileSnapshot.active.isEmpty)

        let wrongDirectoryOwner = AIActivityLedgerReader(
            containerLocator: InjectedAIActivityContainer(url: ledger.root),
            expectedDirectoryOwnerID: geteuid() &+ 1
        )
        let directorySnapshot = await wrongDirectoryOwner.read(now: now)
        XCTAssertEqual(directorySnapshot, .unavailable)
    }

    func testCorruptV2DoesNotReadOrMutateValidV1Fixture() async throws {
        let ledger = try TemporaryAIActivityLedger()
        try ledger.writeRaw(Data("not-json".utf8), directory: .active, name: "\(ActivityIDs.first.uuidString).json")
        let v1Directory = ledger.root
            .appendingPathComponent("LocalAIActivity/v1/active", isDirectory: true)
        try FileManager.default.createDirectory(
            at: v1Directory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        let v1URL = v1Directory.appendingPathComponent("44444444-4444-4444-8444-444444444444.json")
        let v1FixtureURL = try XCTUnwrap(Bundle(for: Self.self).url(
            forResource: "localocr-foundation-models-active",
            withExtension: "json"
        ))
        let v1Data = try Data(contentsOf: v1FixtureURL)
        try ledger.writeData(v1Data, to: v1URL, permissions: 0o600)

        let snapshot = await ledger.reader.read(now: now)

        XCTAssertTrue(snapshot.active.isEmpty)
        XCTAssertEqual(snapshot.rejectedCount, 1)
        XCTAssertEqual(try Data(contentsOf: v1URL), v1Data)
    }

    func testSourceControllerDisableNeverInvokesReaderOrV1State() async {
        let reader = CountingAIActivityReader(snapshot: .notConfigured)
        let controller = AIActivitySourceController(reader: reader, enabled: false)

        let snapshot = await controller.sample(now: now)
        let readCount = await reader.readCount
        XCTAssertEqual(snapshot, .disabled)
        XCTAssertEqual(readCount, 0)
    }
}

private actor CountingAIActivityReader: AIActivityLedgerReading {
    private(set) var readCount = 0
    let snapshot: AIActivityLedgerSnapshot

    init(snapshot: AIActivityLedgerSnapshot) { self.snapshot = snapshot }

    func read(now: Date) async -> AIActivityLedgerSnapshot {
        readCount += 1
        return snapshot
    }
}

private struct InjectedAIActivityContainer: AIActivityContainerLocating {
    let url: URL?

    func containerURL() throws -> URL {
        guard let url else { throw AIActivityContainerError.notConfigured }
        return url
    }
}

private enum ActivityLedgerDirectory { case active, recent }

private final class TemporaryAIActivityLedger {
    let root: URL
    let activeDirectory: URL
    let recentDirectory: URL

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ai-activity-ledger-\(UUID().uuidString)", isDirectory: true)
        activeDirectory = root.appendingPathComponent("AIActivity/v2/active", isDirectory: true)
        recentDirectory = root.appendingPathComponent("AIActivity/v2/recent", isDirectory: true)
        try FileManager.default.createDirectory(
            at: activeDirectory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        try FileManager.default.createDirectory(
            at: recentDirectory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        try secureDirectories(from: root, through: recentDirectory)
    }

    deinit { try? FileManager.default.removeItem(at: root) }

    var reader: AIActivityLedgerReader {
        AIActivityLedgerReader(containerLocator: InjectedAIActivityContainer(url: root))
    }

    func write(
        _ directory: ActivityLedgerDirectory,
        id: UUID,
        replacing: [String: Any] = [:],
        permissions: Int = 0o600
    ) throws {
        var object = try JSONSerialization.jsonObject(with: canonicalActivityData()) as! [String: Any]
        object["activity_id"] = id.uuidString.lowercased()
        replacing.forEach { object[$0.key] = $0.value }
        try writeData(
            try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]),
            to: url(directory, name: "\(id.uuidString).json"),
            permissions: permissions
        )
    }

    func writeRaw(
        _ data: Data,
        directory: ActivityLedgerDirectory,
        name: String,
        permissions: Int = 0o600
    ) throws {
        try writeData(data, to: url(directory, name: name), permissions: permissions)
    }

    func writeData(_ data: Data, to url: URL, permissions: Int) throws {
        XCTAssertTrue(FileManager.default.createFile(
            atPath: url.path,
            contents: data,
            attributes: [.posixPermissions: permissions]
        ))
    }

    func url(_ directory: ActivityLedgerDirectory, name: String) -> URL {
        (directory == .active ? activeDirectory : recentDirectory).appendingPathComponent(name)
    }

    private func secureDirectories(from root: URL, through leaf: URL) throws {
        var url = leaf
        while url.path.hasPrefix(root.path) {
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
            if url == root { break }
            url.deleteLastPathComponent()
        }
    }
}

private enum ActivityIDs {
    static let first = UUID(uuidString: "22222222-2222-4222-8222-222222222222")!
    static let second = UUID(uuidString: "55555555-5555-4555-8555-555555555555")!
    static let third = UUID(uuidString: "66666666-6666-4666-8666-666666666666")!
    static let fourth = UUID(uuidString: "77777777-7777-4777-8777-777777777777")!
}

private func canonicalActivityData() -> Data {
    Data("""
    {"activity_id":"22222222-2222-4222-8222-222222222222","ended_at":null,"evidence":"participating_app_reported","expires_at":"2026-10-02T14:00:45Z","heartbeat_at":"2026-10-02T14:00:00Z","outcome":null,"participant":"gemma","participant_role":"strategic_architect_synthesizer","phase":"answer","platform":"macos","producer_id":"com.rayconsulting.ai-roundtable","producer_role":"orchestrator","route":"on_device_loopback","runtime_family":"llama_cpp","runtime_identifier":"gemma_4_26b_a4b_q8","runtime_pid":43210,"runtime_started_at":"2026-10-02T13:59:50Z","schema_version":2,"session_id":"33333333-3333-4333-8333-333333333333","stage":"generation","started_at":"2026-10-02T13:59:55Z","state":"active"}
    """.utf8)
}

private func endedFields(endedAt: String, expiresAt: String) -> [String: Any] {
    let formatter = ISO8601DateFormatter()
    let end = formatter.date(from: endedAt)!
    return [
        "state": "ended",
        "ended_at": endedAt,
        "outcome": "success",
        "runtime_started_at": formatter.string(from: end.addingTimeInterval(-10)),
        "started_at": formatter.string(from: end.addingTimeInterval(-5)),
        "heartbeat_at": endedAt,
        "expires_at": expiresAt
    ]
}

private func activityDate(_ value: String) -> Date {
    ISO8601DateFormatter().date(from: value)!
}

private func makeDirectory(named name: String) throws -> URL {
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("\(name)-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(
        at: url,
        withIntermediateDirectories: false,
        attributes: [.posixPermissions: 0o700]
    )
    return url
}
