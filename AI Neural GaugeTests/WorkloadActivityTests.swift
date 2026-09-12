import CFNetwork
import Network
import XCTest
@testable import AI_Neural_Gauge

final class WorkloadActivityTests: XCTestCase {
    func testLlamaMetadataIsLoadedNotActiveAndDoesNotExposePaths() {
        let client = LlamaCppStatusClient(responseLoader: { url in
            XCTAssertEqual(url.port, 8080)
            XCTAssertEqual(url.host, "127.0.0.1")
            if url.path == "/health" { return .response(statusCode: 200, data: Data(#"{"status":"ok"}"#.utf8)) }
            XCTAssertEqual(url.path, "/v1/models")
            return .response(statusCode: 200, data: Data(#"{"data":[{"id":"/private/models/gemma.gguf"}]}"#.utf8))
        })
        let sample = client.sample()
        XCTAssertEqual(sample.backendState.status, .loaded)
        XCTAssertEqual(sample.backendState.model, "gemma.gguf")
        XCTAssertEqual(sample.backendState.provenance, .backendReported)
        XCTAssertNil(sample.activities.first?.memoryBytes)
        XCTAssertNil(DashboardActiveWorkloadSelection.select(from: sample.activities))
        XCTAssertTrue(sample.backendState.displayText(now: .now).contains("activity unavailable"))
    }

    func testLlamaIPv6FallbackOnlyOnConnectionRefused() {
        let client = LlamaCppStatusClient(responseLoader: { url in
            if url.host == "127.0.0.1" { return .connectionRefused }
            XCTAssertEqual(url.absoluteString.hasPrefix("http://[::1]:8080/"), true)
            XCTAssertEqual(url.port, 8080)
            return .response(statusCode: 200, data: Data((url.path == "/health" ? #"{"status":"ok"}"# : #"{"data":[{"id":"gpt-oss"}]}"#).utf8))
        })
        XCTAssertEqual(client.sample().backendState.model, "gpt-oss")
        for failure: LoopbackResponse in [.transportFailure, .timedOut, .responseTooLarge,
            .response(statusCode: 302, data: Data()), .response(statusCode: 401, data: Data()),
            .response(statusCode: 503, data: Data()), .response(statusCode: 200, data: Data(#"{"status":"loading model"}"#.utf8))] {
            let rejected = LlamaCppStatusClient(responseLoader: { url in
                XCTAssertEqual(url.host, "127.0.0.1")
                XCTAssertEqual(url.path, "/health")
                return failure
            }).sample()
            XCTAssertEqual(rejected.backendState.status, .disconnected)
            XCTAssertTrue(rejected.activities.isEmpty)
        }
    }

    func testLlamaRejectsMalformedMetadata() {
        for json in [#"{}"#, #"{"data":[{}]}"#, #"{"data":[{"id":""}]}"#, #"{"data":[{"id":"a\nb"}]}"#] {
            let sample = LlamaCppStatusClient(responseLoader: { url in
                .response(statusCode: 200, data: Data((url.path == "/health" ? #"{"status":"ok"}"# : json).utf8))
            }).sample()
            XCTAssertEqual(sample.backendState.status, .disconnected)
        }
    }

    func testLoopbackTransportRejectsAuthenticationChallenge() throws {
        let server = try LoopbackHTTPTestServer(response: .authenticationRequired)
        let result = LoopbackHTTPTransport().load(url: server.url)
        XCTAssertEqual(result, .transportFailure)
        XCTAssertEqual(server.requestCount, 1)
    }

    func testLoopbackTransportSupportsIPv6AndRejectsRemoteURLs() throws {
        let server = try LoopbackHTTPTestServer(response: .ok(Data("ok".utf8)))
        let transport = LoopbackHTTPTransport()
        XCTAssertEqual(transport.load(url: URL(string: "http://[::1]:\(server.port)/test")!), .response(statusCode: 200, data: Data("ok".utf8)))
        for url in ["http://localhost:8080/health", "http://192.0.2.1:8080/health", "https://127.0.0.1:8080/health", "http://user:pass@127.0.0.1:8080/health"] {
            XCTAssertEqual(transport.load(url: URL(string: url)!), .transportFailure)
        }
    }

    func testLlamaCppIsANamedBackend() {
        XCTAssertNotNil(LocalBackendKind(rawValue: "llama.cpp"))
    }

    func testRecentOnlyLocalAIActivityDoesNotPopulateActiveWorkload() {
        let recent = WorkloadActivity(
            kind: .localAIActivity,
            title: "Apple Foundation Models · Participating app",
            route: .local,
            detailNote: "Summarizing · On device · Completed 12 minutes ago",
            sourceID: "recent-local-ai",
            provenance: .appReported
        )

        XCTAssertNil(DashboardActiveWorkloadSelection.select(from: [recent]))
    }

    func testActiveLocalAIActivityPopulatesActiveWorkload() {
        let active = WorkloadActivity(
            kind: .localAIActivity,
            title: "Apple Foundation Models · Participating app",
            route: .local,
            detailNote: "Summarizing · On device · Active",
            sourceID: "active-local-ai",
            provenance: .appReported
        )

        XCTAssertEqual(
            DashboardActiveWorkloadSelection.select(from: [active])?.sourceID,
            "active-local-ai"
        )
    }

    func testParsesClaudeCodeSessionTailWithoutPersistingProjectPath() {
        let activity = ClaudeCodeSessionParser.activity(
            fromTailLines: [
                #"{"type":"assistant","cwd":"/Users/example/private-project","message":{"model":"claude-opus","usage":{"input_tokens":12,"cache_read_input_tokens":38000,"cache_creation_input_tokens":500,"output_tokens":420}}}"#
            ],
            lastModified: .fixture
        )

        XCTAssertEqual(activity?.kind, .claudeCode)
        XCTAssertEqual(activity?.title, "Recent session")
        XCTAssertEqual(activity?.model, "claude-opus")
        XCTAssertEqual(activity?.contextUsedTokens, 38_512)
        XCTAssertEqual(activity?.tokensOut, 420)
        XCTAssertEqual(activity?.route, .cloudLikely)
        XCTAssertFalse(activity?.nameDisplay.contains("private-project") == true)
    }

    func testParsesCodexRolloutIntoActivityWithoutPersistingProjectPath() {
        let activity = CodexSessionParser.activity(
            fromLines: [
                #"{"type":"session_meta","payload":{"cwd":"/Users/example/secret-project"}}"#,
                #"{"type":"turn_context","payload":{"model":"gpt-5.4"}}"#,
                #"{"type":"event_msg","payload":{"info":{"total_token_usage":{"input_tokens":24938106,"output_tokens":82871},"last_token_usage":{"input_tokens":30261}}}}"#
            ],
            lastModified: .fixture
        )

        XCTAssertEqual(activity?.kind, .codex)
        XCTAssertEqual(activity?.title, "Recent session")
        XCTAssertEqual(activity?.model, "gpt-5.4")
        XCTAssertEqual(activity?.contextUsedTokens, 30_261)
        XCTAssertEqual(activity?.tokensIn, 24_938_106)
        XCTAssertEqual(activity?.tokensOut, 82_871)
    }

    func testParsesLoadedOllamaAndLMStudioModels() {
        let ollama = OllamaResponseParser.activities(fromJSON: Data(#"{"models":[{"name":"llama3.2:latest","size_vram":4700000000}]}"#.utf8))
        let studio = LMStudioResponseParser.activities(fromJSON: Data(#"{"data":[{"id":"qwen2.5-14b","state":"loaded"},{"id":"phi-4","state":"not-loaded"}]}"#.utf8))

        XCTAssertEqual(ollama.first?.model, "llama3.2:latest")
        XCTAssertEqual(ollama.first?.memoryBytes, 4_700_000_000)
        XCTAssertEqual(studio.map(\.model), ["qwen2.5-14b"])
        XCTAssertEqual(studio.first?.route, .local)
    }

    func testOllamaValidEmptyResponseIsAvailable() {
        let client = OllamaStatusClient(responseLoader: { _ in
            .response(statusCode: 200, data: Data(#"{"models":[]}"#.utf8))
        })

        let sample = client.sample()

        XCTAssertEqual(sample.activities, [])
        XCTAssertEqual(sample.availability, .available)
    }

    func testLMStudioValidEmptyResponseIsAvailable() {
        let client = LMStudioStatusClient(responseLoader: { _ in
            .response(statusCode: 200, data: Data(#"{"data":[]}"#.utf8))
        })

        let sample = client.sample()

        XCTAssertEqual(sample.activities, [])
        XCTAssertEqual(sample.availability, .available)
    }

    func testOllamaFailuresAreNotAvailable() {
        let failures: [LoopbackResponse] = [
            .noResponse,
            .transportFailure,
            .timedOut,
            .response(statusCode: 503, data: Data(#"{"models":[]}"#.utf8)),
            .response(statusCode: 200, data: Data(#"{"unexpected":[]}"#.utf8))
        ]

        for failure in failures {
            let sample = OllamaStatusClient(responseLoader: { _ in failure }).sample()
            XCTAssertNotEqual(sample.availability, .available)
            XCTAssertEqual(sample.activities, [])
        }
    }

    func testLMStudioFailuresAreNotAvailable() {
        let failures: [LoopbackResponse] = [
            .noResponse,
            .transportFailure,
            .timedOut,
            .response(statusCode: 503, data: Data(#"{"data":[]}"#.utf8)),
            .response(statusCode: 200, data: Data(#"{"unexpected":[]}"#.utf8))
        ]

        for failure in failures {
            let sample = LMStudioStatusClient(responseLoader: { _ in failure }).sample()
            XCTAssertNotEqual(sample.availability, .available)
            XCTAssertEqual(sample.activities, [])
        }
    }

    func testOllamaLoadedModelIsNotClaimedAsActive() {
        let client = OllamaStatusClient(responseLoader: { _ in
            .response(statusCode: 200, data: Data(#"{"models":[{"name":"qwen","size_vram":8}]}"#.utf8))
        })

        let sample = client.sample(now: Date(timeIntervalSince1970: 100))

        XCTAssertEqual(sample.backendState.status, .loaded)
        XCTAssertEqual(sample.backendState.model, "qwen")
        XCTAssertEqual(sample.backendState.provenance, .backendReported)
    }

    func testHealthyEmptyBackendIsIdle() {
        let client = LMStudioStatusClient(responseLoader: { _ in
            .response(statusCode: 200, data: Data(#"{"data":[]}"#.utf8))
        })

        XCTAssertEqual(client.sample(now: .fixture).backendState.status, .idle)
    }

    func testTransportFailureIsDisconnectedNotIdle() {
        let client = OllamaStatusClient(responseLoader: { _ in .transportFailure })

        XCTAssertEqual(client.sample(now: .fixture).backendState.status, .disconnected)
    }

    func testRespondingBackendWithoutActivityCapabilityIsUnavailableNotActive() {
        let client = LMStudioStatusClient(responseLoader: { _ in
            .response(statusCode: 200, data: Data(#"{"data":[{"id":"qwen"}]}"#.utf8))
        })

        XCTAssertEqual(client.sample(now: .fixture).backendState.status, .activityUnavailable)
    }

    func testLoadedStateDoesNotSayActive() {
        let timestamp = Date(timeIntervalSince1970: 1_700_000_000)
        let state = LocalBackendState(
            backend: .ollama,
            status: .loaded,
            model: "qwen",
            provenance: .backendReported,
            sampledAt: timestamp,
            isStale: false,
            failureMessage: nil
        )

        XCTAssertEqual(state.displayText(now: timestamp), "Loaded · qwen · activity unavailable")
    }

    func testStaleStateShowsAgeAndCurrentFailure() {
        let timestamp = Date(timeIntervalSince1970: 1_700_000_000)
        let state = LocalBackendState(
            backend: .ollama,
            status: .loaded,
            model: "qwen",
            provenance: .backendReported,
            sampledAt: timestamp,
            isStale: true,
            failureMessage: "backend disconnected"
        )

        XCTAssertEqual(
            state.displayText(now: timestamp.addingTimeInterval(28)),
            "Loaded · qwen · 28s ago · backend disconnected"
        )
    }

    func testStaleStateFormatsWholeMinuteAndHourAges() {
        let timestamp = Date(timeIntervalSince1970: 1_700_000_000)
        let state = LocalBackendState(
            backend: .ollama,
            status: .idle,
            model: nil,
            provenance: .backendReported,
            sampledAt: timestamp,
            isStale: true,
            failureMessage: nil
        )

        XCTAssertEqual(state.displayText(now: timestamp.addingTimeInterval(119)), "Idle · 1m ago")
        XCTAssertEqual(state.displayText(now: timestamp.addingTimeInterval(7_199)), "Idle · 1h ago")
    }

    func testLoopbackTransportRejectsRedirectWithoutContactingTarget() throws {
        let target = try LoopbackHTTPTestServer(
            response: .ok(Data(#"{"models":[{"name":"redirected"}]}"#.utf8))
        )
        let redirect = try LoopbackHTTPTestServer(
            response: .redirect(to: target.url)
        )
        let transport = LoopbackHTTPTransport(deadline: 1, maximumResponseBytes: 1_024)

        let response = transport.load(url: redirect.url)

        guard case let .response(statusCode, _) = response else {
            return XCTFail("Expected the original redirect response, received \(response)")
        }
        XCTAssertEqual(statusCode, 302)
        XCTAssertEqual(target.requestCount, 0, "A loopback redirect must never be followed.")
    }

    func testLoopbackTransportBypassesExplicitReachableHTTPProxy() throws {
        let targetBody = Data(#"{"source":"direct-target"}"#.utf8)
        let target = try LoopbackHTTPTestServer(response: .ok(targetBody))
        let proxy = try LoopbackHTTPTestServer(
            response: .ok(Data(#"{"source":"proxy"}"#.utf8))
        )
        let proxyPort = proxy.port
        let transport = LoopbackHTTPTransport(
            deadline: 1,
            maximumResponseBytes: 1_024,
            configurationFactory: {
                let configuration = URLSessionConfiguration.ephemeral
                configuration.connectionProxyDictionary = [
                    kCFNetworkProxiesHTTPEnable as String: true,
                    kCFNetworkProxiesHTTPProxy as String: "127.0.0.1",
                    kCFNetworkProxiesHTTPPort as String: proxyPort
                ]
                return configuration
            }
        )

        let response = transport.load(url: target.url)

        XCTAssertEqual(response, .response(statusCode: 200, data: targetBody))
        XCTAssertEqual(target.requestCount, 1, "The numeric loopback target must receive the request directly.")
        XCTAssertEqual(proxy.requestCount, 0, "The loopback request must never enter a configured HTTP proxy.")
    }

    func testLoopbackTransportCancelsSlowRequestAtDeadline() throws {
        let server = try LoopbackHTTPTestServer(response: .waitForClientCancellation)
        let transport = LoopbackHTTPTransport(deadline: 0.1, maximumResponseBytes: 1_024)
        let startedAt = Date()

        let response = transport.load(url: server.url)

        XCTAssertEqual(response, .timedOut)
        XCTAssertLessThan(Date().timeIntervalSince(startedAt), 0.75)
        XCTAssertTrue(
            server.waitForClientCancellation(timeout: 1),
            "The transport must cancel the URLSession task when its synchronous deadline expires."
        )
    }

    func testLoopbackTransportRejectsResponseLargerThanConfiguredLimit() throws {
        let server = try LoopbackHTTPTestServer(
            response: .ok(Data(repeating: 0x61, count: 1_025))
        )
        let transport = LoopbackHTTPTransport(deadline: 1, maximumResponseBytes: 1_024)

        XCTAssertEqual(transport.load(url: server.url), .responseTooLarge)
    }
}

private extension Date {
    static let fixture = Date(timeIntervalSince1970: 1_700_000_000)
}

private final class LoopbackHTTPTestServer: @unchecked Sendable {
    enum Response: Sendable {
        case ok(Data)
        case redirect(to: URL)
        case authenticationRequired
        case waitForClientCancellation
    }

    private let listener: NWListener
    private let queue = DispatchQueue(label: "LoopbackHTTPTestServer")
    private let ready = DispatchSemaphore(value: 0)
    private let clientCancelled = DispatchSemaphore(value: 0)
    private let lock = NSLock()
    private let response: Response
    private var storedRequestCount = 0

    var url: URL {
        URL(string: "http://127.0.0.1:\(port)/test")!
    }

    var port: Int {
        Int(listener.port!.rawValue)
    }

    init(response: Response) throws {
        self.response = response
        listener = try NWListener(using: .tcp, on: .any)

        listener.stateUpdateHandler = { [ready] state in
            if case .ready = state {
                ready.signal()
            }
        }
        listener.newConnectionHandler = { [weak self] connection in
            self?.accept(connection)
        }
        listener.start(queue: queue)

        guard ready.wait(timeout: .now() + 2) == .success,
              listener.port != nil
        else {
            listener.cancel()
            throw TestServerError.failedToStart
        }
    }

    deinit {
        listener.cancel()
    }

    var requestCount: Int {
        lock.withLock { storedRequestCount }
    }

    func waitForClientCancellation(timeout: TimeInterval) -> Bool {
        clientCancelled.wait(timeout: .now() + timeout) == .success
    }

    private func accept(_ connection: NWConnection) {
        connection.start(queue: queue)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1_024) { [weak self] data, _, _, error in
            guard let self, data != nil, error == nil else {
                connection.cancel()
                return
            }
            lock.withLock { storedRequestCount += 1 }
            respond(on: connection)
        }
    }

    private func respond(on connection: NWConnection) {
        switch response {
        case let .ok(body):
            send(
                status: "200 OK",
                headers: [:],
                body: body,
                on: connection
            )
        case let .redirect(url):
            send(
                status: "302 Found",
                headers: ["Location": url.absoluteString],
                body: Data(),
                on: connection
            )
        case .authenticationRequired:
            send(status: "401 Unauthorized", headers: ["WWW-Authenticate": "Basic realm=\"test\""], body: Data(), on: connection)
        case .waitForClientCancellation:
            observeClientCancellation(on: connection)
        }
    }

    private func send(
        status: String,
        headers: [String: String],
        body: Data,
        on connection: NWConnection
    ) {
        var headerLines = ["HTTP/1.1 \(status)", "Content-Length: \(body.count)", "Connection: close"]
        headerLines.append(contentsOf: headers.map { "\($0.key): \($0.value)" })
        let head = Data((headerLines.joined(separator: "\r\n") + "\r\n\r\n").utf8)
        connection.send(content: head + body, completion: .contentProcessed { _ in
            connection.cancel()
        })
    }

    private func observeClientCancellation(on connection: NWConnection) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 1) { [weak self] _, _, isComplete, error in
            guard let self else { return }
            if isComplete || error != nil {
                clientCancelled.signal()
                connection.cancel()
            } else {
                observeClientCancellation(on: connection)
            }
        }
    }

    private enum TestServerError: Error {
        case failedToStart
    }
}

private extension NSLock {
    func withLock<Value>(_ body: () -> Value) -> Value {
        lock()
        defer { unlock() }
        return body()
    }
}
