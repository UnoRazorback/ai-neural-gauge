import Foundation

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
