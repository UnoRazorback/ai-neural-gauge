import Darwin
import Foundation

struct LocalAIActivityConfiguration: Sendable {
    let groupIdentifier: String?
    let wakeNotificationName: Notification.Name?
    let isEnabled: Bool

    init(
        groupIdentifier: String?,
        wakeNotificationName: Notification.Name?,
        isEnabled: Bool
    ) {
        self.groupIdentifier = groupIdentifier
        self.wakeNotificationName = wakeNotificationName
        self.isEnabled = isEnabled
    }

    init(infoDictionary: [String: Any]) {
        let group = infoDictionary["LocalAIActivityAppGroupIdentifier"] as? String
        let wake = infoDictionary["LocalAIActivityWakeNotificationName"] as? String
        self.init(
            groupIdentifier: group.flatMap { $0.isEmpty ? nil : $0 },
            wakeNotificationName: wake.flatMap { $0.isEmpty ? nil : Notification.Name($0) },
            isEnabled: infoDictionary["LocalAIActivityEnabled"] as? Bool ?? true
        )
    }

    init(bundle: Bundle = .main) {
        self.init(infoDictionary: bundle.infoDictionary ?? [:])
    }
}

protocol LocalAIActivityContainerLocating: Sendable {
    func containerURL() -> URL?
}

struct ConfiguredLocalAIActivityContainer: LocalAIActivityContainerLocating, @unchecked Sendable {
    let configuration: LocalAIActivityConfiguration
    let fileManager: FileManager

    func containerURL() -> URL? {
        guard let groupIdentifier = configuration.groupIdentifier else { return nil }
        return fileManager.containerURL(forSecurityApplicationGroupIdentifier: groupIdentifier)
    }
}

public enum LocalAIActivitySourceState: Equatable, Sendable {
    case notConfigured
    case disabled
    case unavailable
    case available(activeCount: Int, recentCount: Int, rejectedCount: Int)
}

public struct LocalAIActivityLedgerSnapshot: Equatable, Sendable {
    let active: [LocalAIActivityRecord]
    let recent: [LocalAIActivityRecord]
    let state: LocalAIActivitySourceState
    let validationCounts: [LocalAIActivityValidationError.Category: Int]

    public static let notConfigured = Self(active: [], recent: [], state: .notConfigured, validationCounts: [:])
    public static let disabled = Self(active: [], recent: [], state: .disabled, validationCounts: [:])
    public static let unavailable = Self(active: [], recent: [], state: .unavailable, validationCounts: [:])
}

struct LocalAIActivityClearResult: Equatable, Sendable {
    let removedCount: Int
    let failedCount: Int
}

protocol LocalAIActivityLedgerReading: Sendable {
    func scan(now: Date) -> LocalAIActivityLedgerSnapshot
    func clearRecent(now: Date) -> LocalAIActivityClearResult
}

struct LocalAIActivityLedgerRecordCandidate: Sendable {
    let filename: String
    let record: LocalAIActivityRecord
}

enum LocalAIActivityLedgerDirectory: Hashable, Sendable {
    case active
    case recent
}

// Default hooks are intentionally no-ops. They make bounded untrusted-directory work
// observable in tests without recording file names, record contents, or user activity.
struct LocalAIActivityLedgerReadInstrumentation: @unchecked Sendable {
    let didEnumerateCandidate: @Sendable (LocalAIActivityLedgerDirectory) -> Void
    let willOpenRecord: @Sendable (LocalAIActivityLedgerDirectory) -> Void

    init(
        didEnumerateCandidate: @escaping @Sendable (LocalAIActivityLedgerDirectory) -> Void = { _ in },
        willOpenRecord: @escaping @Sendable (LocalAIActivityLedgerDirectory) -> Void = { _ in }
    ) {
        self.didEnumerateCandidate = didEnumerateCandidate
        self.willOpenRecord = willOpenRecord
    }
}

struct LocalAIActivityLedgerReader: LocalAIActivityLedgerReading, @unchecked Sendable {
    // A ledger state normally has only a small number of live leases. 256 keeps ample
    // headroom for concurrent participating apps while bounding untrusted directory work.
    static let defaultMaximumCandidateEntriesPerDirectory = 256

    let containerLocator: any LocalAIActivityContainerLocating
    let decoder: LocalAIActivityDecoder
    let fileManager: FileManager
    let expectedFileOwnerID: uid_t
    let expectedDirectoryOwnerID: uid_t
    let maximumCandidateEntriesPerDirectory: Int
    let instrumentation: LocalAIActivityLedgerReadInstrumentation
    let removeRecord: (@Sendable () -> Bool)?

    init(
        containerLocator: any LocalAIActivityContainerLocating,
        decoder: LocalAIActivityDecoder = .init(),
        fileManager: FileManager = .default,
        expectedFileOwnerID: uid_t = geteuid(),
        expectedDirectoryOwnerID: uid_t = geteuid(),
        maximumCandidateEntriesPerDirectory: Int = Self.defaultMaximumCandidateEntriesPerDirectory,
        instrumentation: LocalAIActivityLedgerReadInstrumentation = .init(),
        removeRecord: (@Sendable () -> Bool)? = nil
    ) {
        self.containerLocator = containerLocator
        self.decoder = decoder
        self.fileManager = fileManager
        self.expectedFileOwnerID = expectedFileOwnerID
        self.expectedDirectoryOwnerID = expectedDirectoryOwnerID
        self.maximumCandidateEntriesPerDirectory = max(1, maximumCandidateEntriesPerDirectory)
        self.instrumentation = instrumentation
        self.removeRecord = removeRecord
    }

    func scan(now: Date) -> LocalAIActivityLedgerSnapshot {
        guard let containerURL = containerLocator.containerURL() else {
            return .notConfigured
        }
        guard let directories = openLedgerDirectories(containerURL: containerURL) else {
            return .unavailable
        }
        guard case let .entries(activeEntries) = directoryContents(
            descriptor: directories.activeDescriptor,
            at: directories.activeURL,
            directory: .active
        ),
              case let .entries(recentEntries) = directoryContents(
                descriptor: directories.recentDescriptor,
                at: directories.recentURL,
                directory: .recent
              )
        else {
            return .unavailable
        }

        var validationCounts: [LocalAIActivityValidationError.Category: Int] = [:]
        let recent = records(
            entries: recentEntries,
            directoryDescriptor: directories.recentDescriptor,
            directory: .recent,
            expectedState: .ended,
            now: now,
            validationCounts: &validationCounts
        )
        let recentIDs = Set(recent.map(\.activityID))
        let active = records(
            entries: activeEntries,
            directoryDescriptor: directories.activeDescriptor,
            directory: .active,
            expectedState: .active,
            now: now,
            validationCounts: &validationCounts
        ).filter { !recentIDs.contains($0.activityID) }

        let sortedActive = active.sorted {
            if $0.startedAt != $1.startedAt { return $0.startedAt < $1.startedAt }
            return $0.activityID.uuidString < $1.activityID.uuidString
        }
        let sortedRecent = recent.sorted {
            let firstEndedAt = $0.endedAt ?? .distantPast
            let secondEndedAt = $1.endedAt ?? .distantPast
            if firstEndedAt != secondEndedAt { return firstEndedAt > secondEndedAt }
            return $0.activityID.uuidString < $1.activityID.uuidString
        }
        let rejectedCount = validationCounts.values.reduce(0, +)

        return .init(
            active: sortedActive,
            recent: sortedRecent,
            state: .available(
                activeCount: sortedActive.count,
                recentCount: sortedRecent.count,
                rejectedCount: rejectedCount
            ),
            validationCounts: validationCounts
        )
    }

    func clearRecent(now: Date) -> LocalAIActivityClearResult {
        guard let containerURL = containerLocator.containerURL() else {
            return .init(removedCount: 0, failedCount: 0)
        }
        guard let recentDirectory = openRecentDirectory(containerURL: containerURL) else {
            return .init(removedCount: 0, failedCount: 1)
        }
        guard case let .entries(entries) = directoryContents(
            descriptor: recentDirectory.descriptor,
            at: recentDirectory.url,
            directory: .recent
        ) else {
            return .init(removedCount: 0, failedCount: 1)
        }

        var removedCount = 0
        var failedCount = 0
        for entry in entries {
            guard let filenameID = activityID(from: entry.url),
                  case let .success(openedRecord) = securelyRead(
                    entry,
                    directoryDescriptor: recentDirectory.descriptor,
                    directory: .recent
                  ),
                  case let .success(record) = decoder.decode(openedRecord.data, now: now),
                  record.activityID == filenameID,
                  record.state == .ended
            else {
                continue
            }
            if securelyRemove(
                entry,
                directoryDescriptor: recentDirectory.descriptor,
                identity: openedRecord.identity
            ) {
                removedCount += 1
            } else {
                failedCount += 1
            }
        }
        return .init(removedCount: removedCount, failedCount: failedCount)
    }

    static func deduplicatedRecords(
        _ candidates: [LocalAIActivityLedgerRecordCandidate],
        validationCounts: inout [LocalAIActivityValidationError.Category: Int]
    ) -> [LocalAIActivityRecord] {
        let sortedCandidates = candidates.sorted { $0.filename < $1.filename }
        let groups = Dictionary(grouping: sortedCandidates, by: { $0.record.activityID })
        var records: [LocalAIActivityRecord] = []

        for candidate in sortedCandidates {
            guard let group = groups[candidate.record.activityID] else { continue }
            guard group.count == 1 else { continue }
            records.append(candidate.record)
        }
        for group in groups.values where group.count > 1 {
            validationCounts[.invalidIdentifier, default: 0] += group.count
        }
        return records
    }

    private func ledgerPaths(containerURL: URL) -> LedgerPaths? {
        guard containerURL.isFileURL,
              containerURL.path.hasPrefix("/"),
              !containerURL.pathComponents.contains("."),
              !containerURL.pathComponents.contains("..")
        else {
            return nil
        }
        let root = containerURL.appendingPathComponent("LocalAIActivity", isDirectory: true)
        let version = root.appendingPathComponent("v1", isDirectory: true)
        return .init(
            container: containerURL,
            root: root,
            version: version,
            active: version.appendingPathComponent("active", isDirectory: true),
            recent: version.appendingPathComponent("recent", isDirectory: true)
        )
    }

    private func openLedgerDirectories(containerURL: URL) -> OpenedLedgerDirectories? {
        guard let paths = ledgerPaths(containerURL: containerURL),
              let container = openDirectory(at: paths.container)
        else { return nil }
        defer { close(container) }
        guard let root = openDirectory(named: "LocalAIActivity", relativeTo: container) else { return nil }
        defer { close(root) }
        guard let version = openDirectory(named: "v1", relativeTo: root) else { return nil }
        defer { close(version) }
        guard let active = openDirectory(named: "active", relativeTo: version) else { return nil }
        guard let recent = openDirectory(named: "recent", relativeTo: version) else {
            close(active)
            return nil
        }
        return .init(
            activeURL: paths.active,
            activeDescriptor: active,
            recentURL: paths.recent,
            recentDescriptor: recent
        )
    }

    private func openRecentDirectory(containerURL: URL) -> OpenedDirectory? {
        guard let paths = ledgerPaths(containerURL: containerURL),
              let container = openDirectory(at: paths.container)
        else { return nil }
        defer { close(container) }
        guard let root = openDirectory(named: "LocalAIActivity", relativeTo: container) else { return nil }
        defer { close(root) }
        guard let version = openDirectory(named: "v1", relativeTo: root) else { return nil }
        defer { close(version) }
        guard let recent = openDirectory(named: "recent", relativeTo: version) else { return nil }
        return .init(url: paths.recent, descriptor: recent)
    }

    private func openDirectory(at url: URL) -> Int32? {
        let descriptor = url.path.withCString {
            open($0, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        }
        guard descriptor >= 0, validateDirectory(descriptor) else {
            if descriptor >= 0 { close(descriptor) }
            return nil
        }
        return descriptor
    }

    private func openDirectory(named name: String, relativeTo parent: Int32) -> Int32? {
        let descriptor = name.withCString {
            openat(parent, $0, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        }
        guard descriptor >= 0, validateDirectory(descriptor) else {
            if descriptor >= 0 { close(descriptor) }
            return nil
        }
        return descriptor
    }

    private func validateDirectory(_ descriptor: Int32) -> Bool {
        var metadata = stat()
        guard fstat(descriptor, &metadata) == 0,
              (metadata.st_mode & mode_t(S_IFMT)) == mode_t(S_IFDIR),
              metadata.st_uid == expectedDirectoryOwnerID,
              (metadata.st_mode & 0o7777) == 0o700
        else {
            return false
        }
        return true
    }

    private func directoryContents(
        descriptor: Int32,
        at directoryURL: URL,
        directory: LocalAIActivityLedgerDirectory
    ) -> DirectoryContentsResult {
        let duplicatedDescriptor = dup(descriptor)
        guard duplicatedDescriptor >= 0 else { return .unavailable }
        guard let stream = fdopendir(duplicatedDescriptor) else {
            close(duplicatedDescriptor)
            return .unavailable
        }
        defer { closedir(stream) }

        var entries: [LedgerDirectoryEntry] = []
        errno = 0
        while let pointer = readdir(stream) {
            var nameBytes = pointer.pointee.d_name
            let name = withUnsafeBytes(of: &nameBytes) { rawBuffer in
                String(decoding: rawBuffer.prefix { $0 != 0 }, as: UTF8.self)
            }
            if name == "." || name == ".." { continue }
            instrumentation.didEnumerateCandidate(directory)
            if entries.count == maximumCandidateEntriesPerDirectory {
                return .overflow
            }
            entries.append(.init(name: name, url: directoryURL.appendingPathComponent(name)))
        }
        guard errno == 0 else { return .unavailable }
        return .entries(entries.sorted { $0.name < $1.name })
    }

    private func records(
        entries: [LedgerDirectoryEntry],
        directoryDescriptor: Int32,
        directory: LocalAIActivityLedgerDirectory,
        expectedState: LocalAIState,
        now: Date,
        validationCounts: inout [LocalAIActivityValidationError.Category: Int]
    ) -> [LocalAIActivityRecord] {
        var candidates: [LocalAIActivityLedgerRecordCandidate] = []
        for entry in entries {
            guard let filenameID = activityID(from: entry.url) else {
                increment(.invalidIdentifier, in: &validationCounts)
                continue
            }

            let openedRecord: OpenedRecord
            switch securelyRead(
                entry,
                directoryDescriptor: directoryDescriptor,
                directory: directory
            ) {
            case let .success(value):
                openedRecord = value
            case let .failure(error):
                increment(error.category, in: &validationCounts)
                continue
            }

            let record: LocalAIActivityRecord
            switch decoder.decode(openedRecord.data, now: now) {
            case let .success(value):
                record = value
            case let .failure(error):
                increment(error.category, in: &validationCounts)
                continue
            }
            guard record.activityID == filenameID else {
                increment(.invalidIdentifier, in: &validationCounts)
                continue
            }
            guard record.state == expectedState else {
                increment(.invalidState, in: &validationCounts)
                continue
            }
            guard record.expiresAt > now else {
                _ = securelyRemove(
                    entry,
                    directoryDescriptor: directoryDescriptor,
                    identity: openedRecord.identity
                )
                continue
            }
            candidates.append(.init(filename: entry.name, record: record))
        }
        return Self.deduplicatedRecords(
            candidates,
            validationCounts: &validationCounts
        )
    }

    private func activityID(from url: URL) -> UUID? {
        let filename = url.lastPathComponent
        guard url.pathExtension == "json",
              filename == "\(url.deletingPathExtension().lastPathComponent).json"
        else {
            return nil
        }
        return UUID(uuidString: url.deletingPathExtension().lastPathComponent)
    }

    private func securelyRead(
        _ entry: LedgerDirectoryEntry,
        directoryDescriptor: Int32,
        directory: LocalAIActivityLedgerDirectory
    ) -> Result<OpenedRecord, RecordReadError> {
        let resourceValues: URLResourceValues
        do {
            resourceValues = try entry.url.resourceValues(forKeys: [
                .isRegularFileKey,
                .isSymbolicLinkKey,
                .fileSizeKey
            ])
        } catch {
            return .failure(.init(category: .forbiddenValue))
        }
        guard resourceValues.isSymbolicLink != true,
              resourceValues.isRegularFile == true
        else {
            return .failure(.init(category: .forbiddenValue))
        }
        if let fileSize = resourceValues.fileSize,
           fileSize > LocalAIActivityDecoder.maximumRecordBytes {
            return .failure(.init(category: .oversized))
        }

        instrumentation.willOpenRecord(directory)
        let descriptor = entry.name.withCString {
            openat(directoryDescriptor, $0, O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
        }
        guard descriptor >= 0 else {
            return .failure(.init(category: .forbiddenValue))
        }
        defer { close(descriptor) }

        var metadata = stat()
        guard fstat(descriptor, &metadata) == 0,
              (metadata.st_mode & mode_t(S_IFMT)) == mode_t(S_IFREG),
              metadata.st_uid == expectedFileOwnerID,
              (metadata.st_mode & 0o7777) == 0o600
        else {
            return .failure(.init(category: .forbiddenValue))
        }
        guard metadata.st_size >= 0,
              metadata.st_size <= LocalAIActivityDecoder.maximumRecordBytes
        else {
            return .failure(.init(category: .oversized))
        }

        let maximumRead = LocalAIActivityDecoder.maximumRecordBytes + 1
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4_096)
        while data.count < maximumRead {
            let remaining = min(buffer.count, maximumRead - data.count)
            let bytesRead = buffer.withUnsafeMutableBytes { storage in
                read(descriptor, storage.baseAddress, remaining)
            }
            if bytesRead > 0 {
                data.append(buffer, count: bytesRead)
            } else if bytesRead == 0 {
                break
            } else if errno != EINTR {
                return .failure(.init(category: .forbiddenValue))
            }
        }
        guard data.count <= LocalAIActivityDecoder.maximumRecordBytes else {
            return .failure(.init(category: .oversized))
        }

        return .success(.init(
            data: data,
            identity: .init(device: metadata.st_dev, inode: metadata.st_ino)
        ))
    }

    private func securelyRemove(
        _ entry: LedgerDirectoryEntry,
        directoryDescriptor: Int32,
        identity: FileIdentity
    ) -> Bool {
        var metadata = stat()
        let result = entry.name.withCString {
            fstatat(directoryDescriptor, $0, &metadata, AT_SYMLINK_NOFOLLOW)
        }
        guard result == 0,
              (metadata.st_mode & mode_t(S_IFMT)) == mode_t(S_IFREG),
              metadata.st_uid == expectedFileOwnerID,
              (metadata.st_mode & 0o7777) == 0o600,
              metadata.st_dev == identity.device,
              metadata.st_ino == identity.inode
        else {
            return false
        }
        if let removeRecord {
            return removeRecord()
        }
        return entry.name.withCString { unlinkat(directoryDescriptor, $0, 0) == 0 }
    }

    private func increment(
        _ category: LocalAIActivityValidationError.Category,
        in counts: inout [LocalAIActivityValidationError.Category: Int]
    ) {
        counts[category, default: 0] += 1
    }

}

private struct LedgerPaths {
    let container: URL
    let root: URL
    let version: URL
    let active: URL
    let recent: URL
}

private final class OpenedLedgerDirectories {
    let activeURL: URL
    let activeDescriptor: Int32
    let recentURL: URL
    let recentDescriptor: Int32

    init(activeURL: URL, activeDescriptor: Int32, recentURL: URL, recentDescriptor: Int32) {
        self.activeURL = activeURL
        self.activeDescriptor = activeDescriptor
        self.recentURL = recentURL
        self.recentDescriptor = recentDescriptor
    }

    deinit {
        close(activeDescriptor)
        close(recentDescriptor)
    }
}

private final class OpenedDirectory {
    let url: URL
    let descriptor: Int32

    init(url: URL, descriptor: Int32) {
        self.url = url
        self.descriptor = descriptor
    }

    deinit {
        close(descriptor)
    }
}

private struct LedgerDirectoryEntry {
    let name: String
    let url: URL
}

private enum DirectoryContentsResult {
    case entries([LedgerDirectoryEntry])
    case overflow
    case unavailable
}

private struct OpenedRecord {
    let data: Data
    let identity: FileIdentity
}

private struct FileIdentity {
    let device: dev_t
    let inode: ino_t
}

private struct RecordReadError: Error {
    let category: LocalAIActivityValidationError.Category
}
