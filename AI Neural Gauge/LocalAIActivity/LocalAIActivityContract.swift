import Foundation

struct LocalAIActivityRecord: Equatable, Sendable {
    let schemaVersion: Int
    let activityID: UUID
    let producerID: String
    let producerRole: LocalAIProducerRole
    let platform: LocalAIPlatform
    let runtimeFamily: LocalAIRuntimeFamily
    let runtimeIdentifier: String?
    let route: LocalAIRoute
    let operation: LocalAIOperation
    let productTask: LocalAIProductTask?
    let state: LocalAIState
    let startedAt: Date
    let heartbeatAt: Date
    let expiresAt: Date
    let endedAt: Date?
    let outcome: LocalAIOutcome?
    let evidence: LocalAIActivityEvidence
}

enum LocalAIProducerRole: String, Codable, Sendable {
    case studio
    case mcp
    case cli
    case iosApp = "ios_app"
}

enum LocalAIPlatform: String, Codable, Sendable {
    case macos
    case ios
    case ipados
}

enum LocalAIRuntimeFamily: String, Codable, Sendable {
    case foundationModels = "foundation_models"
    case coreML = "core_ml"
    case mlx
    case localRuntime = "local_runtime"
}

enum LocalAIRoute: String, Codable, Sendable {
    case onDevice = "on_device"
    case onDeviceLoopback = "on_device_loopback"
}

enum LocalAIOperation: String, Codable, Sendable {
    case generation
    case inference
    case embedding
    case training
    case fineTuning = "fine_tuning"
}

enum LocalAIProductTask: String, Codable, Sendable {
    case summarize
    case organize
    case extract
}

enum LocalAIState: String, Codable, Sendable {
    case active
    case ended
}

enum LocalAIOutcome: String, Codable, Sendable {
    case success
    case cancelled
    case failure
}

enum LocalAIActivityEvidence: String, Codable, Sendable {
    case participatingAppReported = "participating_app_reported"
}

struct LocalAIActivityValidationError: Error, Equatable, Sendable, CustomStringConvertible, LocalizedError {
    enum Category: String, Codable, Sendable {
        case oversized
        case malformedJSON
        case unknownSchema
        case unexpectedKeys
        case invalidIdentifier
        case unknownProducer
        case invalidEnum
        case invalidTimestamp
        case invalidState
        case forbiddenValue
    }

    let category: Category

    var description: String { category.rawValue }
    var errorDescription: String? { category.rawValue }
}
