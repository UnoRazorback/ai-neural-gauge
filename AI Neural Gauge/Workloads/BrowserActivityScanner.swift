import Foundation

public struct BrowserTab: Equatable, Sendable {
    public let browser: String
    public let title: String
    public let url: String

    public init(browser: String, title: String, url: String) {
        self.browser = browser
        self.title = title
        self.url = url
    }
}

public enum AIWebActivityClassifier {
    public static func activity(for tab: BrowserTab, observedAt: Date = .now) -> WorkloadActivity? {
        guard let host = URLComponents(string: tab.url)?.host?.lowercased() else { return nil }
        let path = URLComponents(string: tab.url)?.path.lowercased() ?? ""
        let (kind, service): (WorkloadActivity.Kind, String)
        switch (host, path) {
        case let (host, path) where isHost(host, "chatgpt.com") && path.hasPrefix("/codex"): (kind, service) = (.codexWeb, "Codex")
        case let (host, _) where isHost(host, "chatgpt.com"): (kind, service) = (.chatGPTWeb, "ChatGPT")
        case let (host, _) where isHost(host, "claude.ai") || isHost(host, "claude.com"): (kind, service) = (.claudeWeb, "Claude")
        case let (host, _) where isHost(host, "web.plaud.ai"): (kind, service) = (.plaudWeb, "PLAUD")
        case let (host, _) where isHost(host, "gemini.google.com"): (kind, service) = (.geminiWeb, "Gemini")
        case let (host, _) where isHost(host, "notebooklm.google.com"): (kind, service) = (.notebookLMWeb, "NotebookLM")
        case let (host, _) where isHost(host, "copilot.microsoft.com") || isHost(host, "m365.cloud.microsoft"): (kind, service) = (.copilotWeb, "Microsoft Copilot")
        case let (host, _) where isHost(host, "perplexity.ai"): (kind, service) = (.perplexityWeb, "Perplexity")
        case let (host, _) where isHost(host, "grok.com"): (kind, service) = (.grokWeb, "Grok")
        case let (host, _) where isHost(host, "poe.com") || isHost(host, "meta.ai"): (kind, service) = (.otherAIWeb, "AI web app")
        case let (host, path) where isHost(host, "github.com") && path.hasPrefix("/copilot"): (kind, service) = (.otherAIWeb, "GitHub Copilot")
        default: return nil
        }
        // `tab.title` and `tab.url` are intentionally transient classification input only.
        return WorkloadActivity(kind: kind, title: tab.browser, route: .cloud, lastActivity: observedAt, detailNote: service)
    }

    private static func isHost(_ host: String, _ domain: String) -> Bool { host == domain || host.hasSuffix(".\(domain)") }
}

public struct BrowserActivitySample: Equatable, Sendable {
    public let activities: [WorkloadActivity]
    public let availability: SourceAvailability
}

public final class BrowserActivityScanner: @unchecked Sendable {
    private let commandRunner: @Sendable ([String]) throws -> String
    private let pollInterval: TimeInterval
    private let lock = NSLock()
    private var lastScan = Date.distantPast
    private var cached = BrowserActivitySample(activities: [], availability: .available)

    public init(pollInterval: TimeInterval = 5) {
        self.pollInterval = max(5, pollInterval)
        self.commandRunner = Self.runCommand
    }

    public init(pollInterval: TimeInterval = 5, commandRunner: @escaping @Sendable ([String]) throws -> String) {
        self.pollInterval = max(5, pollInterval)
        self.commandRunner = commandRunner
    }

    public func scan(now: Date = .now) async -> BrowserActivitySample {
        await Task.detached { [self] in scanSynchronously(now: now) }.value
    }

    private func scanSynchronously(now: Date) -> BrowserActivitySample {
        lock.lock()
        defer { lock.unlock() }
        guard now.timeIntervalSince(lastScan) >= pollInterval else { return cached }
        lastScan = now
        do {
            let output = try commandRunner(["/usr/bin/osascript", "-l", "JavaScript", "-e", Self.browserScript])
            guard let decoded = Self.decode(output) else {
                cached = BrowserActivitySample(activities: [], availability: .failed(message: "Browser activity could not be read."))
                return cached
            }
            guard !decoded.automationDenied else {
                cached = BrowserActivitySample(activities: [], availability: .permissionDenied(message: "Browser activity requires Automation access."))
                return cached
            }
            guard !decoded.automationFailed else {
                cached = BrowserActivitySample(activities: [], availability: .failed(message: "Browser activity could not be read."))
                return cached
            }
            guard decoded.automationExercised else {
                cached = BrowserActivitySample(
                    activities: [],
                    availability: .unsupported(
                        message: "No supported browser is running; browser automation was not exercised."
                    )
                )
                return cached
            }
            var seen = Set<String>()
            let activities = decoded.tabs.compactMap { object -> WorkloadActivity? in
                guard let browser = object["browser"], let title = object["title"], let url = object["url"], let activity = AIWebActivityClassifier.activity(for: BrowserTab(browser: browser, title: title, url: url), observedAt: now) else { return nil }
                return seen.insert("\(activity.kind.rawValue)|\(activity.title)").inserted ? activity : nil
            }
            cached = BrowserActivitySample(activities: activities, availability: .available)
        } catch {
            cached = BrowserActivitySample(activities: [], availability: Self.availability(for: error))
        }
        return cached
    }

    private static func decode(_ output: String) -> (
        tabs: [[String: String]],
        automationDenied: Bool,
        automationFailed: Bool,
        automationExercised: Bool
    )? {
        guard let data = output.data(using: .utf8), let object = try? JSONSerialization.jsonObject(with: data) else {
            return nil
        }
        // Accept the old array shape so callers with a custom runner remain compatible.
        if let tabs = object as? [[String: String]] {
            return (tabs, false, false, !tabs.isEmpty)
        }
        guard let response = object as? [String: Any], let tabs = response["tabs"] as? [[String: String]] else {
            return nil
        }
        return (
            tabs,
            response["automationDenied"] as? Bool == true,
            response["automationFailed"] as? Bool == true,
            response["automationExercised"] as? Bool == true || !tabs.isEmpty
        )
    }

    private static func availability(for error: Error) -> SourceAvailability {
        let text: String
        if case let BrowserScanError.failed(message) = error { text = message.lowercased() } else { text = "" }
        if text.contains("not authorized") || text.contains("not permitted") || text.contains("apple events") || text.contains("automation") {
            return .permissionDenied(message: "Browser activity requires Automation access.")
        }
        return .failed(message: "Browser activity could not be read.")
    }

    private static func runCommand(_ arguments: [String]) throws -> String {
        guard let executable = arguments.first else { return "[]" }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = Array(arguments.dropFirst())
        let output = Pipe()
        let error = Pipe()
        process.standardOutput = output
        process.standardError = error
        try process.run()
        let outputData = output.fileHandleForReading.readDataToEndOfFile()
        let errorData = error.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            let message = String(data: errorData, encoding: .utf8) ?? "osascript failed"
            throw BrowserScanError.failed(message)
        }
        return String(data: outputData, encoding: .utf8) ?? "[]"
    }

    private static let browserScript = #"""
    const results = [];
    var automationDenied = false;
    var automationFailed = false;
    var automationExercised = false;
    function denied(error) {
      const message = String(error || "").toLowerCase();
      return message.includes("not authorized") || message.includes("not permitted") || message.includes("apple events") || message.includes("automation");
    }
    function record(error) { if (denied(error)) automationDenied = true; else automationFailed = true; }
    function add(browser, title, url) { if (url) results.push({browser: browser, title: String(title || ""), url: String(url)}); }
    function chromium(name) {
      var app;
      try { app = Application(name); if (!app.running()) return; }
      catch (error) { if (denied(error)) record(error); return; }
      try {
        const windows = app.windows();
        automationExercised = true;
        windows.forEach(function (window) {
          try { const tab = window.activeTab(); add(name, tab.title(), tab.url()); }
          catch (error) { record(error); }
        });
      } catch (error) { record(error); }
    }
    try {
      const safari = Application("Safari");
      if (safari.running()) {
        try {
          const windows = safari.windows();
          automationExercised = true;
          windows.forEach(function (window) {
            try { const tab = window.currentTab(); add("Safari", tab.name(), tab.url()); }
            catch (error) { record(error); }
          });
        } catch (error) { record(error); }
      }
    } catch (error) { if (denied(error)) record(error); }
    ["Google Chrome", "Microsoft Edge", "Brave Browser", "Arc", "Vivaldi"].forEach(chromium);
    JSON.stringify({
      tabs: results,
      automationDenied: automationDenied,
      automationFailed: automationFailed,
      automationExercised: automationExercised
    });
    """#
}

enum BrowserScanError: Error { case failed(String) }
