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

final class BoundedJSONLineReader {
    private let handle: FileHandle
    private let maximumBytes: Int
    private var buffer = Data()
    private var discardingOversizedLine = false

    init(handle: FileHandle, maximumBytes: Int) {
        self.handle = handle
        self.maximumBytes = maximumBytes
    }

    func nextLine() throws -> Data? {
        while true {
            if let newline = buffer.firstIndex(of: 0x0A) {
                if discardingOversizedLine {
                    buffer.removeSubrange(...newline)
                    discardingOversizedLine = false
                    return Data(repeating: 0x20, count: maximumBytes + 1)
                }
                let line = buffer[..<newline]
                buffer.removeSubrange(...newline)
                guard line.count <= maximumBytes else { return Data(repeating: 0x20, count: maximumBytes + 1) }
                return Data(line)
            }
            let chunk = try handle.read(upToCount: 1_024) ?? Data()
            if chunk.isEmpty {
                guard !buffer.isEmpty else { return nil }
                defer { buffer.removeAll() }
                guard !discardingOversizedLine, buffer.count <= maximumBytes else {
                    discardingOversizedLine = false
                    return Data(repeating: 0x20, count: maximumBytes + 1)
                }
                return buffer
            }
            buffer.append(chunk)
            if buffer.count > maximumBytes, !buffer.contains(0x0A) {
                discardingOversizedLine = true
                buffer.removeAll(keepingCapacity: true)
            }
        }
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
