import Foundation

actor BackendConnectionController {
    typealias Probe = @Sendable () async -> LocalModelSourceSample

    private let ollamaProbe: Probe
    private let lmStudioProbe: Probe
    private var inFlightOllama: Task<BackendDiagnostic, Never>?
    private var inFlightLMStudio: Task<BackendDiagnostic, Never>?

    init(
        ollamaProbe: @escaping Probe = {
            await Task.detached { OllamaStatusClient().sample() }.value
        },
        lmStudioProbe: @escaping Probe = {
            await Task.detached { LMStudioStatusClient().sample() }.value
        }
    ) {
        self.ollamaProbe = ollamaProbe
        self.lmStudioProbe = lmStudioProbe
    }

    func test(_ backend: LocalBackendKind) async -> BackendDiagnostic {
        switch backend {
        case .ollama:
            if let current = inFlightOllama {
                return await current.value
            }
            let probe = ollamaProbe
            let task = Task {
                BackendDiagnostic(sample: await probe(), backend: .ollama)
            }
            inFlightOllama = task
            let result = await task.value
            inFlightOllama = nil
            return result

        case .lmStudio:
            if let current = inFlightLMStudio {
                return await current.value
            }
            let probe = lmStudioProbe
            let task = Task {
                BackendDiagnostic(sample: await probe(), backend: .lmStudio)
            }
            inFlightLMStudio = task
            let result = await task.value
            inFlightLMStudio = nil
            return result
        }
    }
}
