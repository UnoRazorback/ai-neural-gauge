import CoreFoundation
import Darwin
import Foundation

private enum BoundedJSONLineReaderError: Error { case readFailed }

final class BoundedJSONLineReader: @unchecked Sendable {
    private let handle: FileHandle
    private let maximumBytes: Int
    private var buffer = Data()
    private var discardingOversizedLine = false

    init(handle: FileHandle, maximumBytes: Int) {
        self.handle = handle
        self.maximumBytes = maximumBytes
    }

    func nextLine() throws -> Data? {
        while true {
            if let newline = buffer.firstIndex(of: 0x0A) {
                if discardingOversizedLine {
                    buffer.removeSubrange(...newline)
                    discardingOversizedLine = false
                    return Data(repeating: 0x20, count: maximumBytes + 1)
                }
                let line = buffer[..<newline]
                buffer.removeSubrange(...newline)
                guard line.count <= maximumBytes else {
                    return Data(repeating: 0x20, count: maximumBytes + 1)
                }
                return Data(line)
            }
            let chunk = try readChunk()
            if chunk.isEmpty {
                guard !buffer.isEmpty else { return nil }
                defer { buffer.removeAll() }
                guard !discardingOversizedLine, buffer.count <= maximumBytes else {
                    discardingOversizedLine = false
                    return Data(repeating: 0x20, count: maximumBytes + 1)
                }
                return buffer
            }
            buffer.append(chunk)
            if buffer.count > maximumBytes, !buffer.contains(0x0A) {
                discardingOversizedLine = true
                buffer.removeAll(keepingCapacity: true)
            }
        }
    }

    private func readChunk() throws -> Data {
        var bytes = [UInt8](repeating: 0, count: 1_024)
        while true {
            let count = bytes.withUnsafeMutableBytes {
                Darwin.read(handle.fileDescriptor, $0.baseAddress, $0.count)
            }
            if count > 0 { return Data(bytes.prefix(count)) }
            if count == 0 { return Data() }
            if errno != EINTR { throw BoundedJSONLineReaderError.readFailed }
        }
    }
}

enum ReporterRequest: Equatable, Sendable {
    case startSession(requestID: UUID)
    case begin(ReporterBeginRequest)
    case end(ReporterEndRequest)
    case shutdown(requestID: UUID)

    var requestID: UUID {
        switch self {
        case let .startSession(requestID), let .shutdown(requestID): requestID
        case let .begin(request): request.requestID
        case let .end(request): request.requestID
        }
    }
}

struct ReporterBeginRequest: Equatable, Sendable {
    let requestID: UUID
    let sessionID: UUID
    let participant: RoundtableParticipant
    let phase: AIActivityPhase
    let stage: AIActivityStage
    let runtimePID: Int?
    let loopbackPort: Int?
}

struct ReporterEndRequest: Equatable, Sendable {
    let requestID: UUID
    let activityID: UUID
    let outcome: AIActivityOutcome
}

struct ReporterProtocolError: Error, Equatable, Sendable, CustomStringConvertible {
    enum Category: String, Sendable {
        case oversized
        case malformedJSON
        case duplicateKeys
        case unexpectedKeys
        case invalidIdentifier
        case invalidCommand
        case invalidEnum
        case invalidLocalRuntime
        case unsupportedCombination
    }

    let category: Category
    var description: String { category.rawValue }
}

struct ReporterRequestDecoder: Sendable {
    static let maximumLineBytes = 8 * 1_024

    func decode(line: Data) -> Result<ReporterRequest, ReporterProtocolError> {
        guard line.count <= Self.maximumLineBytes else { return failure(.oversized) }
        switch AIActivityTopLevelJSONMemberValidator.validate(line) {
        case .valid: break
        case .duplicateMember: return failure(.duplicateKeys)
        case .malformed: return failure(.malformedJSON)
        }
        guard let object = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
              let command = object["command"] as? String
        else { return failure(.malformedJSON) }

        let expectedKeys: Set<String>
        switch command {
        case "start_session", "shutdown": expectedKeys = ["request_id", "command"]
        case "begin": expectedKeys = [
            "request_id", "command", "session_id", "participant", "phase", "stage",
            "runtime_pid", "loopback_port"
        ]
        case "end": expectedKeys = ["request_id", "command", "activity_id", "outcome"]
        default: return failure(.invalidCommand)
        }
        guard Set(object.keys) == expectedKeys else { return failure(.unexpectedKeys) }
        guard let requestID = uuid(object["request_id"]) else { return failure(.invalidIdentifier) }

        switch command {
        case "start_session": return .success(.startSession(requestID: requestID))
        case "shutdown": return .success(.shutdown(requestID: requestID))
        case "end": return decodeEnd(object, requestID: requestID)
        case "begin": return decodeBegin(object, requestID: requestID)
        default: return failure(.invalidCommand)
        }
    }

    private func decodeEnd(_ object: [String: Any], requestID: UUID) -> Result<ReporterRequest, ReporterProtocolError> {
        guard let activityID = uuid(object["activity_id"]) else { return failure(.invalidIdentifier) }
        guard let rawOutcome = object["outcome"] as? String,
              let outcome = AIActivityOutcome(rawValue: rawOutcome)
        else { return failure(.invalidEnum) }
        return .success(.end(.init(requestID: requestID, activityID: activityID, outcome: outcome)))
    }

    private func decodeBegin(_ object: [String: Any], requestID: UUID) -> Result<ReporterRequest, ReporterProtocolError> {
        guard let sessionID = uuid(object["session_id"]) else { return failure(.invalidIdentifier) }
        guard let participantRaw = object["participant"] as? String,
              let phaseRaw = object["phase"] as? String,
              let stageRaw = object["stage"] as? String,
              let participant = RoundtableParticipant(rawValue: participantRaw),
              let phase = AIActivityPhase(rawValue: phaseRaw),
              let stage = AIActivityStage(rawValue: stageRaw)
        else { return failure(.invalidEnum) }

        let runtimePID = integerOrNil(object["runtime_pid"])
        let loopbackPort = integerOrNil(object["loopback_port"])
        switch participant {
        case .fable:
            guard object["runtime_pid"] is NSNull, object["loopback_port"] is NSNull else {
                return failure(.invalidLocalRuntime)
            }
        case .gemma, .gptOSS:
            guard let runtimePID, runtimePID > 0,
                  let loopbackPort, (1_024...65_535).contains(loopbackPort)
            else { return failure(.invalidLocalRuntime) }
        }
        let combination = RoundtableProducerProfile.combination(for: participant)
        guard combination.phases.contains(phase), combination.stages.contains(stage) else {
            return failure(.unsupportedCombination)
        }
        return .success(.begin(.init(
            requestID: requestID, sessionID: sessionID, participant: participant,
            phase: phase, stage: stage, runtimePID: runtimePID, loopbackPort: loopbackPort
        )))
    }

    private func uuid(_ value: Any?) -> UUID? {
        guard let raw = value as? String else { return nil }
        return UUID(uuidString: raw)
    }

    private func integerOrNil(_ value: Any?) -> Int? {
        guard let number = value as? NSNumber,
              CFGetTypeID(number) != CFBooleanGetTypeID()
        else { return nil }
        let double = number.doubleValue
        guard double.rounded() == double else { return nil }
        return number.intValue
    }

    private func failure(_ category: ReporterProtocolError.Category) -> Result<ReporterRequest, ReporterProtocolError> {
        .failure(.init(category: category))
    }
}

enum ReporterResponseStatus: String, Codable, Sendable { case ok, error }
enum ReporterResponseErrorCode: String, Codable, Sendable {
    case invalidRequest = "invalid_request"
    case invalidState = "invalid_state"
    case runtimeRejected = "runtime_rejected"
    case writeFailed = "write_failed"
    case internalFailure = "internal_failure"
}

struct ReporterResponse: Encodable, Equatable, Sendable {
    let requestID: UUID
    let status: ReporterResponseStatus
    let sessionID: UUID?
    let activityID: UUID?
    let errorCode: ReporterResponseErrorCode?

    enum CodingKeys: String, CodingKey {
        case requestID = "request_id"
        case status
        case sessionID = "session_id"
        case activityID = "activity_id"
        case errorCode = "error_code"
    }

    static func success(requestID: UUID, sessionID: UUID? = nil, activityID: UUID? = nil) -> Self {
        .init(requestID: requestID, status: .ok, sessionID: sessionID, activityID: activityID, errorCode: nil)
    }

    static func failure(requestID: UUID, code: ReporterResponseErrorCode) -> Self {
        .init(requestID: requestID, status: .error, sessionID: nil, activityID: nil, errorCode: code)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(requestID, forKey: .requestID)
        try container.encode(status, forKey: .status)
        if let sessionID { try container.encode(sessionID, forKey: .sessionID) }
        if let activityID { try container.encode(activityID, forKey: .activityID) }
        if let errorCode { try container.encode(errorCode, forKey: .errorCode) }
    }
}

enum RoundtableRecordFactoryError: Error, Equatable, Sendable {
    case invalidCombination
    case invalidLocalRuntime
}

struct RoundtableRecordFactory: @unchecked Sendable {
    let resolver: any RuntimeProcessIdentityResolving
    let activityID: @Sendable () -> UUID

    init(
        resolver: any RuntimeProcessIdentityResolving,
        activityID: @escaping @Sendable () -> UUID = UUID.init
    ) {
        self.resolver = resolver
        self.activityID = activityID
    }

    func makeBeginRecord(
        participant: RoundtableParticipant,
        phase: AIActivityPhase,
        stage: AIActivityStage,
        runtimePID: Int?,
        loopbackPort: Int?,
        sessionID: UUID,
        now: Date
    ) throws -> AIActivityRecord {
        let combination = RoundtableProducerProfile.combination(for: participant)
        guard combination.phases.contains(phase), combination.stages.contains(stage) else {
            throw RoundtableRecordFactoryError.invalidCombination
        }

        let resolvedPID: Int?
        let runtimeStartedAt: Date?
        switch combination.route {
        case .cloud:
            guard runtimePID == nil, loopbackPort == nil else {
                throw RoundtableRecordFactoryError.invalidLocalRuntime
            }
            resolvedPID = nil
            runtimeStartedAt = nil
        case .onDeviceLoopback:
            guard let runtimePID, runtimePID > 0,
                  let loopbackPort, (1_024...65_535).contains(loopbackPort),
                  let identity = try? resolver.resolve(pid: pid_t(runtimePID)),
                  identity.executableBasename == "llama-server",
                  identity.startedAt <= now
            else { throw RoundtableRecordFactoryError.invalidLocalRuntime }
            resolvedPID = runtimePID
            runtimeStartedAt = identity.startedAt
        }

        return AIActivityRecord(
            schemaVersion: 2, activityID: activityID(), sessionID: sessionID,
            producerID: RoundtableProducerProfile.producerID, producerRole: .orchestrator,
            platform: .macos, participant: participant, participantRole: combination.role,
            phase: phase, stage: stage, runtimeFamily: combination.runtimeFamily,
            runtimeIdentifier: combination.runtimeIdentifier, route: combination.route,
            runtimePID: resolvedPID, runtimeStartedAt: runtimeStartedAt, state: .active,
            startedAt: now, heartbeatAt: now, expiresAt: now.addingTimeInterval(45),
            endedAt: nil, outcome: nil, evidence: .participatingAppReported
        )
    }
}
