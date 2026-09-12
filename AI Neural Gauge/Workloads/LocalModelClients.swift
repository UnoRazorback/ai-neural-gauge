import CFNetwork
import Foundation
import Network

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

    static func hasModelsWithoutActivityState(fromJSON data: Data) -> Bool {
        guard
            let json = try? JSONSerialization.jsonObject(with: data),
            let object = json as? [String: Any],
            let models = object["data"] as? [[String: Any]],
            !models.isEmpty
        else {
            return false
        }
        return models.allSatisfy { $0["id"] is String && $0["state"] == nil }
    }
}

enum LoopbackResponse: Equatable, Sendable {
    case response(statusCode: Int, data: Data)
    case noResponse
    case transportFailure
    case connectionRefused
    case timedOut
    case responseTooLarge
}

public struct OllamaStatusClient: LocalModelSampling, Sendable {
    private let responseLoader: @Sendable (URL) -> LoopbackResponse

    public init() {
        responseLoader = LoopbackClient.load
    }

    init(responseLoader: @escaping @Sendable (URL) -> LoopbackResponse) {
        self.responseLoader = responseLoader
    }

    public func sample(now: Date) -> LocalModelSourceSample {
        LocalModelResponseClassifier.sample(
            response: responseLoader(URL(string: "http://127.0.0.1:11434/api/ps")!),
            backend: .ollama,
            sampledAt: now,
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

    public func sample(now: Date) -> LocalModelSourceSample {
        LocalModelResponseClassifier.sample(
            response: responseLoader(URL(string: "http://127.0.0.1:1234/api/v0/models")!),
            backend: .lmStudio,
            sampledAt: now,
            parser: LMStudioResponseParser.parsedActivities,
            activityUnavailable: LMStudioResponseParser.hasModelsWithoutActivityState
        )
    }
}

private enum LocalModelResponseClassifier {
    static func sample(
        response: LoopbackResponse,
        backend: LocalBackendKind,
        sampledAt: Date,
        parser: @Sendable (Data) -> [WorkloadActivity]?,
        activityUnavailable: @Sendable (Data) -> Bool = { _ in false }
    ) -> LocalModelSourceSample {
        switch response {
        case let .response(statusCode, data):
            guard (200 ..< 300).contains(statusCode) else {
                return .failed(
                    backend: backend,
                    message: "Local endpoint returned an unsuccessful response.",
                    sampledAt: sampledAt
                )
            }
            guard let activities = parser(data) else {
                if activityUnavailable(data) {
                    return LocalModelSourceSample(
                        activities: [],
                        availability: .available,
                        backendState: LocalBackendState(
                            backend: backend,
                            status: .activityUnavailable,
                            model: nil,
                            provenance: .backendReported,
                            sampledAt: sampledAt,
                            isStale: false,
                            failureMessage: nil
                        )
                    )
                }
                return .failed(
                    backend: backend,
                    message: "Local endpoint returned malformed data.",
                    sampledAt: sampledAt
                )
            }
            guard let model = activities.first?.model else {
                return .idle(backend: backend, sampledAt: sampledAt)
            }
            return LocalModelSourceSample(
                activities: activities,
                availability: .available,
                backendState: LocalBackendState(
                    backend: backend,
                    status: .loaded,
                    model: model,
                    provenance: .backendReported,
                    sampledAt: sampledAt,
                    isStale: false,
                    failureMessage: nil
                )
            )
        case .noResponse:
            return .failed(
                backend: backend,
                message: "Local endpoint did not provide a response.",
                sampledAt: sampledAt
            )
        case .transportFailure, .connectionRefused:
            return .failed(
                backend: backend,
                message: "Local endpoint could not be reached.",
                sampledAt: sampledAt
            )
        case .timedOut:
            return .failed(
                backend: backend,
                message: "Local endpoint timed out.",
                sampledAt: sampledAt
            )
        case .responseTooLarge:
            return .failed(
                backend: backend,
                message: "Local endpoint response exceeded the safety limit.",
                sampledAt: sampledAt
            )
        }
    }
}

private enum LoopbackClient {
    private static let transport = LoopbackHTTPTransport()

    static func load(url: URL) -> LoopbackResponse {
        transport.load(url: url)
    }
}

final class LoopbackHTTPTransport: @unchecked Sendable {
    private let deadline: TimeInterval
    private let maximumResponseBytes: Int
    private let configurationFactory: @Sendable () -> URLSessionConfiguration

    init(
        deadline: TimeInterval = 1,
        maximumResponseBytes: Int = 1_048_576,
        configurationFactory: @escaping @Sendable () -> URLSessionConfiguration = {
            .ephemeral
        }
    ) {
        precondition(deadline > 0)
        precondition(maximumResponseBytes > 0)
        self.deadline = deadline
        self.maximumResponseBytes = maximumResponseBytes
        self.configurationFactory = configurationFactory
    }

    func load(url: URL) -> LoopbackResponse {
        guard Self.isNumericLoopbackHTTPURL(url) else {
            return .transportFailure
        }

        let state = LoopbackRequestState(maximumResponseBytes: maximumResponseBytes)
        let delegate = LoopbackSessionDelegate(state: state)
        let delegateQueue = OperationQueue()
        delegateQueue.name = "AI Neural Gauge loopback transport"
        delegateQueue.maxConcurrentOperationCount = 1

        let configuration = configurationFactory()
        Self.disableProxyRouting(on: configuration)
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.httpMaximumConnectionsPerHost = 1
        configuration.timeoutIntervalForRequest = deadline + 1
        configuration.timeoutIntervalForResource = deadline + 1

        let session = URLSession(
            configuration: configuration,
            delegate: delegate,
            delegateQueue: delegateQueue
        )
        var request = URLRequest(
            url: url,
            cachePolicy: .reloadIgnoringLocalCacheData,
            timeoutInterval: deadline + 1
        )
        request.httpShouldHandleCookies = false
        let task = session.dataTask(with: request)
        task.resume()

        guard state.wait(timeout: deadline) else {
            state.complete(.timedOut)
            task.cancel()
            session.invalidateAndCancel()
            return .timedOut
        }

        let response = state.response
        session.finishTasksAndInvalidate()
        return response
    }

    private static func disableProxyRouting(on configuration: URLSessionConfiguration) {
        configuration.connectionProxyDictionary = [
            kCFNetworkProxiesHTTPEnable as String: false,
            kCFNetworkProxiesHTTPSEnable as String: false,
            kCFNetworkProxiesSOCKSEnable as String: false,
            kCFNetworkProxiesProxyAutoConfigEnable as String: false,
            kCFNetworkProxiesProxyAutoDiscoveryEnable as String: false
        ]
        if #available(macOS 14.0, *) {
            configuration.proxyConfigurations = []
        }
    }

    private static func isNumericLoopbackHTTPURL(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "http",
              url.user == nil,
              url.password == nil,
              url.port != nil,
              let host = url.host?.lowercased()
        else {
            return false
        }
        return host == "127.0.0.1" || host == "::1" || host == "[::1]"
    }
}

private final class LoopbackSessionDelegate: NSObject, URLSessionDataDelegate, URLSessionTaskDelegate, @unchecked Sendable {
    private let state: LoopbackRequestState

    init(state: LoopbackRequestState) {
        self.state = state
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        state.complete(.transportFailure)
        completionHandler(.cancelAuthenticationChallenge, nil)
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        state.record(response)
        completionHandler(nil)
    }

    func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive response: URLResponse,
        completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
    ) {
        guard let response = response as? HTTPURLResponse else {
            state.complete(.noResponse)
            completionHandler(.cancel)
            return
        }
        guard state.record(response) else {
            completionHandler(.cancel)
            return
        }
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard state.append(data) else {
            dataTask.cancel()
            return
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        state.finish(error: error)
    }
}

private final class LoopbackRequestState: @unchecked Sendable {
    private let lock = NSLock()
    private let completion = DispatchSemaphore(value: 0)
    private let maximumResponseBytes: Int
    private var statusCode: Int?
    private var data = Data()
    private var completedResponse: LoopbackResponse?

    init(maximumResponseBytes: Int) {
        self.maximumResponseBytes = maximumResponseBytes
    }

    var response: LoopbackResponse {
        lock.lock()
        defer { lock.unlock() }
        return completedResponse ?? .noResponse
    }

    func wait(timeout: TimeInterval) -> Bool {
        completion.wait(timeout: .now() + timeout) == .success
    }

    @discardableResult
    func record(_ response: HTTPURLResponse) -> Bool {
        lock.lock()
        guard completedResponse == nil else {
            lock.unlock()
            return false
        }
        statusCode = response.statusCode
        let isTooLarge = response.expectedContentLength > Int64(maximumResponseBytes)
        lock.unlock()

        if isTooLarge {
            complete(.responseTooLarge)
            return false
        }
        return true
    }

    func append(_ receivedData: Data) -> Bool {
        lock.lock()
        guard completedResponse == nil else {
            lock.unlock()
            return false
        }
        guard receivedData.count <= maximumResponseBytes - data.count else {
            lock.unlock()
            complete(.responseTooLarge)
            return false
        }
        data.append(receivedData)
        lock.unlock()
        return true
    }

    func finish(error: Error?) {
        let response: LoopbackResponse
        if let urlError = error as? URLError, urlError.code == .timedOut {
            response = .timedOut
        } else if let urlError = error as? URLError, urlError.code == .cannotConnectToHost {
            response = .connectionRefused
        } else if error != nil {
            response = .transportFailure
        } else {
            lock.lock()
            let statusCode = self.statusCode
            let data = self.data
            lock.unlock()
            response = statusCode.map { .response(statusCode: $0, data: data) } ?? .noResponse
        }
        complete(response)
    }

    func complete(_ response: LoopbackResponse) {
        lock.lock()
        guard completedResponse == nil else {
            lock.unlock()
            return
        }
        completedResponse = response
        lock.unlock()
        completion.signal()
    }
}

/// Metadata observation only: this does not attest the server binary, model file,
/// Metal use, or active inference. Never requests prompts, slots, or model loading.
public struct LlamaCppStatusClient: LocalModelSampling, Sendable {
    private let responseLoader: @Sendable (URL) -> LoopbackResponse

    public init() { responseLoader = LoopbackClient.load }
    init(responseLoader: @escaping @Sendable (URL) -> LoopbackResponse) {
        self.responseLoader = responseLoader
    }

    public func sample(now: Date) -> LocalModelSourceSample {
        var origin = "http://127.0.0.1:8080"
        var health = responseLoader(URL(string: origin + "/health")!)
        // Only refused connections permit family fallback. Once a server answers,
        // bind metadata to that family; never combine observations from two servers.
        if health == .connectionRefused {
            origin = "http://[::1]:8080"
            health = responseLoader(URL(string: origin + "/health")!)
        }
        guard case let .response(status, data) = health, status == 200,
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              object["status"] as? String == "ok" else {
            return .failed(backend: .llamaCpp, message: "llama.cpp health unavailable.", sampledAt: now)
        }
        return LocalModelResponseClassifier.sample(
            response: responseLoader(URL(string: origin + "/v1/models")!),
            backend: .llamaCpp, sampledAt: now, parser: Self.activities
        )
    }

    private static func activities(_ data: Data) -> [WorkloadActivity]? {
        guard let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let models = object["data"] as? [[String: Any]], models.count <= 64 else { return nil }
        var result: [WorkloadActivity] = []
        for model in models {
            guard let id = model["id"] as? String, !id.isEmpty, id.utf8.count <= 512,
                  id.unicodeScalars.allSatisfy({ !CharacterSet.controlCharacters.contains($0) }) else { return nil }
            // Servers may report a model path as their id. Keep only its basename.
            let name = id.replacingOccurrences(of: "\\", with: "/").split(separator: "/").last.map(String.init) ?? ""
            guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            result.append(WorkloadActivity(kind: .llamaCpp, title: name, model: name,
                route: .local, detailNote: "Backend observed · Loaded · Activity unavailable"))
        }
        return result
    }
}
