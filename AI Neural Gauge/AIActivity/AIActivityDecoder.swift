import Foundation

struct AIActivityDecoder: Sendable {
    static let maximumRecordBytes = 16_384

    private static let v2Keys: Set<String> = [
        "schema_version", "activity_id", "session_id", "producer_id", "producer_role", "platform",
        "participant", "participant_role", "phase", "stage", "runtime_family", "runtime_identifier",
        "route", "runtime_pid", "runtime_started_at", "state", "started_at", "heartbeat_at",
        "expires_at", "ended_at", "outcome", "evidence"
    ]
    private static let earliestTimestamp = Date(timeIntervalSince1970: 1_704_067_200)
    private static let maximumClockSkew: TimeInterval = 5 * 60
    private static let activeLease: TimeInterval = 45
    private static let recentRetention: TimeInterval = 24 * 60 * 60

    func decode(_ data: Data, now: Date) -> Result<AIActivityRecord, AIActivityValidationError> {
        guard data.count <= Self.maximumRecordBytes else {
            return .failure(.init(category: .oversized))
        }

        switch AIActivityTopLevelJSONMemberValidator.validate(data) {
        case .valid: break
        case .duplicateMember: return .failure(.init(category: .duplicateKeys))
        case .malformed: return .failure(.init(category: .malformedJSON))
        }

        let object: [String: Any]
        do {
            guard let dictionary = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                return .failure(.init(category: .malformedJSON))
            }
            object = dictionary
        } catch {
            return .failure(.init(category: .malformedJSON))
        }
        guard Set(object.keys) == Self.v2Keys else {
            return .failure(.init(category: .unexpectedKeys))
        }

        let raw: RawAIActivityRecord
        do {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            raw = try decoder.decode(RawAIActivityRecord.self, from: data)
        } catch let error as DecodingError {
            return .failure(.init(category: Self.isTimestampDecodingError(error, object: object) ? .invalidTimestamp : .malformedJSON))
        } catch {
            return .failure(.init(category: .malformedJSON))
        }

        guard raw.schemaVersion == 2 else {
            return .failure(.init(category: .unknownSchema))
        }
        guard let activityID = UUID(uuidString: raw.activityID),
              let sessionID = UUID(uuidString: raw.sessionID)
        else {
            return .failure(.init(category: .invalidIdentifier))
        }
        guard let producerRole = AIActivityProducerRole(rawValue: raw.producerRole),
              let platform = AIActivityPlatform(rawValue: raw.platform),
              let participant = RoundtableParticipant(rawValue: raw.participant),
              let participantRole = AIActivityParticipantRole(rawValue: raw.participantRole),
              let phase = AIActivityPhase(rawValue: raw.phase),
              let stage = AIActivityStage(rawValue: raw.stage),
              let runtimeFamily = AIActivityRuntimeFamily(rawValue: raw.runtimeFamily),
              let runtimeIdentifier = AIActivityRuntimeIdentifier(rawValue: raw.runtimeIdentifier),
              let route = AIActivityRoute(rawValue: raw.route),
              let state = AIActivityState(rawValue: raw.state),
              let evidence = AIActivityEvidence(rawValue: raw.evidence)
        else {
            return .failure(.init(category: .invalidEnum))
        }

        let outcome: AIActivityOutcome?
        if let rawOutcome = raw.outcome {
            guard let decoded = AIActivityOutcome(rawValue: rawOutcome) else {
                return .failure(.init(category: .invalidEnum))
            }
            outcome = decoded
        } else {
            outcome = nil
        }

        let record = AIActivityRecord(
            schemaVersion: raw.schemaVersion,
            activityID: activityID,
            sessionID: sessionID,
            producerID: raw.producerID,
            producerRole: producerRole,
            platform: platform,
            participant: participant,
            participantRole: participantRole,
            phase: phase,
            stage: stage,
            runtimeFamily: runtimeFamily,
            runtimeIdentifier: runtimeIdentifier,
            route: route,
            runtimePID: raw.runtimePID,
            runtimeStartedAt: raw.runtimeStartedAt,
            state: state,
            startedAt: raw.startedAt,
            heartbeatAt: raw.heartbeatAt,
            expiresAt: raw.expiresAt,
            endedAt: raw.endedAt,
            outcome: outcome,
            evidence: evidence
        )

        if let profileError = RoundtableProducerProfile.validate(record) {
            return .failure(profileError)
        }
        guard validateRuntimeIdentity(record), validateLifecycle(record) else {
            return .failure(.init(category: .invalidLifecycle))
        }

        let timestamps = [record.startedAt, record.heartbeatAt, record.expiresAt]
            + [record.runtimeStartedAt, record.endedAt].compactMap { $0 }
        guard timestamps.allSatisfy({ $0 >= Self.earliestTimestamp }) else {
            return .failure(.init(category: .invalidTimestamp))
        }
        let nonExpiryTimestamps = [record.startedAt, record.heartbeatAt]
            + [record.runtimeStartedAt, record.endedAt].compactMap { $0 }
        guard nonExpiryTimestamps.allSatisfy({ $0 <= now.addingTimeInterval(Self.maximumClockSkew) }) else {
            return .failure(.init(category: .invalidTimestamp))
        }

        return .success(record)
    }

    private func validateRuntimeIdentity(_ record: AIActivityRecord) -> Bool {
        switch record.route {
        case .onDeviceLoopback:
            guard let runtimePID = record.runtimePID,
                  runtimePID > 0,
                  let runtimeStartedAt = record.runtimeStartedAt
            else { return false }
            return runtimeStartedAt <= record.startedAt
        case .cloud:
            return record.runtimePID == nil && record.runtimeStartedAt == nil
        }
    }

    private func validateLifecycle(_ record: AIActivityRecord) -> Bool {
        switch record.state {
        case .active:
            return record.endedAt == nil
                && record.outcome == nil
                && record.startedAt <= record.heartbeatAt
                && record.heartbeatAt < record.expiresAt
                && record.expiresAt == record.heartbeatAt.addingTimeInterval(Self.activeLease)
        case .ended:
            guard let endedAt = record.endedAt, record.outcome != nil else { return false }
            return record.startedAt <= record.heartbeatAt
                && record.heartbeatAt <= endedAt
                && endedAt < record.expiresAt
                && record.expiresAt == endedAt.addingTimeInterval(Self.recentRetention)
        }
    }

    private static func isTimestampDecodingError(_ error: DecodingError, object: [String: Any]) -> Bool {
        let path: [any CodingKey]
        switch error {
        case let .typeMismatch(_, context), let .valueNotFound(_, context),
             let .keyNotFound(_, context), let .dataCorrupted(context):
            path = context.codingPath
        @unknown default:
            return false
        }
        if let key = path.last?.stringValue, RawAIActivityRecord.timestampKeys.contains(key) {
            return true
        }

        let formatter = ISO8601DateFormatter()
        return RawAIActivityRecord.timestampKeys.contains { key in
            if (key == "runtime_started_at" || key == "ended_at"), object[key] is NSNull { return false }
            guard let value = object[key] as? String else { return true }
            return formatter.date(from: value) == nil
        }
    }
}

private struct RawAIActivityRecord: Decodable {
    static let timestampKeys: Set<String> = [
        "runtime_started_at", "started_at", "heartbeat_at", "expires_at", "ended_at"
    ]

    let schemaVersion: Int
    let activityID: String
    let sessionID: String
    let producerID: String
    let producerRole: String
    let platform: String
    let participant: String
    let participantRole: String
    let phase: String
    let stage: String
    let runtimeFamily: String
    let runtimeIdentifier: String
    let route: String
    let runtimePID: Int?
    let runtimeStartedAt: Date?
    let state: String
    let startedAt: Date
    let heartbeatAt: Date
    let expiresAt: Date
    let endedAt: Date?
    let outcome: String?
    let evidence: String

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case activityID = "activity_id"
        case sessionID = "session_id"
        case producerID = "producer_id"
        case producerRole = "producer_role"
        case platform, participant
        case participantRole = "participant_role"
        case phase, stage
        case runtimeFamily = "runtime_family"
        case runtimeIdentifier = "runtime_identifier"
        case route
        case runtimePID = "runtime_pid"
        case runtimeStartedAt = "runtime_started_at"
        case state
        case startedAt = "started_at"
        case heartbeatAt = "heartbeat_at"
        case expiresAt = "expires_at"
        case endedAt = "ended_at"
        case outcome, evidence
    }
}

private enum AIActivityTopLevelJSONMemberValidator {
    enum Result { case valid, duplicateMember, malformed }

    static func validate(_ data: Data) -> Result {
        var parser = Parser(data: data)
        parser.skipWhitespace()
        guard parser.parseValue(isTopLevelObject: true) else { return .malformed }
        parser.skipWhitespace()
        guard parser.index == data.count else { return .malformed }
        return parser.hasDuplicateTopLevelMember ? .duplicateMember : .valid
    }

    private struct Parser {
        let data: Data
        var index = 0
        var hasDuplicateTopLevelMember = false

        mutating func parseValue(isTopLevelObject: Bool = false) -> Bool {
            skipWhitespace()
            guard index < data.count else { return false }
            switch data[index] {
            case 0x7B: return parseObject(isTopLevel: isTopLevelObject)
            case 0x5B: return parseArray()
            case 0x22: return parseString() != nil
            case 0x74: return parseLiteral([0x74, 0x72, 0x75, 0x65])
            case 0x66: return parseLiteral([0x66, 0x61, 0x6C, 0x73, 0x65])
            case 0x6E: return parseLiteral([0x6E, 0x75, 0x6C, 0x6C])
            case 0x2D, 0x30...0x39: return parseNumber()
            default: return false
            }
        }

        mutating func parseObject(isTopLevel: Bool) -> Bool {
            guard consume(0x7B) else { return false }
            skipWhitespace()
            if consume(0x7D) { return true }
            var memberNames = Set<String>()
            while true {
                guard let name = parseString() else { return false }
                if isTopLevel, !memberNames.insert(name).inserted { hasDuplicateTopLevelMember = true }
                skipWhitespace()
                guard consume(0x3A), parseValue() else { return false }
                skipWhitespace()
                if consume(0x7D) { return true }
                guard consume(0x2C) else { return false }
                skipWhitespace()
            }
        }

        mutating func parseArray() -> Bool {
            guard consume(0x5B) else { return false }
            skipWhitespace()
            if consume(0x5D) { return true }
            while true {
                guard parseValue() else { return false }
                skipWhitespace()
                if consume(0x5D) { return true }
                guard consume(0x2C) else { return false }
            }
        }

        mutating func parseString() -> String? {
            let start = index
            guard consume(0x22) else { return nil }
            while index < data.count {
                let byte = data[index]
                index += 1
                if byte == 0x22 {
                    return try? JSONDecoder().decode(String.self, from: Data(data[start..<index]))
                }
                guard byte >= 0x20 else { return nil }
                guard byte == 0x5C else { continue }
                guard index < data.count else { return nil }
                let escape = data[index]
                index += 1
                switch escape {
                case 0x22, 0x5C, 0x2F, 0x62, 0x66, 0x6E, 0x72, 0x74: continue
                case 0x75:
                    guard consumeHexDigit(), consumeHexDigit(), consumeHexDigit(), consumeHexDigit() else { return nil }
                default: return nil
                }
            }
            return nil
        }

        mutating func parseLiteral(_ bytes: [UInt8]) -> Bool {
            guard index + bytes.count <= data.count,
                  data[index..<(index + bytes.count)].elementsEqual(bytes)
            else { return false }
            index += bytes.count
            return true
        }

        mutating func parseNumber() -> Bool {
            _ = consume(0x2D)
            guard index < data.count else { return false }
            if !consume(0x30) {
                guard consumeDigit() else { return false }
                while consumeDigit() {}
            }
            if consume(0x2E) {
                guard consumeDigit() else { return false }
                while consumeDigit() {}
            }
            if consume(0x45) || consume(0x65) {
                _ = consume(0x2B) || consume(0x2D)
                guard consumeDigit() else { return false }
                while consumeDigit() {}
            }
            return true
        }

        mutating func consume(_ byte: UInt8) -> Bool {
            guard index < data.count, data[index] == byte else { return false }
            index += 1
            return true
        }
        mutating func consumeDigit() -> Bool {
            guard index < data.count, (0x30...0x39).contains(data[index]) else { return false }
            index += 1
            return true
        }
        mutating func consumeHexDigit() -> Bool {
            guard index < data.count else { return false }
            let byte = data[index]
            guard (0x30...0x39).contains(byte) || (0x41...0x46).contains(byte) || (0x61...0x66).contains(byte) else { return false }
            index += 1
            return true
        }
        mutating func skipWhitespace() {
            while index < data.count, [0x09, 0x0A, 0x0D, 0x20].contains(data[index]) { index += 1 }
        }
    }
}
