import Darwin
import Foundation

enum AIActivityContainerError: Error, Equatable, Sendable {
    case notConfigured
    case unavailable
}

protocol AIActivityContainerLocating: Sendable {
    func containerURL() throws -> URL
}

struct ConfiguredAIActivityContainer: AIActivityContainerLocating, @unchecked Sendable {
    let groupIdentifier: String?
    let fileManager: FileManager

    func containerURL() throws -> URL {
        guard let groupIdentifier, !groupIdentifier.isEmpty else {
            throw AIActivityContainerError.notConfigured
        }
        guard let url = fileManager.containerURL(forSecurityApplicationGroupIdentifier: groupIdentifier) else {
            throw AIActivityContainerError.unavailable
        }
        return url
    }
}

public enum AIActivitySourceState: Equatable, Sendable {
    case notConfigured
    case disabled
    case unavailable
    case available(activeCount: Int, recentCount: Int, rejectedCount: Int)
}

struct AIActivityLedgerSnapshot: Equatable, Sendable {
    let active: [AIActivityRecord]
    let recent: [AIActivityRecord]
    let expired: [AIActivityRecord]
    let state: AIActivitySourceState
    let rejectedCount: Int

    init(
        active: [AIActivityRecord],
        recent: [AIActivityRecord],
        expired: [AIActivityRecord] = [],
        state: AIActivitySourceState,
        rejectedCount: Int
    ) {
        self.active = active
        self.recent = recent
        self.expired = expired
        self.state = state
        self.rejectedCount = rejectedCount
    }

    static let notConfigured = Self(active: [], recent: [], state: .notConfigured, rejectedCount: 0)
    static let disabled = Self(active: [], recent: [], state: .disabled, rejectedCount: 0)
    static let unavailable = Self(active: [], recent: [], state: .unavailable, rejectedCount: 0)
}

protocol AIActivityLedgerReading: Sendable {
    func read(now: Date) async -> AIActivityLedgerSnapshot
}

struct AIActivityLedgerReader: AIActivityLedgerReading, @unchecked Sendable {
    static let maximumCandidateEntriesPerDirectory = 256

    let containerLocator: any AIActivityContainerLocating
    let decoder: AIActivityDecoder
    let expectedFileOwnerID: uid_t
    let expectedDirectoryOwnerID: uid_t

    init(
        containerLocator: any AIActivityContainerLocating,
        decoder: AIActivityDecoder = .init(),
        expectedFileOwnerID: uid_t = geteuid(),
        expectedDirectoryOwnerID: uid_t = geteuid()
    ) {
        self.containerLocator = containerLocator
        self.decoder = decoder
        self.expectedFileOwnerID = expectedFileOwnerID
        self.expectedDirectoryOwnerID = expectedDirectoryOwnerID
    }

    func read(now: Date) async -> AIActivityLedgerSnapshot {
        let containerURL: URL
        do {
            containerURL = try containerLocator.containerURL()
        } catch AIActivityContainerError.notConfigured {
            return .notConfigured
        } catch {
            return .unavailable
        }

        guard let directories = openLedgerDirectories(containerURL: containerURL),
              let activeEntries = directoryContents(
                descriptor: directories.activeDescriptor,
                url: directories.activeURL
              ),
              let recentEntries = directoryContents(
                descriptor: directories.recentDescriptor,
                url: directories.recentURL
              )
        else {
            return .unavailable
        }

        var rejectedCount = 0
        let recent = records(
            entries: recentEntries,
            directoryDescriptor: directories.recentDescriptor,
            expectedState: .ended,
            now: now,
            rejectedCount: &rejectedCount
        )
        let recentIDs = Set(recent.map(\.activityID))
        let activeCandidates = records(
            entries: activeEntries,
            directoryDescriptor: directories.activeDescriptor,
            expectedState: .active,
            now: now,
            includeExpired: true,
            rejectedCount: &rejectedCount
        ).filter { !recentIDs.contains($0.activityID) }
        let active = activeCandidates.filter { $0.expiresAt > now }
        let expired = activeCandidates.filter {
            $0.expiresAt <= now && now.timeIntervalSince($0.expiresAt) < 24 * 60 * 60
        }

        let sortedActive = active.sorted {
            if $0.startedAt != $1.startedAt { return $0.startedAt < $1.startedAt }
            return $0.activityID.uuidString < $1.activityID.uuidString
        }
        let sortedRecent = recent.sorted {
            let first = $0.endedAt ?? .distantPast
            let second = $1.endedAt ?? .distantPast
            if first != second { return first > second }
            return $0.activityID.uuidString < $1.activityID.uuidString
        }
        let sortedExpired = expired.sorted {
            if $0.expiresAt != $1.expiresAt { return $0.expiresAt > $1.expiresAt }
            return $0.activityID.uuidString < $1.activityID.uuidString
        }

        return .init(
            active: sortedActive,
            recent: sortedRecent,
            expired: sortedExpired,
            state: .available(
                activeCount: sortedActive.count,
                recentCount: sortedRecent.count + sortedExpired.count,
                rejectedCount: rejectedCount
            ),
            rejectedCount: rejectedCount
        )
    }

    private func ledgerPaths(containerURL: URL) -> LedgerPaths? {
        guard containerURL.isFileURL,
              containerURL.path.hasPrefix("/"),
              !containerURL.pathComponents.contains("."),
              !containerURL.pathComponents.contains("..")
        else { return nil }
        let root = containerURL.appendingPathComponent("AIActivity", isDirectory: true)
        let version = root.appendingPathComponent("v2", isDirectory: true)
        return .init(
            container: containerURL,
            active: version.appendingPathComponent("active", isDirectory: true),
            recent: version.appendingPathComponent("recent", isDirectory: true)
        )
    }

    private func openLedgerDirectories(containerURL: URL) -> OpenedLedgerDirectories? {
        guard let paths = ledgerPaths(containerURL: containerURL),
              let container = openDirectory(at: paths.container)
        else { return nil }
        defer { close(container) }
        guard let root = openDirectory(named: "AIActivity", relativeTo: container) else { return nil }
        defer { close(root) }
        guard let version = openDirectory(named: "v2", relativeTo: root) else { return nil }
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
        return fstat(descriptor, &metadata) == 0
            && (metadata.st_mode & mode_t(S_IFMT)) == mode_t(S_IFDIR)
            && metadata.st_uid == expectedDirectoryOwnerID
            && (metadata.st_mode & 0o7777) == 0o700
    }

    private func directoryContents(descriptor: Int32, url: URL) -> [LedgerEntry]? {
        let duplicate = dup(descriptor)
        guard duplicate >= 0 else { return nil }
        guard let stream = fdopendir(duplicate) else {
            close(duplicate)
            return nil
        }
        defer { closedir(stream) }

        var entries: [LedgerEntry] = []
        errno = 0
        while let pointer = readdir(stream) {
            var bytes = pointer.pointee.d_name
            let name = withUnsafeBytes(of: &bytes) { rawBuffer in
                String(decoding: rawBuffer.prefix { $0 != 0 }, as: UTF8.self)
            }
            if name == "." || name == ".." { continue }
            guard entries.count < Self.maximumCandidateEntriesPerDirectory else { return nil }
            entries.append(.init(name: name, url: url.appendingPathComponent(name)))
        }
        guard errno == 0 else { return nil }
        return entries.sorted { $0.name < $1.name }
    }

    private func records(
        entries: [LedgerEntry],
        directoryDescriptor: Int32,
        expectedState: AIActivityState,
        now: Date,
        includeExpired: Bool = false,
        rejectedCount: inout Int
    ) -> [AIActivityRecord] {
        var candidates: [(String, AIActivityRecord)] = []
        for entry in entries {
            guard let filenameID = activityID(from: entry.name) else {
                rejectedCount += 1
                continue
            }
            guard let data = securelyRead(entry, directoryDescriptor: directoryDescriptor) else {
                rejectedCount += 1
                continue
            }
            guard case let .success(record) = decoder.decode(data, now: now),
                  record.activityID == filenameID,
                  record.state == expectedState
            else {
                rejectedCount += 1
                continue
            }
            guard includeExpired || record.expiresAt > now else { continue }
            candidates.append((entry.name, record))
        }

        let groups = Dictionary(grouping: candidates, by: { $0.1.activityID })
        var records: [AIActivityRecord] = []
        for group in groups.values {
            guard group.count == 1, let record = group.first?.1 else {
                rejectedCount += group.count
                continue
            }
            records.append(record)
        }
        return records
    }

    private func activityID(from filename: String) -> UUID? {
        let url = URL(fileURLWithPath: filename)
        guard url.pathExtension == "json",
              filename == "\(url.deletingPathExtension().lastPathComponent).json"
        else { return nil }
        return UUID(uuidString: url.deletingPathExtension().lastPathComponent)
    }

    private func securelyRead(_ entry: LedgerEntry, directoryDescriptor: Int32) -> Data? {
        let values: URLResourceValues
        do {
            values = try entry.url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        } catch {
            return nil
        }
        guard values.isSymbolicLink != true,
              values.isRegularFile == true,
              (values.fileSize ?? 0) <= AIActivityDecoder.maximumRecordBytes
        else { return nil }

        let descriptor = entry.name.withCString {
            openat(directoryDescriptor, $0, O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
        }
        guard descriptor >= 0 else { return nil }
        defer { close(descriptor) }

        var metadata = stat()
        guard fstat(descriptor, &metadata) == 0,
              (metadata.st_mode & mode_t(S_IFMT)) == mode_t(S_IFREG),
              metadata.st_uid == expectedFileOwnerID,
              (metadata.st_mode & 0o7777) == 0o600,
              metadata.st_size >= 0,
              metadata.st_size <= AIActivityDecoder.maximumRecordBytes
        else { return nil }

        let maximumRead = AIActivityDecoder.maximumRecordBytes + 1
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4_096)
        while data.count < maximumRead {
            let remaining = min(buffer.count, maximumRead - data.count)
            let bytesRead = buffer.withUnsafeMutableBytes { storage in
                Darwin.read(descriptor, storage.baseAddress, remaining)
            }
            if bytesRead > 0 {
                data.append(buffer, count: bytesRead)
            } else if bytesRead == 0 {
                break
            } else if errno != EINTR {
                return nil
            }
        }
        return data.count <= AIActivityDecoder.maximumRecordBytes ? data : nil
    }
}

private struct LedgerPaths {
    let container: URL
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

private struct LedgerEntry {
    let name: String
    let url: URL
}
