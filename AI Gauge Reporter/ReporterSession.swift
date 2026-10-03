import Foundation

protocol ReporterClock: Sendable {
    var now: Date { get }
}

protocol HeartbeatCancellation: Sendable {
    func cancel()
}

protocol HeartbeatScheduling: Sendable {
    func schedule(
        every interval: TimeInterval,
        operation: @escaping @Sendable () async -> Void
    ) -> any HeartbeatCancellation
}

enum ReporterShutdownReason: Sendable {
    case orderly
    case eof
    case interrupt
}

enum ReporterSessionError: Error, Equatable, Sendable {
    case alreadyStarted
    case notStarted
    case sessionMismatch
    case shutdown
    case unknownActivity
}

actor ReporterSession {
    private let writer: any AIActivityFileStoring
    private let factory: RoundtableRecordFactory
    private let clock: any ReporterClock
    private let scheduler: any HeartbeatScheduling
    private let sessionIDGenerator: @Sendable () -> UUID
    private var currentSessionID: UUID?
    private var activities: [UUID: any HeartbeatCancellation] = [:]
    private var shutdownComplete = false
    private(set) var heartbeatFailureCount = 0

    init(
        writer: any AIActivityFileStoring,
        factory: RoundtableRecordFactory,
        clock: any ReporterClock,
        scheduler: any HeartbeatScheduling,
        sessionID: @escaping @Sendable () -> UUID = UUID.init
    ) {
        self.writer = writer
        self.factory = factory
        self.clock = clock
        self.scheduler = scheduler
        self.sessionIDGenerator = sessionID
    }

    var openActivityCount: Int { activities.count }
    var isShutdown: Bool { shutdownComplete }

    func start() -> UUID {
        if let currentSessionID { return currentSessionID }
        let id = sessionIDGenerator()
        currentSessionID = id
        return id
    }

    func begin(_ request: ReporterBeginRequest) async throws -> UUID {
        guard !shutdownComplete else { throw ReporterSessionError.shutdown }
        guard let currentSessionID else { throw ReporterSessionError.notStarted }
        guard request.sessionID == currentSessionID else { throw ReporterSessionError.sessionMismatch }
        let record = try factory.makeBeginRecord(
            participant: request.participant,
            phase: request.phase,
            stage: request.stage,
            runtimePID: request.runtimePID,
            loopbackPort: request.loopbackPort,
            sessionID: currentSessionID,
            now: clock.now
        )
        try writer.begin(record)
        let activityID = record.activityID
        let cancellation = scheduler.schedule(every: 15) { [weak self] in
            await self?.performHeartbeat(activityID: activityID)
        }
        activities[activityID] = cancellation
        return activityID
    }

    func end(activityID: UUID, outcome: AIActivityOutcome) async throws {
        guard !shutdownComplete else { throw ReporterSessionError.shutdown }
        guard let cancellation = activities[activityID] else {
            throw ReporterSessionError.unknownActivity
        }
        try writer.end(activityID: activityID, outcome: outcome, at: clock.now)
        cancellation.cancel()
        activities[activityID] = nil
    }

    func shutdown(reason: ReporterShutdownReason) async {
        guard !shutdownComplete else { return }
        if reason == .orderly, !activities.isEmpty { return }

        let outcome: AIActivityOutcome = reason == .interrupt ? .cancelled : .failure
        for (activityID, cancellation) in activities {
            cancellation.cancel()
            try? writer.end(activityID: activityID, outcome: outcome, at: clock.now)
        }
        activities.removeAll()
        shutdownComplete = true
    }

    func handle(_ request: ReporterRequest) async -> ReporterResponse {
        do {
            switch request {
            case let .startSession(requestID):
                guard currentSessionID == nil, !shutdownComplete else {
                    return .failure(requestID: requestID, code: .invalidState)
                }
                return .success(requestID: requestID, sessionID: start())
            case let .begin(beginRequest):
                let activityID = try await begin(beginRequest)
                return .success(requestID: beginRequest.requestID, activityID: activityID)
            case let .end(endRequest):
                try await end(activityID: endRequest.activityID, outcome: endRequest.outcome)
                return .success(requestID: endRequest.requestID)
            case let .shutdown(requestID):
                await shutdown(reason: .orderly)
                return shutdownComplete
                    ? .success(requestID: requestID)
                    : .failure(requestID: requestID, code: .invalidState)
            }
        } catch let error as RoundtableRecordFactoryError {
            return .failure(
                requestID: request.requestID,
                code: error == .invalidLocalRuntime ? .runtimeRejected : .invalidRequest
            )
        } catch is ReporterSessionError {
            return .failure(requestID: request.requestID, code: .invalidState)
        } catch {
            return .failure(requestID: request.requestID, code: .writeFailed)
        }
    }

    private func performHeartbeat(activityID: UUID) {
        guard activities[activityID] != nil else { return }
        do {
            try writer.heartbeat(activityID: activityID, at: clock.now)
        } catch {
            heartbeatFailureCount += 1
        }
    }
}

struct SystemReporterClock: ReporterClock {
    var now: Date { Date() }
}

final class TaskHeartbeatScheduler: HeartbeatScheduling, @unchecked Sendable {
    func schedule(
        every interval: TimeInterval,
        operation: @escaping @Sendable () async -> Void
    ) -> any HeartbeatCancellation {
        let task = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(interval))
                guard !Task.isCancelled else { return }
                await operation()
            }
        }
        return TaskHeartbeatCancellation(task: task)
    }
}

private final class TaskHeartbeatCancellation: HeartbeatCancellation, @unchecked Sendable {
    private let task: Task<Void, Never>
    init(task: Task<Void, Never>) { self.task = task }
    func cancel() { task.cancel() }
}
