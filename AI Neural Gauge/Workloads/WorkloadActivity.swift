import Foundation

public enum WorkloadActivityOutcome: Equatable, Sendable {
    case success
    case failure
    case interrupted
}

public enum WorkloadActivityLifecycle: Equatable, Sendable {
    case active
    case completed(WorkloadActivityOutcome)
    case reportingExpired
    case unknown
}

/// A local-only observation of AI work. It deliberately contains no tab title,
/// URL, prompt, command arguments, or filesystem path.
public struct WorkloadActivity: Equatable, Identifiable, Sendable {
    public enum Kind: String, Equatable, Sendable {
        case claudeCode = "Claude Code"
        case codex = "Codex"
        case ollama = "Ollama"
        case lmStudio = "LM Studio"
        case llamaCpp = "llama.cpp"
        case chatGPTWeb = "ChatGPT Web"
        case codexWeb = "Codex Web"
        case claudeWeb = "Claude Web"
        case plaudWeb = "PLAUD Web"
        case geminiWeb = "Gemini Web"
        case notebookLMWeb = "NotebookLM Web"
        case copilotWeb = "Copilot Web"
        case perplexityWeb = "Perplexity Web"
        case grokWeb = "Grok Web"
        case otherAIWeb = "AI Web"
        case localAIActivity = "Local AI Activity"
        case aiActivity = "AI Activity"
    }

    public let kind: Kind
    /// A generic source label or local model identifier; never a session/tab title.
    public let title: String
    public let model: String?
    public let role: String?
    public let operation: String?
    public let lifecycle: WorkloadActivityLifecycle?
    public let route: WorkloadRoute
    public let routeDetail: String?
    public let tokensIn: Int?
    public let tokensOut: Int?
    public let contextUsedTokens: Int?
    public let memoryBytes: Int64?
    public let lastActivity: Date?
    /// A recognized service name, never user-provided page or prompt content.
    public let detailNote: String?
    public let sourceID: String?
    public let provenance: MetricProvenance

    public var id: String { sourceID ?? "\(kind.rawValue):\(title)" }
    public var nameDisplay: String { "\(kind.rawValue) · \(title)" }

    public init(
        kind: Kind,
        title: String,
        model: String? = nil,
        role: String? = nil,
        operation: String? = nil,
        lifecycle: WorkloadActivityLifecycle? = nil,
        route: WorkloadRoute,
        routeDetail: String? = nil,
        tokensIn: Int? = nil,
        tokensOut: Int? = nil,
        contextUsedTokens: Int? = nil,
        memoryBytes: Int64? = nil,
        lastActivity: Date? = nil,
        detailNote: String? = nil,
        sourceID: String? = nil,
        provenance: MetricProvenance? = nil
    ) {
        self.kind = kind
        self.title = title
        self.model = model
        self.role = role
        self.operation = operation
        self.lifecycle = lifecycle
        self.route = route
        self.routeDetail = routeDetail
        self.tokensIn = tokensIn
        self.tokensOut = tokensOut
        self.contextUsedTokens = contextUsedTokens
        self.memoryBytes = memoryBytes
        self.lastActivity = lastActivity
        self.detailNote = detailNote
        self.sourceID = sourceID
        self.provenance = provenance ?? kind.provenance
    }

    public func detailDisplay(now: Date = .now) -> String {
        var parts = [detailNote, model].compactMap { $0 }
        if let contextUsedTokens { parts.append("ctx \(Self.formatCount(contextUsedTokens))") }
        if let tokensIn { parts.append("in \(Self.formatCount(tokensIn))") }
        if let tokensOut { parts.append("out \(Self.formatCount(tokensOut))") }
        if let memoryBytes {
            parts.append("\(ByteCountFormatter.string(fromByteCount: memoryBytes, countStyle: .memory)) VRAM")
        }
        if let lastActivity, kind != .localAIActivity, kind != .aiActivity {
            let minutes = max(0, Int(now.timeIntervalSince(lastActivity) / 60))
            parts.append(minutes == 0 ? "active now" : "\(minutes)m ago")
        }
        return parts.joined(separator: " · ")
    }

    private static func formatCount(_ count: Int) -> String {
        switch count {
        case 1_000_000...: String(format: "%.1fM", Double(count) / 1_000_000)
        case 1_000...: String(format: "%.1fK", Double(count) / 1_000)
        default: "\(count)"
        }
    }
}

public enum WorkloadRoute: String, Equatable, Sendable {
    case local = "Local"
    case cloud = "Cloud"
    case cloudLikely = "Cloud likely"
}
