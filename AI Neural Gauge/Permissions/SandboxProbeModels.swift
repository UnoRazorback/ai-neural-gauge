import Foundation

public enum ProbeStatus: String, Codable, Sendable {
    case supported
    case permissionRequired
    case restricted
    case unavailable
}

public struct CollectorProbeResult: Codable, Equatable, Sendable {
    public let collector: String
    public let status: ProbeStatus
    public let detail: String

    public init(collector: String, status: ProbeStatus, detail: String) {
        self.collector = collector
        self.status = status
        self.detail = detail
    }
}

public struct SandboxProbeReport: Codable, Equatable, Sendable {
    public let generatedAt: Date
    public let results: [CollectorProbeResult]

    public init(generatedAt: Date, results: [CollectorProbeResult]) {
        self.generatedAt = generatedAt
        self.results = results
    }
}

public enum SandboxProbeClassification {
    public static func status(for availability: SourceAvailability) -> ProbeStatus {
        switch availability {
        case .available:
            .supported
        case .permissionDenied:
            .permissionRequired
        case .unsupported:
            .unavailable
        case .failed:
            .restricted
        }
    }
}

public extension JSONEncoder {
    static var probeEncoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return encoder
    }
}
