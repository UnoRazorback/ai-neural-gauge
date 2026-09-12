import Foundation

public struct AIProcessClassifier: Sendable {
    private enum ExactKnownProcess: String {
        case localOCRStudio = "LocalOCR Studio"
        case localOCRMCP = "LocalOCR MCP"
        case localOCRCLI = "LocalOCR CLI"
    }

    private let knownTokens: [String]
    private let weakArgumentTokens: [String]
    private let helperNames: Set<String>
    private let excludedNameTokens: [String]

    public init(
        knownTokens: [String] = [
            "chatgpt classic", "microsoft 365 copilot", "github copilot", "claude", "codex", "chatgpt", "ollama", "lm studio", "lmstudio", "cursor", "anthropic", "plaud", "copilot", "perplexity", "gemini", "grok", "poe", "windsurf", "jan", "msty", "open webui", "open-webui", "draw things", "diffusionbee"
        ],
        weakArgumentTokens: [String] = [
            "local-llm", "llm", "model-helper", "ai-helper", "ai-agent", "agentic", "llama.cpp", "mlx", "comfyui", "automatic1111", "stable-diffusion", "diffusers", "transformers", "whisper", "ocr_service", "ocr-service"
        ],
        helperNames: Set<String> = ["node", "python", "python3", "ruby", "swift", "codex", "claude helper"],
        excludedNameTokens: [String] = ["betaenrollment"]
    ) {
        self.knownTokens = knownTokens
        self.weakArgumentTokens = weakArgumentTokens
        self.helperNames = helperNames
        self.excludedNameTokens = excludedNameTokens
    }

    public func classify(_ allRecords: [ProcessRecord]) -> [ClassifiedProcess] {
        let records = allRecords.filter { !isExcluded($0) }
        let recordsByPID = Dictionary(uniqueKeysWithValues: records.map { ($0.pid, $0) })
        let knownClassifications = classifyKnown(records)
        let knownPIDs = Set(knownClassifications.map(\.record.pid))
        let knownNameByPID = Dictionary(uniqueKeysWithValues: knownClassifications.map { ($0.record.pid, displayName(for: $0.record)) })
        let classifiedByPID = Dictionary(uniqueKeysWithValues: knownClassifications.map { ($0.record.pid, $0) })

        let helperClassifications = records.compactMap { record -> ClassifiedProcess? in
            guard classifiedByPID[record.pid] == nil, isLikelyHelperName(record.commandName),
                  let ancestor = aiAncestor(for: record, recordsByPID: recordsByPID, knownPIDs: knownPIDs)
            else {
                return nil
            }

            let rootName = knownNameByPID[ancestor.pid] ?? displayName(for: ancestor)
            let relation = record.ppid == ancestor.pid ? "Child" : "Descendant"
            return ClassifiedProcess(record: record, confidence: .likelyHelper, reason: "\(relation) of \(rootName)", rootName: rootName)
        }

        let alreadyClassified = Set((knownClassifications + helperClassifications).map(\.record.pid))
        let possibleClassifications = records.compactMap { record -> ClassifiedProcess? in
            guard !alreadyClassified.contains(record.pid) else { return nil }
            if record.commandName == "llama-server" {
                return ClassifiedProcess(record: record, confidence: .possibleHelper,
                    reason: "Process name observed; backend identity and inference not verified",
                    rootName: "llama.cpp (process observed)")
            }
            guard hasWeakArgumentMatch(record) else { return nil }

            let rootName = aiAncestor(for: record, recordsByPID: recordsByPID, knownPIDs: knownPIDs)
                .flatMap { knownNameByPID[$0.pid] }
            return ClassifiedProcess(
                record: record,
                confidence: .possibleHelper,
                reason: rootName.map { "AI-related arguments under \($0)" } ?? "Matched AI-related command arguments",
                rootName: rootName
            )
        }

        return (knownClassifications + helperClassifications + possibleClassifications).sorted {
            if $0.record.cpuPercent != $1.record.cpuPercent {
                return $0.record.cpuPercent > $1.record.cpuPercent
            }
            return $0.record.pid < $1.record.pid
        }
    }

    private func classifyKnown(_ records: [ProcessRecord]) -> [ClassifiedProcess] {
        records.compactMap { record in
            guard let token = knownMatch(for: record) else { return nil }
            let canonical = productName(for: record, matchedToken: token)
            return ClassifiedProcess(record: record, confidence: .knownAI, reason: "Known AI app: \(canonical)", rootName: canonical)
        }
    }

    private func knownMatch(for record: ProcessRecord) -> String? {
        if let exactProcess = exactKnownProcess(for: record) {
            return exactProcess.rawValue
        }

        let executableToken = record.arguments.split(separator: " ").first.map(String.init) ?? ""
        let executableName = URL(fileURLWithPath: executableToken).lastPathComponent
        let haystack = "\(record.commandName) \(executableName)".lowercased()
        return knownTokens.first { haystack.contains($0) }
    }

    private func exactKnownProcess(for record: ProcessRecord) -> ExactKnownProcess? {
        let executable = URL(fileURLWithPath: record.arguments.split(separator: " ").first.map(String.init) ?? "").lastPathComponent
        if record.commandName == "LocalOCR Studio" || executable == "LocalOCR Studio" { return .localOCRStudio }
        if record.commandName == "localocr-mcp" || executable == "localocr-mcp" { return .localOCRMCP }
        if record.commandName == "localocr" || executable == "localocr" { return .localOCRCLI }
        return nil
    }

    private func hasWeakArgumentMatch(_ record: ProcessRecord) -> Bool {
        let haystack = record.arguments.lowercased()
        return weakArgumentTokens.contains { containsWordBounded($0, in: haystack) }
    }

    private func containsWordBounded(_ token: String, in haystack: String) -> Bool {
        var searchRange = haystack.startIndex..<haystack.endIndex
        while let range = haystack.range(of: token, range: searchRange) {
            let boundedBefore = range.lowerBound == haystack.startIndex || !isWordCharacter(haystack[haystack.index(before: range.lowerBound)])
            let boundedAfter = range.upperBound == haystack.endIndex || !isWordCharacter(haystack[range.upperBound])
            if boundedBefore && boundedAfter { return true }
            searchRange = range.upperBound..<haystack.endIndex
        }
        return false
    }

    private func isWordCharacter(_ character: Character) -> Bool {
        character.isLetter || character.isNumber
    }

    private func isExcluded(_ record: ProcessRecord) -> Bool {
        let name = record.commandName.lowercased()
        return excludedNameTokens.contains { name.contains($0) }
    }

    private func isLikelyHelperName(_ commandName: String) -> Bool {
        let lowercased = commandName.lowercased()
        return helperNames.contains(lowercased) || lowercased.contains("helper") || lowercased.contains("renderer") || lowercased.contains("service")
    }

    private func aiAncestor(for record: ProcessRecord, recordsByPID: [Int: ProcessRecord], knownPIDs: Set<Int>) -> ProcessRecord? {
        var currentParent = record.ppid
        var seen = Set<Int>()
        while currentParent > 0 && !seen.contains(currentParent) {
            seen.insert(currentParent)
            guard let parent = recordsByPID[currentParent] else { return nil }
            if knownPIDs.contains(parent.pid) { return parent }
            currentParent = parent.ppid
        }
        return nil
    }

    private func displayName(for record: ProcessRecord) -> String {
        productName(for: record, matchedToken: knownMatch(for: record) ?? record.commandName)
    }

    private func productName(for record: ProcessRecord, matchedToken token: String) -> String {
        let arguments = record.arguments.lowercased()
        if arguments.contains("/chatgpt classic.app/") { return "ChatGPT Classic" }
        if arguments.contains("/codex.app/") || arguments.contains("/chatgpt.app/") { return "ChatGPT / Codex" }
        return canonicalName(for: token)
    }

    private func canonicalName(for token: String) -> String {
        switch token.lowercased() {
        case "chatgpt classic": "ChatGPT Classic"
        case "localocr studio": "LocalOCR Studio"
        case "localocr mcp": "LocalOCR MCP"
        case "localocr cli": "LocalOCR CLI"
        case "claude": "Claude"
        case "codex": "Codex"
        case "chatgpt": "ChatGPT"
        case "ollama": "Ollama"
        case "lm studio", "lmstudio": "LM Studio"
        case "cursor": "Cursor"
        case "anthropic": "Anthropic"
        case "microsoft 365 copilot": "Microsoft 365 Copilot"
        case "github copilot": "GitHub Copilot"
        case "copilot": "Copilot"
        case "plaud": "PLAUD"
        case "perplexity": "Perplexity"
        case "gemini": "Gemini"
        case "grok": "Grok"
        case "poe": "Poe"
        case "windsurf": "Windsurf"
        case "jan": "Jan"
        case "msty": "Msty"
        case "open webui", "open-webui": "Open WebUI"
        case "draw things": "Draw Things"
        case "diffusionbee": "DiffusionBee"
        default: token
        }
    }
}
