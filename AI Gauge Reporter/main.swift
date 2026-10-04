import Foundation

enum ReporterExecutable {
    static func run(
        input: FileHandle = .standardInput,
        output: FileHandle = .standardOutput,
        session: ReporterSession
    ) async {
        let reader = BoundedJSONLineReader(handle: input, maximumBytes: ReporterRequestDecoder.maximumLineBytes)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]

        while true {
            let nextLine: Data?
            do {
                nextLine = try reader.nextLine()
            } catch {
                break
            }
            guard let line = nextLine else { break }
            let response: ReporterResponse
            switch ReporterRequestDecoder().decode(line: line) {
            case let .success(request):
                response = await session.handle(request)
            case .failure:
                response = .failure(requestID: UUID(), code: .invalidRequest)
            }
            guard let data = try? encoder.encode(response) else { continue }
            output.write(data)
            output.write(Data([0x0A]))
        }
        await session.shutdown(reason: .eof)
    }
}

private func configuredReporterSession() -> ReporterSession? {
    guard let groupIdentifier = Bundle.main.object(
        forInfoDictionaryKey: "LocalAIActivityAppGroupIdentifier"
    ) as? String,
    !groupIdentifier.isEmpty,
    let containerURL = FileManager.default.containerURL(
        forSecurityApplicationGroupIdentifier: groupIdentifier
    ) else {
        return nil
    }
    return ReporterSession(
        writer: SecureAIActivityFileStore(containerURL: containerURL),
        factory: RoundtableRecordFactory(resolver: SystemRuntimeProcessIdentityResolver()),
        clock: SystemReporterClock(),
        scheduler: TaskHeartbeatScheduler()
    )
}

if let session = configuredReporterSession() {
    await ReporterExecutable.run(session: session)
}
