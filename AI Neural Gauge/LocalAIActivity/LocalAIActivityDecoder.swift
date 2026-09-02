import Foundation

private enum TopLevelJSONMemberValidator {
    enum Result {
        case valid
        case duplicateMember
        case malformed
    }

    static func validate(_ data: Data) -> Result {
        var parser = Parser(data: data)
        parser.skipWhitespace()
        guard parser.parseValue(isTopLevelObject: true) else {
            return .malformed
        }
        parser.skipWhitespace()
        guard parser.index == data.count else {
            return .malformed
        }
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
            case 0x7B:
                return parseObject(isTopLevel: isTopLevelObject)
            case 0x5B:
                return parseArray()
            case 0x22:
                return parseString() != nil
            case 0x74:
                return parseLiteral([0x74, 0x72, 0x75, 0x65])
            case 0x66:
                return parseLiteral([0x66, 0x61, 0x6C, 0x73, 0x65])
            case 0x6E:
                return parseLiteral([0x6E, 0x75, 0x6C, 0x6C])
            case 0x2D, 0x30...0x39:
                return parseNumber()
            default:
                return false
            }
        }

        mutating func parseObject(isTopLevel: Bool) -> Bool {
            guard consume(0x7B) else { return false }
            skipWhitespace()
            if consume(0x7D) { return true }

            var memberNames = Set<String>()
            while true {
                guard let memberName = parseString() else { return false }
                if isTopLevel, !memberNames.insert(memberName).inserted {
                    hasDuplicateTopLevelMember = true
                }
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
                case 0x22, 0x5C, 0x2F, 0x62, 0x66, 0x6E, 0x72, 0x74:
                    continue
                case 0x75:
                    guard consumeHexDigit(), consumeHexDigit(), consumeHexDigit(), consumeHexDigit() else {
                        return nil
                    }
                default:
                    return nil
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
            if consume(0x30) {
                // A leading zero is the whole integer part.
            } else {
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
            guard (0x30...0x39).contains(byte) || (0x41...0x46).contains(byte) || (0x61...0x66).contains(byte) else {
                return false
            }
            index += 1
            return true
        }

        mutating func skipWhitespace() {
            while index < data.count, [0x09, 0x0A, 0x0D, 0x20].contains(data[index]) {
                index += 1
            }
        }
    }
}

struct LocalAIActivityDecoder: Sendable {
    static let maximumRecordBytes = 16_384

    private static let v1Keys: Set<String> = [
        "schema_version",
        "activity_id",
        "producer_id",
        "producer_role",
        "platform",
        "runtime_family",
        "runtime_identifier",
        "route",
        "operation",
        "product_task",
        "state",
        "started_at",
        "heartbeat_at",
        "expires_at",
        "ended_at",
        "outcome",
        "evidence"
    ]
    private static let earliestTimestamp = Date(timeIntervalSince1970: 1_704_067_200)
    private static let maximumClockSkew: TimeInterval = 5 * 60
    private static let activeLease: TimeInterval = 45
    private static let recentRetention: TimeInterval = 24 * 60 * 60
    private static let registeredProducers: [String: RegisteredProducer] = [
        "com.rayconsulting.localocr": RegisteredProducer(
            displayTitle: "LocalOCR",
            allowedRoles: [.studio, .mcp, .cli, .iosApp]
        )
    ]

    func decode(
        _ data: Data,
        now: Date
    ) -> Result<LocalAIActivityRecord, LocalAIActivityValidationError> {
        guard data.count <= Self.maximumRecordBytes else {
            return .failure(.init(category: .oversized))
        }

        switch TopLevelJSONMemberValidator.validate(data) {
        case .valid:
            break
        case .duplicateMember:
            return .failure(.init(category: .unexpectedKeys))
        case .malformed:
            return .failure(.init(category: .malformedJSON))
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

        guard Set(object.keys) == Self.v1Keys else {
            return .failure(.init(category: .unexpectedKeys))
        }

        let raw: RawV1Record
        do {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            raw = try decoder.decode(RawV1Record.self, from: data)
        } catch let error as DecodingError {
            let category: LocalAIActivityValidationError.Category =
                Self.isTimestampDecodingError(error, object: object) ? .invalidTimestamp : .malformedJSON
            return .failure(.init(category: category))
        } catch {
            return .failure(.init(category: .malformedJSON))
        }

        return validate(raw, now: now)
    }

    private func validate(
        _ raw: RawV1Record,
        now: Date
    ) -> Result<LocalAIActivityRecord, LocalAIActivityValidationError> {
        guard raw.schemaVersion == 1 else {
            return .failure(.init(category: .unknownSchema))
        }
        guard let activityID = UUID(uuidString: raw.activityID) else {
            return .failure(.init(category: .invalidIdentifier))
        }
        guard let producerRole = LocalAIProducerRole(rawValue: raw.producerRole),
              let platform = LocalAIPlatform(rawValue: raw.platform),
              let runtimeFamily = LocalAIRuntimeFamily(rawValue: raw.runtimeFamily),
              let route = LocalAIRoute(rawValue: raw.route),
              let operation = LocalAIOperation(rawValue: raw.operation),
              let state = LocalAIState(rawValue: raw.state),
              let evidence = LocalAIActivityEvidence(rawValue: raw.evidence)
        else {
            return .failure(.init(category: .invalidEnum))
        }

        let productTask: LocalAIProductTask?
        if let rawProductTask = raw.productTask {
            guard let value = LocalAIProductTask(rawValue: rawProductTask) else {
                return .failure(.init(category: .invalidEnum))
            }
            productTask = value
        } else {
            productTask = nil
        }

        let outcome: LocalAIOutcome?
        if let rawOutcome = raw.outcome {
            guard let value = LocalAIOutcome(rawValue: rawOutcome) else {
                return .failure(.init(category: .invalidEnum))
            }
            outcome = value
        } else {
            outcome = nil
        }

        return validate(
            raw,
            activityID: activityID,
            producerRole: producerRole,
            platform: platform,
            runtimeFamily: runtimeFamily,
            route: route,
            operation: operation,
            productTask: productTask,
            state: state,
            outcome: outcome,
            evidence: evidence,
            now: now
        )
    }

    private func validate(
        _ raw: RawV1Record,
        activityID: UUID,
        producerRole: LocalAIProducerRole,
        platform: LocalAIPlatform,
        runtimeFamily: LocalAIRuntimeFamily,
        route: LocalAIRoute,
        operation: LocalAIOperation,
        productTask: LocalAIProductTask?,
        state: LocalAIState,
        outcome: LocalAIOutcome?,
        evidence: LocalAIActivityEvidence,
        now: Date
    ) -> Result<LocalAIActivityRecord, LocalAIActivityValidationError> {
        guard let producer = Self.registeredProducers[raw.producerID],
              producer.allowedRoles.contains(producerRole)
        else {
            return .failure(.init(category: .unknownProducer))
        }

        switch runtimeFamily {
        case .foundationModels:
            guard raw.runtimeIdentifier == "SystemLanguageModel.default" else {
                return .failure(.init(category: .forbiddenValue))
            }
        case .coreML, .mlx, .localRuntime:
            guard raw.runtimeIdentifier == nil else {
                return .failure(.init(category: .forbiddenValue))
            }
        }

        switch state {
        case .active:
            guard raw.endedAt == nil,
                  outcome == nil,
                  raw.startedAt <= raw.heartbeatAt,
                  raw.heartbeatAt < raw.expiresAt,
                  raw.expiresAt == raw.heartbeatAt.addingTimeInterval(Self.activeLease)
            else {
                return .failure(.init(category: .invalidState))
            }
        case .ended:
            guard let endedAt = raw.endedAt,
                  outcome != nil,
                  raw.startedAt <= raw.heartbeatAt,
                  raw.heartbeatAt <= endedAt,
                  endedAt < raw.expiresAt,
                  raw.expiresAt == endedAt.addingTimeInterval(Self.recentRetention)
            else {
                return .failure(.init(category: .invalidState))
            }
        }

        let allTimestamps = [raw.startedAt, raw.heartbeatAt, raw.expiresAt] + [raw.endedAt].compactMap { $0 }
        guard allTimestamps.allSatisfy({ $0 >= Self.earliestTimestamp }) else {
            return .failure(.init(category: .invalidTimestamp))
        }

        let latestNonExpiryTimestamp = [raw.startedAt, raw.heartbeatAt] + [raw.endedAt].compactMap { $0 }
        guard latestNonExpiryTimestamp.allSatisfy({ $0 <= now.addingTimeInterval(Self.maximumClockSkew) }) else {
            return .failure(.init(category: .invalidTimestamp))
        }

        return .success(LocalAIActivityRecord(
            schemaVersion: raw.schemaVersion,
            activityID: activityID,
            producerID: raw.producerID,
            producerRole: producerRole,
            platform: platform,
            runtimeFamily: runtimeFamily,
            runtimeIdentifier: raw.runtimeIdentifier,
            route: route,
            operation: operation,
            productTask: productTask,
            state: state,
            startedAt: raw.startedAt,
            heartbeatAt: raw.heartbeatAt,
            expiresAt: raw.expiresAt,
            endedAt: raw.endedAt,
            outcome: outcome,
            evidence: evidence
        ))
    }

    private static func isTimestampDecodingError(
        _ error: DecodingError,
        object: [String: Any]
    ) -> Bool {
        let path: [any CodingKey]
        switch error {
        case let .typeMismatch(_, context),
             let .valueNotFound(_, context),
             let .keyNotFound(_, context),
             let .dataCorrupted(context):
            path = context.codingPath
        @unknown default:
            return false
        }
        if let key = path.last?.stringValue,
           RawV1Record.timestampKeys.contains(key) {
            return true
        }

        let formatter = ISO8601DateFormatter()
        return RawV1Record.timestampKeys.contains { key in
            if key == "ended_at", object[key] is NSNull {
                return false
            }
            guard let value = object[key] as? String else {
                return true
            }
            return formatter.date(from: value) == nil
        }
    }
}

private struct RegisteredProducer: Sendable {
    let displayTitle: String
    let allowedRoles: Set<LocalAIProducerRole>
}

private struct RawV1Record: Decodable {
    static let timestampKeys: Set<String> = [
        "started_at",
        "heartbeat_at",
        "expires_at",
        "ended_at"
    ]

    let schemaVersion: Int
    let activityID: String
    let producerID: String
    let producerRole: String
    let platform: String
    let runtimeFamily: String
    let runtimeIdentifier: String?
    let route: String
    let operation: String
    let productTask: String?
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
        case producerID = "producer_id"
        case producerRole = "producer_role"
        case platform
        case runtimeFamily = "runtime_family"
        case runtimeIdentifier = "runtime_identifier"
        case route
        case operation
        case productTask = "product_task"
        case state
        case startedAt = "started_at"
        case heartbeatAt = "heartbeat_at"
        case expiresAt = "expires_at"
        case endedAt = "ended_at"
        case outcome
        case evidence
    }
}
