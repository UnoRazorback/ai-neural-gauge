import Foundation

public enum OllamaResponseParser {
    public static func activities(fromJSON data: Data) -> [WorkloadActivity] {
        parsedActivities(fromJSON: data) ?? []
    }

    static func parsedActivities(fromJSON data: Data) -> [WorkloadActivity]? {
        guard
            let json = try? JSONSerialization.jsonObject(with: data),
            let object = json as? [String: Any],
            let models = object["models"] as? [[String: Any]]
        else {
            return nil
        }

        var activities: [WorkloadActivity] = []
        for model in models {
            guard let name = model["name"] as? String else { return nil }
            activities.append(
                WorkloadActivity(
                    kind: .ollama,
                    title: name,
                    model: name,
                    route: .local,
                    memoryBytes: (model["size_vram"] as? NSNumber)?.int64Value
                )
            )
        }
        return activities
    }
}

public enum LMStudioResponseParser {
    public static func activities(fromJSON data: Data) -> [WorkloadActivity] {
        parsedActivities(fromJSON: data) ?? []
    }

    static func parsedActivities(fromJSON data: Data) -> [WorkloadActivity]? {
        guard
            let json = try? JSONSerialization.jsonObject(with: data),
            let object = json as? [String: Any],
            let models = object["data"] as? [[String: Any]]
        else {
            return nil
        }

        var activities: [WorkloadActivity] = []
        for model in models {
            guard
                let id = model["id"] as? String,
                let state = model["state"] as? String
            else {
                return nil
            }
            guard state == "loaded" else { continue }
            activities.append(
                WorkloadActivity(
                    kind: .lmStudio,
                    title: id,
                    model: id,
                    route: .local
                )
            )
        }
        return activities
    }
}

enum LoopbackResponse: Sendable {
    case response(statusCode: Int, data: Data)
    case noResponse
    case transportFailure
    case timedOut
}

public struct OllamaStatusClient: LocalModelSampling, Sendable {
    private let responseLoader: @Sendable (URL) -> LoopbackResponse

    public init() {
        responseLoader = LoopbackClient.load
    }

    init(responseLoader: @escaping @Sendable (URL) -> LoopbackResponse) {
        self.responseLoader = responseLoader
    }

    public func sample() -> LocalModelSourceSample {
        LocalModelResponseClassifier.sample(
            response: responseLoader(URL(string: "http://127.0.0.1:11434/api/ps")!),
            parser: OllamaResponseParser.parsedActivities
        )
    }
}

public struct LMStudioStatusClient: LocalModelSampling, Sendable {
    private let responseLoader: @Sendable (URL) -> LoopbackResponse

    public init() {
        responseLoader = LoopbackClient.load
    }

    init(responseLoader: @escaping @Sendable (URL) -> LoopbackResponse) {
        self.responseLoader = responseLoader
    }

    public func sample() -> LocalModelSourceSample {
        LocalModelResponseClassifier.sample(
            response: responseLoader(URL(string: "http://127.0.0.1:1234/api/v0/models")!),
            parser: LMStudioResponseParser.parsedActivities
        )
    }
}

private enum LocalModelResponseClassifier {
    static func sample(
        response: LoopbackResponse,
        parser: @Sendable (Data) -> [WorkloadActivity]?
    ) -> LocalModelSourceSample {
        switch response {
        case let .response(statusCode, data):
            guard (200 ..< 300).contains(statusCode) else {
                return .failed(message: "Local endpoint returned an unsuccessful response.")
            }
            guard let activities = parser(data) else {
                return .failed(message: "Local endpoint returned malformed data.")
            }
            return LocalModelSourceSample(
                activities: activities,
                availability: .available
            )
        case .noResponse:
            return .failed(message: "Local endpoint did not provide a response.")
        case .transportFailure:
            return .failed(message: "Local endpoint could not be reached.")
        case .timedOut:
            return .failed(message: "Local endpoint timed out.")
        }
    }
}

private enum LoopbackClient {
    static func load(url: URL) -> LoopbackResponse {
        var request = URLRequest(url: url)
        request.timeoutInterval = 1
        let box = LoopbackResponseBox()
        let semaphore = DispatchSemaphore(value: 0)

        URLSession.shared.dataTask(with: request) { data, response, error in
            let result: LoopbackResponse
            if let urlError = error as? URLError, urlError.code == .timedOut {
                result = .timedOut
            } else if error != nil {
                result = .transportFailure
            } else if let response = response as? HTTPURLResponse, let data {
                result = .response(statusCode: response.statusCode, data: data)
            } else {
                result = .noResponse
            }
            box.set(result)
            semaphore.signal()
        }.resume()

        guard semaphore.wait(timeout: .now() + 1.5) == .success else {
            return .timedOut
        }
        return box.get()
    }
}

private final class LoopbackResponseBox: @unchecked Sendable {
    private let lock = NSLock()
    private var response: LoopbackResponse = .noResponse

    func set(_ response: LoopbackResponse) {
        lock.lock()
        self.response = response
        lock.unlock()
    }

    func get() -> LoopbackResponse {
        lock.lock()
        defer { lock.unlock() }
        return response
    }
}
