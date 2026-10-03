import Foundation
import XCTest
@testable import AI_Neural_Gauge

final class ReporterSessionTests: XCTestCase {
    func testSessionsAndConcurrentActivitiesUseUniqueGeneratedIDs() async throws {
        let fixture = ReporterSessionFixture()
        let sessionID = await fixture.session.start()
        let firstRequest = fixture.beginRequest(sessionID: sessionID, participant: .gemma)
        let secondRequest = fixture.beginRequest(sessionID: sessionID, participant: .gptOSS)
        let session = fixture.session
        async let first = session.begin(firstRequest)
        async let second = session.begin(secondRequest)
        let firstID = try await first
        let secondID = try await second
        let activityIDs = Set([firstID, secondID])

        XCTAssertEqual(activityIDs.count, 2)
        let openCount = await fixture.session.openActivityCount
        XCTAssertEqual(openCount, 2)
        XCTAssertEqual(fixture.writer.begunRecords.count, 2)

        let another = ReporterSessionFixture()
        let anotherSessionID = await another.session.start()
        XCTAssertNotEqual(anotherSessionID, sessionID)
    }

    func testHeartbeatRenewsAtFifteenSecondsWithExactFortyFiveSecondExpiry() async throws {
        let fixture = ReporterSessionFixture()
        let sessionID = await fixture.session.start()
        let activityID = try await fixture.session.begin(fixture.beginRequest(sessionID: sessionID))
        fixture.clock.now = fixture.clock.now.addingTimeInterval(15)

        await fixture.scheduler.fireAll()

        let heartbeat = try XCTUnwrap(fixture.writer.heartbeats.last)
        XCTAssertEqual(heartbeat.activityID, activityID)
        XCTAssertEqual(heartbeat.at, fixture.clock.now)
        let initial = try XCTUnwrap(fixture.writer.begunRecords.first)
        XCTAssertEqual(initial.expiresAt, initial.heartbeatAt.addingTimeInterval(45))
        XCTAssertEqual(fixture.scheduler.intervals, [15])
    }

    func testAllOutcomesEndAndDuplicateOrUnknownEndFailClosed() async throws {
        for outcome in [AIActivityOutcome.success, .failure, .cancelled] {
            let fixture = ReporterSessionFixture()
            let sessionID = await fixture.session.start()
            let activityID = try await fixture.session.begin(fixture.beginRequest(sessionID: sessionID))

            try await fixture.session.end(activityID: activityID, outcome: outcome)

            XCTAssertEqual(fixture.writer.ends.last?.outcome, outcome)
            await XCTAssertThrowsAsyncError {
                try await fixture.session.end(activityID: activityID, outcome: outcome)
            }
            await XCTAssertThrowsAsyncError {
                try await fixture.session.end(activityID: UUID(), outcome: outcome)
            }
        }
    }

    func testHeartbeatFailureIsIsolatedToOneActivity() async throws {
        let fixture = ReporterSessionFixture()
        let sessionID = await fixture.session.start()
        let first = try await fixture.session.begin(fixture.beginRequest(sessionID: sessionID, participant: .gemma))
        let second = try await fixture.session.begin(fixture.beginRequest(sessionID: sessionID, participant: .gptOSS))
        fixture.writer.failHeartbeatIDs = [first]

        await fixture.scheduler.fireAll()

        let failureCount = await fixture.session.heartbeatFailureCount
        let openCount = await fixture.session.openActivityCount
        XCTAssertEqual(failureCount, 1)
        XCTAssertTrue(fixture.writer.heartbeats.contains { $0.activityID == second })
        XCTAssertEqual(openCount, 2)
    }

    func testOrderlyShutdownRefusesOpenOperationsUntilEnded() async throws {
        let fixture = ReporterSessionFixture()
        let sessionID = await fixture.session.start()
        let activityID = try await fixture.session.begin(fixture.beginRequest(sessionID: sessionID))

        await fixture.session.shutdown(reason: .orderly)
        let refusedShutdown = await fixture.session.isShutdown
        let refusedOpenCount = await fixture.session.openActivityCount
        XCTAssertFalse(refusedShutdown)
        XCTAssertEqual(refusedOpenCount, 1)

        try await fixture.session.end(activityID: activityID, outcome: .success)
        await fixture.session.shutdown(reason: .orderly)
        let completedShutdown = await fixture.session.isShutdown
        XCTAssertTrue(completedShutdown)
    }

    func testEOFEndsOpenActivitiesAsFailureAndInterruptAsCancelled() async throws {
        for (reason, expected) in [(ReporterShutdownReason.eof, AIActivityOutcome.failure), (.interrupt, .cancelled)] {
            let fixture = ReporterSessionFixture()
            let sessionID = await fixture.session.start()
            _ = try await fixture.session.begin(fixture.beginRequest(sessionID: sessionID))

            await fixture.session.shutdown(reason: reason)

            XCTAssertEqual(fixture.writer.ends.last?.outcome, expected)
            let openCount = await fixture.session.openActivityCount
            let isShutdown = await fixture.session.isShutdown
            XCTAssertEqual(openCount, 0)
            XCTAssertTrue(isShutdown)
        }
    }

    func testWriterFailureDoesNotOpenActivityAndDoubleShutdownIsIdempotent() async throws {
        let fixture = ReporterSessionFixture()
        fixture.writer.failBegin = true
        let sessionID = await fixture.session.start()

        await XCTAssertThrowsAsyncError {
            try await fixture.session.begin(fixture.beginRequest(sessionID: sessionID))
        }
        let openCount = await fixture.session.openActivityCount
        XCTAssertEqual(openCount, 0)
        await fixture.session.shutdown(reason: .eof)
        await fixture.session.shutdown(reason: .interrupt)
        let isShutdown = await fixture.session.isShutdown
        XCTAssertTrue(isShutdown)
        XCTAssertTrue(fixture.writer.ends.isEmpty)
    }

    func testProtocolErrorResponseDoesNotPoisonFollowingValidRequest() async throws {
        let fixture = ReporterSessionFixture()
        let sessionID = await fixture.session.start()
        let activityID = try await fixture.session.begin(fixture.beginRequest(sessionID: sessionID))
        let bad = ReporterRequest.end(.init(requestID: UUID(), activityID: UUID(), outcome: .success))

        let response = await fixture.session.handle(bad)
        try await fixture.session.end(activityID: activityID, outcome: .success)

        XCTAssertEqual(response.status, .error)
        XCTAssertEqual(response.errorCode, .invalidState)
        XCTAssertEqual(fixture.writer.ends.last?.activityID, activityID)
    }

    func testShutdownWriterFailureIsolatedAndOtherActivityStillCloses() async throws {
        let fixture = ReporterSessionFixture()
        let sessionID = await fixture.session.start()
        let first = try await fixture.session.begin(fixture.beginRequest(sessionID: sessionID, participant: .gemma))
        let second = try await fixture.session.begin(fixture.beginRequest(sessionID: sessionID, participant: .gptOSS))
        fixture.writer.failEndIDs = [first]

        await fixture.session.shutdown(reason: .eof)

        XCTAssertTrue(fixture.writer.ends.contains { $0.activityID == second && $0.outcome == .failure })
        let openCount = await fixture.session.openActivityCount
        let isShutdown = await fixture.session.isShutdown
        XCTAssertEqual(openCount, 0)
        XCTAssertTrue(isShutdown)
    }
}

private final class ReporterSessionFixture {
    let clock = MutableReporterClock(now: reporterDate("2026-10-02T14:00:00Z"))
    let scheduler = ManualHeartbeatScheduler()
    let writer = RecordingActivityFileStore()
    let activityIDs = LockedUUIDSequence()
    let sessionIDs = LockedUUIDSequence()
    lazy var session = ReporterSession(
        writer: writer,
        factory: RoundtableRecordFactory(
            resolver: ReporterIdentityResolver(),
            activityID: { [activityIDs] in activityIDs.next() }
        ),
        clock: clock,
        scheduler: scheduler,
        sessionID: { [sessionIDs] in sessionIDs.next() }
    )

    func beginRequest(
        sessionID: UUID,
        participant: RoundtableParticipant = .gemma
    ) -> ReporterBeginRequest {
        .init(
            requestID: UUID(), sessionID: sessionID, participant: participant,
            phase: .answer, stage: .generation, runtimePID: 43_210, loopbackPort: 54_321
        )
    }
}

private struct ReporterIdentityResolver: RuntimeProcessIdentityResolving {
    func resolve(pid: pid_t) throws -> RuntimeProcessIdentity {
        .init(executableBasename: "llama-server", startedAt: reporterDate("2026-10-02T13:59:50Z"))
    }
}

private final class MutableReporterClock: ReporterClock, @unchecked Sendable {
    private let lock = NSLock()
    private var value: Date
    init(now: Date) { value = now }
    var now: Date {
        get { lock.withLock { value } }
        set { lock.withLock { value = newValue } }
    }
}

private final class ManualHeartbeatScheduler: HeartbeatScheduling, @unchecked Sendable {
    private let lock = NSLock()
    private var tasks: [UUID: @Sendable () async -> Void] = [:]
    private(set) var intervals: [TimeInterval] = []

    func schedule(
        every interval: TimeInterval,
        operation: @escaping @Sendable () async -> Void
    ) -> any HeartbeatCancellation {
        let id = UUID()
        lock.withLock { intervals.append(interval); tasks[id] = operation }
        return ManualCancellation { [weak self] in self?.lock.withLock { self?.tasks[id] = nil } }
    }

    func fireAll() async {
        let current = lock.withLock { Array(tasks.values) }
        for task in current { await task() }
    }
}

private final class ManualCancellation: HeartbeatCancellation, @unchecked Sendable {
    let action: @Sendable () -> Void
    init(action: @escaping @Sendable () -> Void) { self.action = action }
    func cancel() { action() }
}

private final class RecordingActivityFileStore: AIActivityFileStoring, @unchecked Sendable {
    struct Heartbeat: Equatable { let activityID: UUID; let at: Date }
    struct End: Equatable { let activityID: UUID; let outcome: AIActivityOutcome; let at: Date }
    private let lock = NSLock()
    private var storedBegins: [AIActivityRecord] = []
    private var storedHeartbeats: [Heartbeat] = []
    private var storedEnds: [End] = []
    var failBegin = false
    var failHeartbeatIDs = Set<UUID>()
    var failEndIDs = Set<UUID>()
    var begunRecords: [AIActivityRecord] { lock.withLock { storedBegins } }
    var heartbeats: [Heartbeat] { lock.withLock { storedHeartbeats } }
    var ends: [End] { lock.withLock { storedEnds } }

    func begin(_ record: AIActivityRecord) throws {
        try lock.withLock {
            if failBegin { throw ReporterSessionTestError.injected }
            storedBegins.append(record)
        }
    }
    func heartbeat(activityID: UUID, at: Date) throws {
        try lock.withLock {
            if failHeartbeatIDs.contains(activityID) { throw ReporterSessionTestError.injected }
            storedHeartbeats.append(.init(activityID: activityID, at: at))
        }
    }
    func end(activityID: UUID, outcome: AIActivityOutcome, at: Date) throws {
        try lock.withLock {
            if failEndIDs.contains(activityID) { throw ReporterSessionTestError.injected }
            storedEnds.append(.init(activityID: activityID, outcome: outcome, at: at))
        }
    }
}

private final class LockedUUIDSequence: @unchecked Sendable {
    private let lock = NSLock()
    func next() -> UUID { lock.withLock { UUID() } }
}

private enum ReporterSessionTestError: Error { case injected }
private func reporterDate(_ value: String) -> Date { ISO8601DateFormatter().date(from: value)! }

private func XCTAssertThrowsAsyncError(
    _ expression: () async throws -> Void,
    file: StaticString = #filePath,
    line: UInt = #line
) async {
    do {
        try await expression()
        XCTFail("Expected error", file: file, line: line)
    } catch {}
}
