import Darwin
import Foundation

protocol AIActivityFileStoring: Sendable {
    func begin(_ record: AIActivityRecord) throws
    func heartbeat(activityID: UUID, at: Date) throws
    func end(activityID: UUID, outcome: AIActivityOutcome, at: Date) throws
}

enum AIActivityFileStoreOperation: Equatable, Sendable { case begin, heartbeat, end }

struct AIActivityFileStoreInstrumentation: @unchecked Sendable {
    let didSynchronizeDirectory: @Sendable () -> Void
    init(didSynchronizeDirectory: @escaping @Sendable () -> Void = {}) {
        self.didSynchronizeDirectory = didSynchronizeDirectory
    }
}

enum AIActivityFileStoreError: Error, Equatable, Sendable {
    case invalidContainer, invalidRecord, unavailable, existingRecord, missingRecord
    case changedRecord, publicationFailed
}

final class SecureAIActivityFileStore: AIActivityFileStoring, @unchecked Sendable {
    private let containerURL: URL
    private let expectedOwnerID: uid_t
    private let instrumentation: AIActivityFileStoreInstrumentation
    private let shouldPublish: @Sendable (AIActivityFileStoreOperation) -> Bool
    private let beforePublish: @Sendable (AIActivityFileStoreOperation) throws -> Void
    private let lock = NSLock()

    init(
        containerURL: URL,
        expectedOwnerID: uid_t = geteuid(),
        instrumentation: AIActivityFileStoreInstrumentation = .init(),
        shouldPublish: @escaping @Sendable (AIActivityFileStoreOperation) -> Bool = { _ in true },
        beforePublish: @escaping @Sendable (AIActivityFileStoreOperation) throws -> Void = { _ in }
    ) {
        self.containerURL = containerURL
        self.expectedOwnerID = expectedOwnerID
        self.instrumentation = instrumentation
        self.shouldPublish = shouldPublish
        self.beforePublish = beforePublish
    }

    func begin(_ record: AIActivityRecord) throws {
        try lock.withLock {
            guard record.state == .active, record.endedAt == nil, record.outcome == nil,
                  RoundtableProducerProfile.validate(record) == nil,
                  record.expiresAt == record.heartbeatAt.addingTimeInterval(45)
            else { throw AIActivityFileStoreError.invalidRecord }
            let directories = try openLedgerDirectories()
            defer { directories.closeAll() }
            let filename = recordFilename(record.activityID)
            guard !entryExists(named: filename, in: directories.active) else {
                throw AIActivityFileStoreError.existingRecord
            }
            try publish(record, filename: filename, directory: directories.active,
                        operation: .begin, expectedIdentity: nil, refuseExisting: true)
        }
    }

    func heartbeat(activityID: UUID, at: Date) throws {
        try lock.withLock {
            let directories = try openLedgerDirectories()
            defer { directories.closeAll() }
            let filename = recordFilename(activityID)
            let current = try readActive(filename: filename, directory: directories.active, now: at)
            let updated = replacingLifecycle(
                current.record, state: .active, heartbeatAt: at,
                expiresAt: at.addingTimeInterval(45), endedAt: nil, outcome: nil
            )
            try publish(updated, filename: filename, directory: directories.active,
                        operation: .heartbeat, expectedIdentity: current.identity, refuseExisting: false)
        }
    }

    func end(activityID: UUID, outcome: AIActivityOutcome, at: Date) throws {
        try lock.withLock {
            let directories = try openLedgerDirectories()
            defer { directories.closeAll() }
            let filename = recordFilename(activityID)
            let current = try readActive(filename: filename, directory: directories.active, now: at)
            let ended = replacingLifecycle(
                current.record, state: .ended, heartbeatAt: at,
                expiresAt: at.addingTimeInterval(24 * 60 * 60), endedAt: at, outcome: outcome
            )
            guard !entryExists(named: filename, in: directories.recent) else {
                throw AIActivityFileStoreError.existingRecord
            }
            try publish(ended, filename: filename, directory: directories.recent,
                        operation: .end, expectedIdentity: nil, refuseExisting: true)
            guard fileIdentity(named: filename, in: directories.active) == current.identity else {
                throw AIActivityFileStoreError.changedRecord
            }
            guard filename.withCString({ unlinkat(directories.active, $0, 0) }) == 0 else {
                throw AIActivityFileStoreError.publicationFailed
            }
            try synchronize(directory: directories.active)
        }
    }

    private func replacingLifecycle(
        _ record: AIActivityRecord,
        state: AIActivityState,
        heartbeatAt: Date,
        expiresAt: Date,
        endedAt: Date?,
        outcome: AIActivityOutcome?
    ) -> AIActivityRecord {
        AIActivityRecord(
            schemaVersion: record.schemaVersion, activityID: record.activityID,
            sessionID: record.sessionID, producerID: record.producerID,
            producerRole: record.producerRole, platform: record.platform,
            participant: record.participant, participantRole: record.participantRole,
            phase: record.phase, stage: record.stage, runtimeFamily: record.runtimeFamily,
            runtimeIdentifier: record.runtimeIdentifier, route: record.route,
            runtimePID: record.runtimePID, runtimeStartedAt: record.runtimeStartedAt,
            state: state, startedAt: record.startedAt, heartbeatAt: heartbeatAt,
            expiresAt: expiresAt, endedAt: endedAt, outcome: outcome, evidence: record.evidence
        )
    }

    private func openLedgerDirectories() throws -> OpenFileStoreDirectories {
        guard containerURL.isFileURL, containerURL.path.hasPrefix("/"),
              !containerURL.pathComponents.contains("."), !containerURL.pathComponents.contains("..")
        else { throw AIActivityFileStoreError.invalidContainer }
        let container = containerURL.path.withCString {
            open($0, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        }
        guard container >= 0, validateDirectory(container) else {
            if container >= 0 { close(container) }
            throw AIActivityFileStoreError.invalidContainer
        }
        let root: Int32
        do { root = try openOrCreateDirectory(named: "AIActivity", relativeTo: container) }
        catch { close(container); throw error }
        let version: Int32
        do { version = try openOrCreateDirectory(named: "v2", relativeTo: root) }
        catch { close(root); close(container); throw error }
        let active: Int32
        do { active = try openOrCreateDirectory(named: "active", relativeTo: version) }
        catch { close(version); close(root); close(container); throw error }
        let recent: Int32
        do { recent = try openOrCreateDirectory(named: "recent", relativeTo: version) }
        catch { close(active); close(version); close(root); close(container); throw error }
        return .init(container: container, root: root, version: version, active: active, recent: recent)
    }

    private func openOrCreateDirectory(named name: String, relativeTo parent: Int32) throws -> Int32 {
        var descriptor = name.withCString {
            openat(parent, $0, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        }
        if descriptor < 0, errno == ENOENT {
            let created = name.withCString { mkdirat(parent, $0, 0o700) }
            guard created == 0 || errno == EEXIST else { throw AIActivityFileStoreError.unavailable }
            descriptor = name.withCString {
                openat(parent, $0, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
            }
        }
        guard descriptor >= 0, validateDirectory(descriptor) else {
            if descriptor >= 0 { close(descriptor) }
            throw AIActivityFileStoreError.unavailable
        }
        return descriptor
    }

    private func validateDirectory(_ descriptor: Int32) -> Bool {
        var metadata = stat()
        return fstat(descriptor, &metadata) == 0
            && (metadata.st_mode & mode_t(S_IFMT)) == mode_t(S_IFDIR)
            && metadata.st_uid == expectedOwnerID
            && (metadata.st_mode & 0o7777) == 0o700
    }

    private func readActive(filename: String, directory: Int32, now: Date) throws -> StoredRecord {
        let descriptor = filename.withCString {
            openat(directory, $0, O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
        }
        guard descriptor >= 0 else { throw AIActivityFileStoreError.missingRecord }
        defer { close(descriptor) }
        var metadata = stat()
        guard fstat(descriptor, &metadata) == 0,
              (metadata.st_mode & mode_t(S_IFMT)) == mode_t(S_IFREG),
              metadata.st_uid == expectedOwnerID, (metadata.st_mode & 0o7777) == 0o600,
              metadata.st_size >= 0, metadata.st_size <= AIActivityDecoder.maximumRecordBytes
        else { throw AIActivityFileStoreError.invalidRecord }
        let data = try readData(descriptor: descriptor)
        guard case let .success(record) = AIActivityDecoder().decode(data, now: now),
              record.state == .active
        else { throw AIActivityFileStoreError.invalidRecord }
        return .init(record: record, identity: .init(device: metadata.st_dev, inode: metadata.st_ino))
    }

    private func readData(descriptor: Int32) throws -> Data {
        let maximumRead = AIActivityDecoder.maximumRecordBytes + 1
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4_096)
        while data.count < maximumRead {
            let remaining = min(buffer.count, maximumRead - data.count)
            let count = buffer.withUnsafeMutableBytes { Darwin.read(descriptor, $0.baseAddress, remaining) }
            if count > 0 { data.append(buffer, count: count) }
            else if count == 0 { break }
            else if errno != EINTR { throw AIActivityFileStoreError.unavailable }
        }
        guard data.count <= AIActivityDecoder.maximumRecordBytes else {
            throw AIActivityFileStoreError.invalidRecord
        }
        return data
    }

    private func publish(
        _ record: AIActivityRecord,
        filename: String,
        directory: Int32,
        operation: AIActivityFileStoreOperation,
        expectedIdentity: FileStoreIdentity?,
        refuseExisting: Bool
    ) throws {
        let data = try encode(record)
        let temporary = ".\(record.activityID.uuidString).\(UUID().uuidString).tmp"
        let descriptor = temporary.withCString {
            openat(directory, $0, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
        }
        guard descriptor >= 0 else { throw AIActivityFileStoreError.unavailable }
        var shouldRemoveTemporary = true
        defer {
            close(descriptor)
            if shouldRemoveTemporary { _ = temporary.withCString { unlinkat(directory, $0, 0) } }
        }
        try writeAll(data, descriptor: descriptor)
        guard fsync(descriptor) == 0 else { throw AIActivityFileStoreError.unavailable }
        try beforePublish(operation)
        guard shouldPublish(operation) else { throw AIActivityFileStoreError.publicationFailed }
        if let expectedIdentity {
            guard fileIdentity(named: filename, in: directory) == expectedIdentity else {
                throw AIActivityFileStoreError.changedRecord
            }
        } else if refuseExisting, entryExists(named: filename, in: directory) {
            throw AIActivityFileStoreError.existingRecord
        }
        let result = temporary.withCString { temporaryName in
            filename.withCString { finalName in
                if refuseExisting {
                    return renameatx_np(directory, temporaryName, directory, finalName, UInt32(RENAME_EXCL))
                }
                return renameat(directory, temporaryName, directory, finalName)
            }
        }
        guard result == 0 else { throw AIActivityFileStoreError.publicationFailed }
        shouldRemoveTemporary = false
        try synchronize(directory: directory)
    }

    private func encode(_ record: AIActivityRecord) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(record)
        guard data.count <= AIActivityDecoder.maximumRecordBytes else {
            throw AIActivityFileStoreError.invalidRecord
        }
        return data
    }

    private func writeAll(_ data: Data, descriptor: Int32) throws {
        try data.withUnsafeBytes { bytes in
            guard let base = bytes.baseAddress else { return }
            var offset = 0
            while offset < bytes.count {
                let count = Darwin.write(descriptor, base.advanced(by: offset), bytes.count - offset)
                if count > 0 { offset += count }
                else if count < 0, errno != EINTR { throw AIActivityFileStoreError.unavailable }
            }
        }
    }

    private func synchronize(directory: Int32) throws {
        guard fsync(directory) == 0 else { throw AIActivityFileStoreError.unavailable }
        instrumentation.didSynchronizeDirectory()
    }

    private func fileIdentity(named name: String, in directory: Int32) -> FileStoreIdentity? {
        var metadata = stat()
        let result = name.withCString { fstatat(directory, $0, &metadata, AT_SYMLINK_NOFOLLOW) }
        guard result == 0, (metadata.st_mode & mode_t(S_IFMT)) == mode_t(S_IFREG),
              metadata.st_uid == expectedOwnerID, (metadata.st_mode & 0o7777) == 0o600
        else { return nil }
        return .init(device: metadata.st_dev, inode: metadata.st_ino)
    }

    private func entryExists(named name: String, in directory: Int32) -> Bool {
        var metadata = stat()
        return name.withCString { fstatat(directory, $0, &metadata, AT_SYMLINK_NOFOLLOW) } == 0
    }

    private func recordFilename(_ id: UUID) -> String { "\(id.uuidString).json" }
}

private struct StoredRecord { let record: AIActivityRecord; let identity: FileStoreIdentity }
private struct FileStoreIdentity: Equatable { let device: dev_t; let inode: ino_t }

private struct OpenFileStoreDirectories {
    let container: Int32; let root: Int32; let version: Int32; let active: Int32; let recent: Int32
    func closeAll() {
        close(recent); close(active); close(version); close(root); close(container)
    }
}
