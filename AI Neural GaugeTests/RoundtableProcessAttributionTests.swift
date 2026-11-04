import Foundation
import XCTest
@testable import AI_Neural_Gauge

final class RoundtableProcessAttributionTests: XCTestCase {
    func testRelabelsExactActiveLocalRuntimeAndPreservesMetrics() {
        let startedAt = attributionDate("2026-10-02T13:59:50Z")
        let processes = [classifiedRuntime(pid: 43_210, cpu: 37.5, rss: 2_048)]
        let resolver = StubRuntimeIdentityResolver(results: [
            43_210: .success(.init(executableBasename: "llama-server", startedAt: startedAt))
        ])

        let result = RoundtableProcessAttribution.relabel(
            processes: processes,
            records: [attributionRecord(pid: 43_210, runtimeStartedAt: startedAt)],
            resolver: resolver
        )

        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result[0].rootName, "AI Roundtable · Gemma")
        XCTAssertEqual(result[0].reason, "Verified AI Roundtable runtime")
        XCTAssertEqual(result[0].record, processes[0].record)
        XCTAssertEqual(result.reduce(0) { $0 + $1.record.cpuPercent }, 37.5, accuracy: 0.001)
        XCTAssertEqual(result.reduce(Int64(0)) { $0 + $1.record.memoryBytes }, 2_097_152)
    }

    func testMatchesStartTimeWithinWholeSecondPrecision() {
        let recorded = attributionDate("2026-10-02T13:59:50Z")
        let resolved = recorded.addingTimeInterval(0.75)
        let process = classifiedRuntime(pid: 43_210)

        let result = RoundtableProcessAttribution.relabel(
            processes: [process],
            records: [attributionRecord(pid: 43_210, runtimeStartedAt: recorded)],
            resolver: StubRuntimeIdentityResolver(results: [
                43_210: .success(.init(executableBasename: "llama-server", startedAt: resolved))
            ])
        )

        XCTAssertEqual(result[0].rootName, "AI Roundtable · Gemma")
    }

    func testPIDReuseExecutableMismatchAndMissingProcessRemainUnchanged() {
        let startedAt = attributionDate("2026-10-02T13:59:50Z")
        let process = classifiedRuntime(pid: 43_210)
        let records = [attributionRecord(pid: 43_210, runtimeStartedAt: startedAt)]
        let cases: [Result<RuntimeProcessIdentity, Error>] = [
            .success(.init(executableBasename: "llama-server", startedAt: startedAt.addingTimeInterval(2))),
            .success(.init(executableBasename: "ollama", startedAt: startedAt)),
            .failure(RuntimeIdentityTestError.missing)
        ]

        for result in cases {
            let attributed = RoundtableProcessAttribution.relabel(
                processes: [process],
                records: records,
                resolver: StubRuntimeIdentityResolver(results: [43_210: result])
            )
            XCTAssertEqual(attributed, [process])
        }
    }

    func testCloudEndedAndRecordForMissingSampledProcessNeverRelabel() {
        let process = classifiedRuntime(pid: 43_210)
        let local = attributionRecord(pid: 43_210)
        let cloud = attributionRecord(pid: nil, participant: .fable, route: .cloud, runtimeStartedAt: nil)
        let ended = replacingAttributionLifecycle(local, state: .ended, outcome: .success)
        let missing = attributionRecord(pid: 99_999)
        let resolver = StubRuntimeIdentityResolver(results: [
            43_210: .success(.init(executableBasename: "llama-server", startedAt: local.runtimeStartedAt!))
        ])

        for records in [[cloud], [ended], [missing]] {
            XCTAssertEqual(
                RoundtableProcessAttribution.relabel(processes: [process], records: records, resolver: resolver),
                [process]
            )
        }
    }

    func testTwoActiveRecordsTargetingOneProcessFailClosedWithoutRelabeling() {
        let process = classifiedRuntime(pid: 43_210)
        let first = attributionRecord(pid: 43_210, phase: .answer)
        let second = attributionRecord(pid: 43_210, phase: .critique)
        let resolver = StubRuntimeIdentityResolver(results: [
            43_210: .success(.init(executableBasename: "llama-server", startedAt: first.runtimeStartedAt!))
        ])

        let result = RoundtableProcessAttribution.relabel(
            processes: [process], records: [first, second], resolver: resolver
        )

        XCTAssertEqual(result, [process])
    }

    func testOnlyTargetProcessChangesAndAggregateProcessCountAndResourcesStayExact() {
        let target = classifiedRuntime(pid: 43_210, cpu: 20, rss: 3_000)
        let other = classifiedRuntime(pid: 43_211, cpu: 10, rss: 4_000)
        let record = attributionRecord(pid: 43_210)
        let resolver = StubRuntimeIdentityResolver(results: [
            43_210: .success(.init(executableBasename: "llama-server", startedAt: record.runtimeStartedAt!))
        ])

        let result = RoundtableProcessAttribution.relabel(
            processes: [target, other], records: [record], resolver: resolver
        )

        XCTAssertEqual(result.count, 2)
        XCTAssertEqual(result[0].rootName, "AI Roundtable · Gemma")
        XCTAssertEqual(result[1], other)
        XCTAssertEqual(result.reduce(0) { $0 + $1.record.cpuPercent }, 30, accuracy: 0.001)
        XCTAssertEqual(result.reduce(Int64(0)) { $0 + $1.record.memoryBytes }, Int64(7_000 * 1_024))
    }
}

private struct StubRuntimeIdentityResolver: RuntimeProcessIdentityResolving {
    let results: [pid_t: Result<RuntimeProcessIdentity, Error>]

    func resolve(pid: pid_t) throws -> RuntimeProcessIdentity {
        try results[pid, default: .failure(RuntimeIdentityTestError.missing)].get()
    }
}

private enum RuntimeIdentityTestError: Error { case missing }

private func classifiedRuntime(pid: Int, cpu: Double = 4, rss: Int = 1_024) -> ClassifiedProcess {
    ClassifiedProcess(
        record: .init(
            pid: pid, ppid: 1, cpuPercent: cpu, memoryPercent: 0.1,
            rssKilobytes: rss, commandName: "llama-server", arguments: "/usr/local/bin/llama-server"
        ),
        confidence: .possibleHelper,
        reason: "Process name observed; backend identity and inference not verified",
        rootName: "llama.cpp (process observed)"
    )
}

private func attributionRecord(
    pid: Int?,
    participant: RoundtableParticipant = .gemma,
    phase: AIActivityPhase = .answer,
    route: AIActivityRoute = .onDeviceLoopback,
    runtimeStartedAt: Date? = attributionDate("2026-10-02T13:59:50Z")
) -> AIActivityRecord {
    let isCloud = route == .cloud
    return AIActivityRecord(
        schemaVersion: 2,
        activityID: UUID(),
        sessionID: UUID(),
        producerID: RoundtableProducerProfile.producerID,
        producerRole: .orchestrator,
        platform: .macos,
        participant: participant,
        participantRole: isCloud ? .independentReviewer : .strategicArchitectSynthesizer,
        phase: phase,
        stage: .generation,
        runtimeFamily: isCloud ? .claude : .llamaCpp,
        runtimeIdentifier: isCloud ? .claudeFable5_1 : .gemma4_26BA4BQ8,
        route: route,
        runtimePID: pid,
        runtimeStartedAt: runtimeStartedAt,
        state: .active,
        startedAt: attributionDate("2026-10-02T13:59:55Z"),
        heartbeatAt: attributionDate("2026-10-02T14:00:00Z"),
        expiresAt: attributionDate("2026-10-02T14:00:45Z"),
        endedAt: nil,
        outcome: nil,
        evidence: .participatingAppReported
    )
}

private func replacingAttributionLifecycle(
    _ record: AIActivityRecord,
    state: AIActivityState,
    outcome: AIActivityOutcome
) -> AIActivityRecord {
    AIActivityRecord(
        schemaVersion: record.schemaVersion, activityID: record.activityID, sessionID: record.sessionID,
        producerID: record.producerID, producerRole: record.producerRole, platform: record.platform,
        participant: record.participant, participantRole: record.participantRole, phase: record.phase,
        stage: record.stage, runtimeFamily: record.runtimeFamily, runtimeIdentifier: record.runtimeIdentifier,
        route: record.route, runtimePID: record.runtimePID, runtimeStartedAt: record.runtimeStartedAt,
        state: state, startedAt: record.startedAt, heartbeatAt: record.heartbeatAt,
        expiresAt: record.heartbeatAt.addingTimeInterval(24 * 60 * 60),
        endedAt: record.heartbeatAt, outcome: outcome, evidence: record.evidence
    )
}

private func attributionDate(_ value: String) -> Date { ISO8601DateFormatter().date(from: value)! }

final class TaskResourceAttributionTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func process(_ pid: Int, _ parent: Int, _ name: String = "gzip") -> ProcessRecord {
        .init(pid: pid, ppid: parent, cpuPercent: 25, memoryPercent: 0, rssKilobytes: 10, commandName: name, arguments: name)
    }
    private func task(_ pid: Int, started: Date? = nil) -> TaskRegistration {
        .init(version: 1, id: UUID(), label: "HVAC import", application: "ChatGPT / Codex", rootPID: pid,
              rootStartedAt: started ?? now, heartbeatAt: now, state: "active", completed: 3, total: 10)
    }
    func testIncludesGenericDescendantsAndDoesNotDoubleCountKnownProcesses() {
        let root = process(10, 1, "python3"), child = process(11, 10), grandchild = process(12, 11, "sqlite3")
        let result = TaskResourceAttribution.attribute(records: [root, child, grandchild], classified: [
            .init(record: root, confidence: .likelyHelper, reason: "helper", rootName: "ChatGPT / Codex")
        ], registrations: [task(10)], resolver: TaskIdentityStub(start: now), now: now)
        XCTAssertEqual(result.processes.count, 3)
        XCTAssertEqual(result.tasks.first?.processes.count, 3)
        XCTAssertEqual(result.tasks.first?.cpuPercent, 75)
    }
    func testRejectsReusedPIDAndExpiredHeartbeat() {
        let root = process(10, 1)
        XCTAssertTrue(TaskResourceAttribution.attribute(records: [root], classified: [], registrations: [task(10)],
            resolver: TaskIdentityStub(start: now.addingTimeInterval(5)), now: now).tasks.first!.processes.isEmpty)
        XCTAssertTrue(TaskResourceAttribution.attribute(records: [root], classified: [], registrations: [task(10)],
            resolver: TaskIdentityStub(start: now), now: now.addingTimeInterval(31)).tasks.first!.processes.isEmpty)
    }
    func testOverlappingRootsRemainUnassigned() {
        let root = process(10, 1), child = process(11, 10)
        let result = TaskResourceAttribution.attribute(records: [root, child], classified: [], registrations: [task(10), task(11)],
            resolver: TaskIdentityStub(start: now), now: now)
        XCTAssertEqual(result.tasks.map { $0.processes.count }, [1, 0])
        XCTAssertEqual(result.processes.count, 1)
    }
    func testInvalidRegistrationAndHistoryRetention() {
        XCTAssertTrue(task(10).isValid(now: now))
        XCTAssertFalse(task(-1).isValid(now: now))
        var history = TaskHistoryBuffer()
        history.append(id: task(10).id, sample: .init(timestamp: now, cpuPercent: 50, memoryBytes: 10))
        history.prune(now: now.addingTimeInterval(601))
        XCTAssertTrue(history.samples.isEmpty)
    }
}
private struct TaskIdentityStub: RuntimeProcessIdentityResolving {
    let start: Date
    func resolve(pid: pid_t) throws -> RuntimeProcessIdentity { .init(executableBasename: "python3", startedAt: start) }
}

final class TaskResourceLiveTests: XCTestCase {
    func testLauncherRegistersVerifiableProcessTreeAndCompletion() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let launcher = root.appendingPathComponent("scripts/gauge-task")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["python3", launcher.path, "--directory", directory.path, "--label", "Attribution test", "--", "/bin/sleep", "20"]
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        try process.run()
        defer { if process.isRunning { process.terminate(); process.waitUntilExit() } }
        let source = TaskRegistrationSource(directory: directory)
        var registration: TaskRegistration?
        for _ in 0..<50 {
            registration = source.read(now: .now).records.first
            if registration != nil { break }
            try await Task.sleep(for: .milliseconds(100))
        }
        let record = try XCTUnwrap(registration)
        XCTAssertEqual(record.rootPID, Int(process.processIdentifier))
        let identity = try SystemRuntimeProcessIdentityResolver().resolve(pid: process.processIdentifier)
        XCTAssertEqual(floor(identity.startedAt.timeIntervalSince1970), floor(record.rootStartedAt.timeIntervalSince1970))
        let records = ProcessListSampler().sample()
        let result = TaskResourceAttribution.attribute(records: records, classified: [], registrations: [record],
            resolver: SystemRuntimeProcessIdentityResolver(), now: .now)
        XCTAssertTrue(result.tasks.first?.processes.contains { $0.record.pid == record.rootPID } == true)
        // Signal forwarding must finish the worker and leave an explicit interrupted record.
        process.terminate()
        process.waitUntilExit()
        XCTAssertEqual(source.read(now: .now).records.first?.state, "interrupted")
    }

    func testSourceRejectsSymlinksMalformedAndOversizedRecords() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try Data("not JSON".utf8).write(to: directory.appendingPathComponent("bad.json"))
        try Data(repeating: 65, count: 5000).write(to: directory.appendingPathComponent("large.json"))
        try FileManager.default.createSymbolicLink(atPath: directory.appendingPathComponent("link.json").path, withDestinationPath: "/etc/hosts")
        let result = TaskRegistrationSource(directory: directory).read(now: .now)
        XCTAssertTrue(result.records.isEmpty)
        XCTAssertNotNil(result.diagnostic)
    }
}
