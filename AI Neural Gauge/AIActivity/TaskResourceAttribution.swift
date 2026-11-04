import Foundation

// Opt-in metadata only; no command arguments, prompts or working directories.
struct TaskRegistration: Codable, Equatable, Sendable {
    let version: Int
    let id: UUID
    let label: String
    let application: String
    let rootPID: Int
    let rootStartedAt: Date
    let heartbeatAt: Date
    let state: String
    let completed: Int?
    let total: Int?

    func isValid(now: Date) -> Bool {
        version == 1 && rootPID > 1 && rootPID <= Int(Int32.max)
            && !label.isEmpty && label.count <= 80
            && label.unicodeScalars.allSatisfy { CharacterSet.alphanumerics.union(CharacterSet(charactersIn: " .,_()-")).contains($0) }
            && ["ChatGPT / Codex", "Claude", "Other AI"].contains(application)
            && ["active", "completed", "failed", "interrupted"].contains(state)
            && heartbeatAt.timeIntervalSince(now) <= 5
            && now.timeIntervalSince(heartbeatAt) <= 600
            && rootStartedAt <= heartbeatAt
            && (completed == nil || completed! >= 0)
            && (total == nil || (total! > 0 && (completed ?? 0) <= total!))
    }
}

public struct TaskResourceSample: Equatable, Identifiable, Sendable {
    public let id: UUID
    public let label: String
    public let application: String
    public let status: String
    public let progress: String?
    public let processes: [ClassifiedProcess]
    public var history: [HistorySample] = []
    public var cpuPercent: Double { processes.reduce(0) { $0 + $1.record.cpuPercent } }
    public var memoryBytes: Int64 { processes.reduce(0) { $0 + $1.record.memoryBytes } }
}

struct TaskRegistrationSource: Sendable {
    var directory = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/AI Neural Gauge/Tasks", isDirectory: true)

    func read(now: Date) -> (records: [TaskRegistration], diagnostic: String?) {
        let manager = FileManager.default
        guard manager.fileExists(atPath: directory.path) else { return ([], nil) }
        do {
            guard try directory.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink != true else {
                return ([], "Task metadata directory is a symbolic link; ignored.")
            }
            let files = try manager.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]).filter { $0.pathExtension == "json" }
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .secondsSince1970
            var records: [TaskRegistration] = []
            var invalid = files.count > 256
            for file in files.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }).prefix(256) where file.pathExtension == "json" {
                let info = try file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
                guard info.isRegularFile == true, info.isSymbolicLink != true, (info.fileSize ?? 4097) <= 4096,
                      let data = try? Data(contentsOf: file), data.count <= 4096,
                      let record = try? decoder.decode(TaskRegistration.self, from: data),
                      file.deletingPathExtension().lastPathComponent.lowercased() == record.id.uuidString.lowercased()
                else { invalid = true; continue }
                if now.timeIntervalSince(record.heartbeatAt) > 600 {
                    // Only remove this source's UUID-named, decodable records.
                    try? manager.removeItem(at: file)
                } else if record.isValid(now: now) {
                    records.append(record)
                } else { invalid = true }
            }
            return (records.sorted { $0.id.uuidString < $1.id.uuidString }, invalid ? "Some task metadata was invalid or exceeded the 256-file scan limit; ignored." : nil)
        } catch { return ([], "Task metadata is unavailable: \(error.localizedDescription)") }
    }
}

enum TaskResourceAttribution {
    static func attribute(records: [ProcessRecord], classified: [ClassifiedProcess], registrations: [TaskRegistration],
                          resolver: any RuntimeProcessIdentityResolving, now: Date) -> (processes: [ClassifiedProcess], tasks: [TaskResourceSample]) {
        let byPID = Dictionary(records.map { ($0.pid, $0) }, uniquingKeysWith: { first, _ in first })
        let valid = registrations.filter { $0.isValid(now: now) }
        let eligible = valid.filter {
            guard $0.state == "active", now.timeIntervalSince($0.heartbeatAt) <= 30, byPID[$0.rootPID] != nil,
                  let identity = try? resolver.resolve(pid: pid_t($0.rootPID)) else { return false }
            return floor(identity.startedAt.timeIntervalSince1970) == floor($0.rootStartedAt.timeIntervalSince1970)
        }
        let original = Dictionary(classified.map { ($0.record.pid, $0) }, uniquingKeysWith: { first, _ in first })
        var assigned: [UUID: [ClassifiedProcess]] = [:]
        var all = original
        for process in records {
            var ancestors = Set<Int>()
            var current = process.pid
            while current > 1 && ancestors.insert(current).inserted {
                guard let parent = byPID[current] else { break }
                current = parent.ppid
            }
            let owners = eligible.filter { ancestors.contains($0.rootPID) }
            // Shared/overlapping roots cannot honestly be charged to one task.
            guard owners.count == 1, let owner = owners.first else { continue }
            let attributed = original[process.pid] ?? ClassifiedProcess(record: process, confidence: .likelyHelper,
                reason: "Descendant of a task root with verified PID and start time", rootName: owner.application)
            all[process.pid] = attributed
            assigned[owner.id, default: []].append(attributed)
        }
        let tasks = valid.map { record in
            let processes = (assigned[record.id] ?? []).sorted { $0.record.cpuPercent > $1.record.cpuPercent }
            let status = record.state != "active" ? record.state.capitalized
                : now.timeIntervalSince(record.heartbeatAt) > 30 ? "Reporting expired"
                : !eligible.contains(where: { $0.id == record.id }) ? "Process identity unverified"
                : processes.isEmpty ? "Shared process tree — attribution unavailable" : "Running · verified process tree"
            let progress = record.completed.map { completed in
                record.total.map { "\(completed) / \($0) units reported" } ?? "\(completed) units reported"
            }
            return TaskResourceSample(id: record.id, label: record.label, application: record.application,
                status: status, progress: progress, processes: processes)
        }
        return (all.values.sorted { $0.record.pid < $1.record.pid }, tasks)
    }
}

struct TaskHistoryBuffer: Sendable {
    var samples: [UUID: [HistorySample]] = [:]
    mutating func append(id: UUID, sample: HistorySample) { samples[id, default: []].append(sample) }
    mutating func prune(now: Date) {
        samples = samples.mapValues { $0.filter { now.timeIntervalSince($0.timestamp) <= 600 } }.filter { !$0.value.isEmpty }
    }
}
