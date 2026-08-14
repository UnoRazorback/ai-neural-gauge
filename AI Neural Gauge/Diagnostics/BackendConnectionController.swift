import Foundation

actor BackendConnectionController {
    typealias Probe = @Sendable () async -> LocalModelSourceSample

    private struct InFlightProbe: Sendable {
        let id: UUID
        let task: Task<BackendDiagnostic, Never>
    }

    private let ollamaProbe: Probe
    private let lmStudioProbe: Probe
    private let joinObserver: @Sendable (LocalBackendKind) async -> Void
    private let postAwaitObserver: @Sendable (LocalBackendKind, Bool) async -> Void
    private var inFlightOllama: InFlightProbe?
    private var inFlightLMStudio: InFlightProbe?

    init(
        ollamaProbe: @escaping Probe = {
            await Task.detached { OllamaStatusClient().sample() }.value
        },
        lmStudioProbe: @escaping Probe = {
            await Task.detached { LMStudioStatusClient().sample() }.value
        },
        joinObserver: @escaping @Sendable (LocalBackendKind) async -> Void = { _ in },
        postAwaitObserver: @escaping @Sendable (LocalBackendKind, Bool) async -> Void = { _, _ in }
    ) {
        self.ollamaProbe = ollamaProbe
        self.lmStudioProbe = lmStudioProbe
        self.joinObserver = joinObserver
        self.postAwaitObserver = postAwaitObserver
    }

    func test(_ backend: LocalBackendKind) async -> BackendDiagnostic {
        let operation: InFlightProbe
        let isCreator: Bool

        switch backend {
        case .ollama:
            if let current = inFlightOllama {
                operation = current
                isCreator = false
                await joinObserver(.ollama)
            } else {
                let probe = ollamaProbe
                operation = InFlightProbe(
                    id: UUID(),
                    task: Task {
                        BackendDiagnostic(sample: await probe(), backend: .ollama)
                    }
                )
                isCreator = true
                inFlightOllama = operation
            }

        case .lmStudio:
            if let current = inFlightLMStudio {
                operation = current
                isCreator = false
                await joinObserver(.lmStudio)
            } else {
                let probe = lmStudioProbe
                operation = InFlightProbe(
                    id: UUID(),
                    task: Task {
                        BackendDiagnostic(sample: await probe(), backend: .lmStudio)
                    }
                )
                isCreator = true
                inFlightLMStudio = operation
            }
        }

        let result = await operation.task.value
        await postAwaitObserver(backend, isCreator)
        clearInFlightProbe(operation, for: backend)
        return result
    }

    private func clearInFlightProbe(
        _ operation: InFlightProbe,
        for backend: LocalBackendKind
    ) {
        switch backend {
        case .ollama:
            if inFlightOllama?.id == operation.id {
                inFlightOllama = nil
            }
        case .lmStudio:
            if inFlightLMStudio?.id == operation.id {
                inFlightLMStudio = nil
            }
        }
    }
}
