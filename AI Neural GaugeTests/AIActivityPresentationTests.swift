import Foundation
import XCTest
@testable import AI_Neural_Gauge

final class AIActivityPresentationTests: XCTestCase {
    func testCarriesStructuredRuntimeRoleOperationAndLifecycle() throws {
        let now = presentationDate("2026-10-02T14:02:00Z")
        let records = [
            presentationRecord(participant: .gemma, phase: .synthesis, stage: .generation),
            presentationRecord(
                participant: .gptOSS, phase: .critique, stage: .generation,
                state: .ended, outcome: .success
            ),
            presentationRecord(
                participant: .fable, phase: .answer, stage: .generation,
                state: .ended, outcome: .failure
            ),
            presentationRecord(
                participant: .gemma, phase: .answer, stage: .generation,
                state: .ended, outcome: .cancelled
            ),
            presentationRecord(participant: .gptOSS, phase: .answer, stage: .loading)
        ]
        let snapshot = AIActivityLedgerSnapshot(
            active: [records[0]], recent: Array(records[1...3]), expired: [records[4]],
            state: .available(activeCount: 1, recentCount: 3, rejectedCount: 0),
            rejectedCount: 0
        )

        let activities = AIActivityPresentation.activities(from: snapshot, now: now)

        XCTAssertEqual(activities[0].model, "Gemma 4 26B A4B Q8")
        XCTAssertEqual(activities[0].role, "Strategic architect & synthesizer")
        XCTAssertEqual(activities[0].operation, "Synthesis · Generating")
        XCTAssertEqual(activities[0].lifecycle, .active)
        XCTAssertEqual(activities[1].model, "GPT-OSS 120B MXFP4")
        XCTAssertEqual(activities[1].lifecycle, .completed(.success))
        XCTAssertEqual(activities[2].model, "Claude Fable 5.1")
        XCTAssertEqual(activities[2].lifecycle, .completed(.failure))
        XCTAssertEqual(activities[3].lifecycle, .completed(.interrupted))
        XCTAssertEqual(activities[4].lifecycle, .reportingExpired)
    }

    func testMapsActiveLocalParticipantsAndCloudFableWithoutFabricatedMetrics() throws {
        let now = presentationDate("2026-10-02T14:00:15Z")
        let records = [
            presentationRecord(participant: .gemma, phase: .synthesis, stage: .generation),
            presentationRecord(participant: .gptOSS, phase: .critique, stage: .loading),
            presentationRecord(participant: .fable, phase: .answer, stage: .generation)
        ]
        let snapshot = AIActivityLedgerSnapshot(
            active: records, recent: [],
            state: .available(activeCount: 3, recentCount: 0, rejectedCount: 0),
            rejectedCount: 0
        )

        let activities = AIActivityPresentation.activities(from: snapshot, now: now)

        XCTAssertEqual(activities.map(\.kind), [.aiActivity, .aiActivity, .aiActivity])
        XCTAssertEqual(activities.map(\.title), ["Gemma", "GPT-OSS", "Fable"])
        XCTAssertEqual(activities.map(\.route), [.local, .local, .cloud])
        XCTAssertEqual(activities.map(\.provenance), [.appReported, .appReported, .appReported])
        XCTAssertTrue(activities.allSatisfy {
            $0.tokensIn == nil && $0.tokensOut == nil && $0.contextUsedTokens == nil && $0.memoryBytes == nil
        })
        XCTAssertEqual(activities[0].detailNote, "Strategic architect & synthesizer · Synthesis · Generating · Active")
        XCTAssertEqual(activities[1].detailNote, "Contrarian reasoning analyst · Critique · Loading · Active")
        XCTAssertEqual(activities[2].detailNote, "Independent reviewer · Answer · Generating · Cloud · Active")
    }

    func testMapsRecentOutcomesAndSourceAvailabilityTruthfully() throws {
        let now = presentationDate("2026-10-02T14:02:00Z")
        let ended = presentationRecord(
            participant: .gemma, phase: .answer, stage: .generation,
            state: .ended, outcome: .failure
        )
        let snapshot = AIActivityLedgerSnapshot(
            active: [], recent: [ended],
            state: .available(activeCount: 0, recentCount: 1, rejectedCount: 2),
            rejectedCount: 2
        )

        let activity = try XCTUnwrap(AIActivityPresentation.activities(from: snapshot, now: now).first)

        XCTAssertEqual(activity.detailNote, "Strategic architect & synthesizer · Answer · Generating · Reported failure · Completed 2 minutes ago")
        XCTAssertEqual(AIActivityPresentation.sourceAvailability(from: .notConfigured), .unsupported(message: "Roundtable activity source not configured."))
        XCTAssertEqual(AIActivityPresentation.sourceAvailability(from: .disabled), .unsupported(message: "Roundtable activity sharing disabled."))
        XCTAssertEqual(AIActivityPresentation.sourceAvailability(from: .unavailable), .failed(message: "Roundtable activity sharing unavailable."))
        XCTAssertEqual(AIActivityPresentation.sourceAvailability(from: snapshot.state), .available)
    }
}

private func presentationRecord(
    participant: RoundtableParticipant,
    phase: AIActivityPhase,
    stage: AIActivityStage,
    state: AIActivityState = .active,
    outcome: AIActivityOutcome? = nil
) -> AIActivityRecord {
    let profile = RoundtableProducerProfile.combination(for: participant)
    let heartbeat = presentationDate("2026-10-02T14:00:00Z")
    let endedAt = state == .ended ? heartbeat : nil
    return .init(
        schemaVersion: 2, activityID: UUID(), sessionID: UUID(),
        producerID: RoundtableProducerProfile.producerID, producerRole: .orchestrator,
        platform: .macos, participant: participant, participantRole: profile.role,
        phase: phase, stage: stage, runtimeFamily: profile.runtimeFamily,
        runtimeIdentifier: profile.runtimeIdentifier, route: profile.route,
        runtimePID: profile.route == .cloud ? nil : 43_210,
        runtimeStartedAt: profile.route == .cloud ? nil : presentationDate("2026-10-02T13:59:50Z"),
        state: state, startedAt: presentationDate("2026-10-02T13:59:55Z"),
        heartbeatAt: heartbeat,
        expiresAt: state == .active ? heartbeat.addingTimeInterval(45) : heartbeat.addingTimeInterval(86_400),
        endedAt: endedAt, outcome: outcome, evidence: .participatingAppReported
    )
}

private func presentationDate(_ value: String) -> Date {
    ISO8601DateFormatter().date(from: value)!
}
