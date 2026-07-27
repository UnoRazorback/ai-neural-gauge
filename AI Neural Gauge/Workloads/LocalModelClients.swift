import Foundation

public enum OllamaResponseParser {
    public static func activities(fromJSON data: Data) -> [WorkloadActivity] {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let models = object["models"] as? [[String: Any]] else { return [] }
        return models.compactMap { model in
            guard let name = model["name"] as? String else { return nil }
            return WorkloadActivity(kind: .ollama, title: name, model: name, route: .local, memoryBytes: (model["size_vram"] as? NSNumber)?.int64Value)
        }
    }
}

public enum LMStudioResponseParser {
    public static func activities(fromJSON data: Data) -> [WorkloadActivity] {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let models = object["data"] as? [[String: Any]] else { return [] }
        return models.compactMap { model in
            guard let id = model["id"] as? String, model["state"] as? String == "loaded" else { return nil }
            return WorkloadActivity(kind: .lmStudio, title: id, model: id, route: .local)
        }
    }
}

public struct OllamaStatusClient: Sendable {
    public init() {}
    public func sample() -> [WorkloadActivity] { LoopbackClient.load(url: URL(string: "http://127.0.0.1:11434/api/ps")!, parser: OllamaResponseParser.activities) }
}

public struct LMStudioStatusClient: Sendable {
    public init() {}
    public func sample() -> [WorkloadActivity] { LoopbackClient.load(url: URL(string: "http://127.0.0.1:1234/api/v0/models")!, parser: LMStudioResponseParser.activities) }
}

private enum LoopbackClient {
    static func load(url: URL, parser: @escaping @Sendable (Data) -> [WorkloadActivity]) -> [WorkloadActivity] {
        var request = URLRequest(url: url)
        request.timeoutInterval = 1
        let box = ActivityBox()
        let semaphore = DispatchSemaphore(value: 0)
        URLSession.shared.dataTask(with: request) { data, _, _ in
            if let data { box.set(parser(data)) }
            semaphore.signal()
        }.resume()
        _ = semaphore.wait(timeout: .now() + 1.5)
        return box.get()
    }
}

private final class ActivityBox: @unchecked Sendable {
    private let lock = NSLock()
    private var activities = [WorkloadActivity]()
    func set(_ activities: [WorkloadActivity]) { lock.lock(); self.activities = activities; lock.unlock() }
    func get() -> [WorkloadActivity] { lock.lock(); defer { lock.unlock() }; return activities }
}
