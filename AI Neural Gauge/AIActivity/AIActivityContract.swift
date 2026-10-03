import Foundation

struct AIActivityRecord: Codable, Equatable, Sendable {
    let schemaVersion: Int
    let activityID: UUID
    let sessionID: UUID
    let producerID: String
    let producerRole: AIActivityProducerRole
    let platform: AIActivityPlatform
    let participant: RoundtableParticipant
    let participantRole: AIActivityParticipantRole
    let phase: AIActivityPhase
    let stage: AIActivityStage
    let runtimeFamily: AIActivityRuntimeFamily
    let runtimeIdentifier: AIActivityRuntimeIdentifier
    let route: AIActivityRoute
    let runtimePID: Int?
    let runtimeStartedAt: Date?
    let state: AIActivityState
    let startedAt: Date
    let heartbeatAt: Date
    let expiresAt: Date
    let endedAt: Date?
    let outcome: AIActivityOutcome?
    let evidence: AIActivityEvidence

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case activityID = "activity_id"
        case sessionID = "session_id"
        case producerID = "producer_id"
        case producerRole = "producer_role"
        case platform
        case participant
        case participantRole = "participant_role"
        case phase
        case stage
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
        case outcome
        case evidence
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(schemaVersion, forKey: .schemaVersion)
        try container.encode(activityID, forKey: .activityID)
        try container.encode(sessionID, forKey: .sessionID)
        try container.encode(producerID, forKey: .producerID)
        try container.encode(producerRole, forKey: .producerRole)
        try container.encode(platform, forKey: .platform)
        try container.encode(participant, forKey: .participant)
        try container.encode(participantRole, forKey: .participantRole)
        try container.encode(phase, forKey: .phase)
        try container.encode(stage, forKey: .stage)
        try container.encode(runtimeFamily, forKey: .runtimeFamily)
        try container.encode(runtimeIdentifier, forKey: .runtimeIdentifier)
        try container.encode(route, forKey: .route)
        if let runtimePID { try container.encode(runtimePID, forKey: .runtimePID) }
        else { try container.encodeNil(forKey: .runtimePID) }
        if let runtimeStartedAt { try container.encode(runtimeStartedAt, forKey: .runtimeStartedAt) }
        else { try container.encodeNil(forKey: .runtimeStartedAt) }
        try container.encode(state, forKey: .state)
        try container.encode(startedAt, forKey: .startedAt)
        try container.encode(heartbeatAt, forKey: .heartbeatAt)
        try container.encode(expiresAt, forKey: .expiresAt)
        if let endedAt { try container.encode(endedAt, forKey: .endedAt) }
        else { try container.encodeNil(forKey: .endedAt) }
        if let outcome { try container.encode(outcome, forKey: .outcome) }
        else { try container.encodeNil(forKey: .outcome) }
        try container.encode(evidence, forKey: .evidence)
    }
}

enum AIActivityProducerRole: String, Codable, Sendable, Hashable {
    case orchestrator
}

enum AIActivityPlatform: String, Codable, Sendable, Hashable {
    case macos
}

enum RoundtableParticipant: String, Codable, Sendable, Hashable {
    case gemma
    case gptOSS = "gpt_oss"
    case fable
}

enum AIActivityParticipantRole: String, Codable, Sendable, Hashable {
    case strategicArchitectSynthesizer = "strategic_architect_synthesizer"
    case contrarianReasoningAnalyst = "contrarian_reasoning_analyst"
    case independentReviewer = "independent_reviewer"
}

enum AIActivityPhase: String, Codable, Sendable, Hashable {
    case answer
    case critique
    case synthesis
}

enum AIActivityStage: String, Codable, Sendable, Hashable {
    case loading
    case generation
}

enum AIActivityRuntimeFamily: String, Codable, Sendable, Hashable {
    case llamaCpp = "llama_cpp"
    case claude
}

enum AIActivityRuntimeIdentifier: String, Codable, Sendable, Hashable {
    case gemma4_26BA4BQ8 = "gemma_4_26b_a4b_q8"
    case gptOSS120BMXFP4 = "gpt_oss_120b_mxfp4"
    case claudeFable5_1 = "claude_fable_5_1"
}

enum AIActivityRoute: String, Codable, Sendable, Hashable {
    case onDeviceLoopback = "on_device_loopback"
    case cloud
}

enum AIActivityState: String, Codable, Sendable, Hashable {
    case active
    case ended
}

enum AIActivityOutcome: String, Codable, Sendable, Hashable {
    case success
    case cancelled
    case failure
}

enum AIActivityEvidence: String, Codable, Sendable, Hashable {
    case participatingAppReported = "participating_app_reported"
}

struct RoundtableCombination: Equatable, Sendable {
    let role: AIActivityParticipantRole
    let runtimeFamily: AIActivityRuntimeFamily
    let runtimeIdentifier: AIActivityRuntimeIdentifier
    let route: AIActivityRoute
    let phases: Set<AIActivityPhase>
    let stages: Set<AIActivityStage>
}

enum RoundtableProducerProfile {
    static let producerID = "com.rayconsulting.ai-roundtable"

    static func combination(for participant: RoundtableParticipant) -> RoundtableCombination {
        switch participant {
        case .gemma:
            RoundtableCombination(
                role: .strategicArchitectSynthesizer,
                runtimeFamily: .llamaCpp,
                runtimeIdentifier: .gemma4_26BA4BQ8,
                route: .onDeviceLoopback,
                phases: [.answer, .critique, .synthesis],
                stages: [.loading, .generation]
            )
        case .gptOSS:
            RoundtableCombination(
                role: .contrarianReasoningAnalyst,
                runtimeFamily: .llamaCpp,
                runtimeIdentifier: .gptOSS120BMXFP4,
                route: .onDeviceLoopback,
                phases: [.answer, .critique],
                stages: [.loading, .generation]
            )
        case .fable:
            RoundtableCombination(
                role: .independentReviewer,
                runtimeFamily: .claude,
                runtimeIdentifier: .claudeFable5_1,
                route: .cloud,
                phases: [.answer, .critique],
                stages: [.generation]
            )
        }
    }

    static func validate(_ record: AIActivityRecord) -> AIActivityValidationError? {
        guard record.producerID == producerID,
              record.producerRole == .orchestrator,
              record.platform == .macos,
              record.evidence == .participatingAppReported
        else {
            return .init(category: .unsupportedCombination)
        }

        let combination = combination(for: record.participant)
        guard record.participantRole == combination.role,
              record.runtimeFamily == combination.runtimeFamily,
              record.runtimeIdentifier == combination.runtimeIdentifier,
              record.route == combination.route,
              combination.phases.contains(record.phase),
              combination.stages.contains(record.stage)
        else {
            return .init(category: .unsupportedCombination)
        }
        return nil
    }
}

struct AIActivityValidationError: Error, Equatable, Sendable, CustomStringConvertible, LocalizedError {
    enum Category: String, Codable, Sendable {
        case oversized
        case malformedJSON
        case unknownSchema
        case unexpectedKeys
        case duplicateKeys
        case invalidIdentifier
        case invalidTimestamp
        case invalidEnum
        case unsupportedCombination
        case invalidLifecycle
    }

    let category: Category

    var description: String { category.rawValue }
    var errorDescription: String? { category.rawValue }
}
