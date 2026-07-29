import Foundation

public enum ClaudeCodeSessionParser {
    public static func activity(fromTailLines lines: [String], lastModified: Date) -> WorkloadActivity? {
        var model: String?
        var tokensOut: Int?
        var contextUsed: Int?
        var sawSession = false

        for line in lines.reversed() {
            guard let data = line.data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            else { continue }
            sawSession = true

            guard model == nil, let message = object["message"] as? [String: Any] else { continue }
            model = message["model"] as? String
            if let usage = message["usage"] as? [String: Any] {
                let input = (usage["input_tokens"] as? NSNumber)?.intValue ?? 0
                let cached = (usage["cache_read_input_tokens"] as? NSNumber)?.intValue ?? 0
                let created = (usage["cache_creation_input_tokens"] as? NSNumber)?.intValue ?? 0
                contextUsed = input + cached + created
                tokensOut = (usage["output_tokens"] as? NSNumber)?.intValue
            }
            if model != nil { break }
        }

        guard sawSession else { return nil }
        return WorkloadActivity(kind: .claudeCode, title: "Recent session", model: model, route: .cloudLikely, tokensOut: tokensOut, contextUsedTokens: contextUsed, lastActivity: lastModified)
    }
}

public enum CodexSessionParser {
    public static func activity(fromLines lines: [String], lastModified: Date) -> WorkloadActivity? {
        var model: String?
        var tokensIn: Int?
        var tokensOut: Int?
        var contextUsed: Int?
        var sawSession = false

        for line in lines.reversed() {
            guard let data = line.data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            else { continue }
            sawSession = true
            let payload = object["payload"] as? [String: Any] ?? object
            if model == nil { model = payload["model"] as? String }
            let info = payload["info"] as? [String: Any] ?? payload
            if contextUsed == nil, let last = info["last_token_usage"] as? [String: Any] {
                contextUsed = (last["input_tokens"] as? NSNumber)?.intValue
            }
            if let total = info["total_token_usage"] as? [String: Any] {
                tokensIn = (total["input_tokens"] as? NSNumber)?.intValue
                tokensOut = (total["output_tokens"] as? NSNumber)?.intValue
            }
        }

        guard sawSession else { return nil }
        return WorkloadActivity(kind: .codex, title: "Recent session", model: model, route: .cloudLikely, tokensIn: tokensIn, tokensOut: tokensOut, contextUsedTokens: contextUsed, lastActivity: lastModified)
    }
}

public struct ClaudeCodeSessionScanner: Sendable {
    private let projectsDirectory: URL
    private let maxAge: TimeInterval

    public init(projectsDirectory: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/projects"), maxAge: TimeInterval = 600) {
        self.projectsDirectory = projectsDirectory
        self.maxAge = maxAge
    }

    public func scan(now: Date = .now) -> [WorkloadActivity] {
        guard let directories = try? FileManager.default.contentsOfDirectory(at: projectsDirectory, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else { return [] }
        return directories.compactMap { directory in
            guard let sessions = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles]),
                  let recent = sessions.compactMap({ url -> (URL, Date)? in
                      guard url.pathExtension == "jsonl", let modified = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate, now.timeIntervalSince(modified) <= maxAge else { return nil }
                      return (url, modified)
                  }).max(by: { $0.1 < $1.1 }),
                  let activity = ClaudeCodeSessionParser.activity(fromTailLines: JSONLFileReader.tailLines(of: recent.0) ?? [], lastModified: recent.1)
            else { return nil }
            return activity
        }.sorted { ($0.lastActivity ?? .distantPast) > ($1.lastActivity ?? .distantPast) }
    }
}

public struct CodexSessionScanner: Sendable {
    private let sessionsDirectory: URL
    private let maxAge: TimeInterval
    private let maxSessions: Int

    public init(sessionsDirectory: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex/sessions"), maxAge: TimeInterval = 600, maxSessions: Int = 5) {
        self.sessionsDirectory = sessionsDirectory
        self.maxAge = maxAge
        self.maxSessions = maxSessions
    }

    public func scan(now: Date = .now) -> [WorkloadActivity] {
        guard let enumerator = FileManager.default.enumerator(at: sessionsDirectory, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles]) else { return [] }
        let recent = enumerator.compactMap { item -> (URL, Date)? in
            guard let url = item as? URL, url.pathExtension == "jsonl", let modified = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate, now.timeIntervalSince(modified) <= maxAge else { return nil }
            return (url, modified)
        }.sorted { $0.1 > $1.1 }.prefix(maxSessions)
        return recent.compactMap { url, modified in
            JSONLFileReader.headAndTailLines(of: url).flatMap { CodexSessionParser.activity(fromLines: $0, lastModified: modified) }
        }
    }
}

enum JSONLFileReader {
    static func tailLines(of url: URL, bytes: Int = 131_072) -> [String]? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        let size = (try? handle.seekToEnd()) ?? 0
        try? handle.seek(toOffset: size > UInt64(bytes) ? size - UInt64(bytes) : 0)
        guard let data = try? handle.readToEnd(), let text = String(data: data, encoding: .utf8) else { return nil }
        return text.split(whereSeparator: \.isNewline).map(String.init)
    }

    static func headAndTailLines(of url: URL, tailBytes: Int = 131_072, headBytes: Int = 16_384) -> [String]? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        let size = (try? handle.seekToEnd()) ?? 0
        if size <= UInt64(headBytes + tailBytes) { return tailLines(of: url, bytes: headBytes + tailBytes) }
        try? handle.seek(toOffset: 0)
        guard let head = try? handle.read(upToCount: headBytes), let headText = String(data: head, encoding: .utf8) else { return nil }
        try? handle.seek(toOffset: size - UInt64(tailBytes))
        guard let tail = try? handle.readToEnd(), let tailText = String(data: tail, encoding: .utf8) else { return nil }
        return headText.split(whereSeparator: \.isNewline).dropLast().map(String.init) + tailText.split(whereSeparator: \.isNewline).dropFirst().map(String.init)
    }
}
