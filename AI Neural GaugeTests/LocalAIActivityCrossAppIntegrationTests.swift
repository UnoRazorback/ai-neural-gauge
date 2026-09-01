import Foundation
import XCTest
@testable import AI_Neural_Gauge

final class LocalAIActivityCrossAppIntegrationTests: XCTestCase {
    func testReadsProducerPhaseFromInjectedContainer() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let container = environment["LOCAL_AI_ACTIVITY_ACCEPTANCE_CONTAINER"],
              let expectation = environment["LOCAL_AI_ACTIVITY_ACCEPTANCE_EXPECTATION"],
              let nowValue = environment["LOCAL_AI_ACTIVITY_ACCEPTANCE_NOW"]
        else {
            throw XCTSkip("Injected Local AI Activity acceptance harness is absent")
        }
        let expectedPhase = try XCTUnwrap(CrossAppAcceptanceExpectation(rawValue: expectation))
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: nowValue))
        let containerURL = URL(fileURLWithPath: container, isDirectory: true)
        let suppliedActivityID = try expectedPhase.suppliedActivityID(in: containerURL)
        let reader = LocalAIActivityLedgerReader(
            containerLocator: CrossAppInjectedContainer(url: containerURL)
        )

        let snapshot = reader.scan(now: now)

        XCTAssertEqual(
            CrossAppAcceptanceObservation(snapshot: snapshot),
            expectedPhase.expectedObservation(
                activityID: expectedPhase == .expiredRecent ? nil : suppliedActivityID
            )
        )
    }

    // Catches acceptance checks that look only for a nonempty array and miss wrong state, task, outcome, ID, or counts.
    func testEveryCrossAppExpectationHasAnExactObservationAndRejectsMutations() throws {
        let id = UUID(uuidString: "aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee")!
        let cases: [(String, LocalAIActivityLedgerSnapshot, UUID?)] = [
            ("active", crossAppSnapshot(active: [crossAppRecord(id: id, state: .active)]), id),
            (
                "recent_success",
                crossAppSnapshot(recent: [crossAppRecord(id: id, state: .ended, outcome: .success)]),
                id
            ),
            (
                "recent_cancelled",
                crossAppSnapshot(recent: [crossAppRecord(id: id, state: .ended, outcome: .cancelled)]),
                id
            ),
            (
                "recent_failure",
                crossAppSnapshot(recent: [crossAppRecord(id: id, state: .ended, outcome: .failure)]),
                id
            ),
            ("expired_recent", crossAppSnapshot(), nil)
        ]

        for (rawExpectation, snapshot, expectedID) in cases {
            let expectation = try XCTUnwrap(CrossAppAcceptanceExpectation(rawValue: rawExpectation))
            XCTAssertEqual(
                CrossAppAcceptanceObservation(snapshot: snapshot),
                expectation.expectedObservation(activityID: expectedID),
                rawExpectation
            )
        }

        let activeExpectation = try XCTUnwrap(CrossAppAcceptanceExpectation(rawValue: "active"))
            .expectedObservation(activityID: id)
        let mutations = [
            crossAppSnapshot(
                active: [crossAppRecord(id: id, state: .active)],
                state: .available(activeCount: 2, recentCount: 0, rejectedCount: 0)
            ),
            crossAppSnapshot(active: [crossAppRecord(
                id: UUID(uuidString: "bbbbbbbb-cccc-4ddd-8eee-ffffffffffff")!,
                state: .active
            )]),
            crossAppSnapshot(active: [crossAppRecord(id: id, state: .active, task: .extract)]),
            crossAppSnapshot(active: [crossAppRecord(id: id, state: .ended, outcome: .success)]),
            crossAppSnapshot(
                active: [crossAppRecord(id: id, state: .active)],
                state: .available(activeCount: 1, recentCount: 0, rejectedCount: 1),
                validationCounts: [.invalidIdentifier: 1]
            )
        ]
        for mutation in mutations {
            XCTAssertNotEqual(CrossAppAcceptanceObservation(snapshot: mutation), activeExpectation)
        }

        let expiredExpectation = try XCTUnwrap(CrossAppAcceptanceExpectation(rawValue: "expired_recent"))
            .expectedObservation(activityID: nil)
        XCTAssertNotEqual(
            CrossAppAcceptanceObservation(snapshot: .unavailable),
            expiredExpectation
        )
    }
}

private struct CrossAppInjectedContainer: LocalAIActivityContainerLocating {
    let url: URL?
    func containerURL() -> URL? { url }
}

private func crossAppSnapshot(
    active: [LocalAIActivityRecord] = [],
    recent: [LocalAIActivityRecord] = [],
    state: LocalAIActivitySourceState? = nil,
    validationCounts: [LocalAIActivityValidationError.Category: Int] = [:]
) -> LocalAIActivityLedgerSnapshot {
    LocalAIActivityLedgerSnapshot(
        active: active,
        recent: recent,
        state: state ?? .available(
            activeCount: active.count,
            recentCount: recent.count,
            rejectedCount: validationCounts.values.reduce(0, +)
        ),
        validationCounts: validationCounts
    )
}

private func crossAppRecord(
    id: UUID,
    state: LocalAIState,
    task: LocalAIProductTask = .summarize,
    outcome: LocalAIOutcome? = nil
) -> LocalAIActivityRecord {
    LocalAIActivityRecord(
        schemaVersion: 1,
        activityID: id,
        producerID: "com.rayconsulting.localocr",
        producerRole: .studio,
        platform: .macos,
        runtimeFamily: .foundationModels,
        runtimeIdentifier: "SystemLanguageModel.default",
        route: .onDevice,
        operation: .generation,
        productTask: task,
        state: state,
        startedAt: Date(timeIntervalSince1970: 1_788_184_800),
        heartbeatAt: Date(timeIntervalSince1970: 1_788_184_800),
        expiresAt: Date(timeIntervalSince1970: 1_788_271_220),
        endedAt: state == .ended ? Date(timeIntervalSince1970: 1_788_184_820) : nil,
        outcome: outcome,
        evidence: .participatingAppReported
    )
}

private enum CrossAppAcceptanceExpectation: String {
    case active
    case recentSuccess = "recent_success"
    case recentCancelled = "recent_cancelled"
    case recentFailure = "recent_failure"
    case expiredRecent = "expired_recent"

    func suppliedActivityID(in containerURL: URL) throws -> UUID {
        let directoryName = self == .active ? "active" : "recent"
        let directory = containerURL
            .appendingPathComponent("LocalAIActivity/v1", isDirectory: true)
            .appendingPathComponent(directoryName, isDirectory: true)
        let identifiers = try FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil
        ).compactMap { url -> UUID? in
            guard url.pathExtension == "json" else { return nil }
            return UUID(uuidString: url.deletingPathExtension().lastPathComponent)
        }
        guard identifiers.count == 1, let identifier = identifiers.first else {
            throw CrossAppAcceptanceFixtureError.invalidActivityIdentity
        }
        return identifier
    }

    func expectedObservation(activityID: UUID?) -> CrossAppAcceptanceObservation {
        switch self {
        case .active:
            return .init(
                state: .available(activeCount: 1, recentCount: 0, rejectedCount: 0),
                active: [.init(
                    activityID: activityID,
                    state: .active,
                    productTask: .summarize,
                    outcome: nil
                )],
                recent: [],
                validationCounts: [:]
            )
        case .recentSuccess:
            return endedObservation(activityID: activityID, outcome: .success)
        case .recentCancelled:
            return endedObservation(activityID: activityID, outcome: .cancelled)
        case .recentFailure:
            return endedObservation(activityID: activityID, outcome: .failure)
        case .expiredRecent:
            return .init(
                state: .available(activeCount: 0, recentCount: 0, rejectedCount: 0),
                active: [],
                recent: [],
                validationCounts: [:]
            )
        }
    }

    private func endedObservation(
        activityID: UUID?,
        outcome: LocalAIOutcome
    ) -> CrossAppAcceptanceObservation {
        .init(
            state: .available(activeCount: 0, recentCount: 1, rejectedCount: 0),
            active: [],
            recent: [.init(
                activityID: activityID,
                state: .ended,
                productTask: .summarize,
                outcome: outcome
            )],
            validationCounts: [:]
        )
    }
}

private enum CrossAppAcceptanceFixtureError: Error {
    case invalidActivityIdentity
}

private struct CrossAppAcceptanceObservation: Equatable {
    let state: LocalAIActivitySourceState
    let active: [CrossAppRecordObservation]
    let recent: [CrossAppRecordObservation]
    let validationCounts: [LocalAIActivityValidationError.Category: Int]

    init(snapshot: LocalAIActivityLedgerSnapshot) {
        state = snapshot.state
        active = snapshot.active.map(CrossAppRecordObservation.init)
        recent = snapshot.recent.map(CrossAppRecordObservation.init)
        validationCounts = snapshot.validationCounts
    }

    init(
        state: LocalAIActivitySourceState,
        active: [CrossAppRecordObservation],
        recent: [CrossAppRecordObservation],
        validationCounts: [LocalAIActivityValidationError.Category: Int]
    ) {
        self.state = state
        self.active = active
        self.recent = recent
        self.validationCounts = validationCounts
    }
}

private struct CrossAppRecordObservation: Equatable {
    let activityID: UUID?
    let state: LocalAIState
    let productTask: LocalAIProductTask?
    let outcome: LocalAIOutcome?

    init(_ record: LocalAIActivityRecord) {
        activityID = record.activityID
        state = record.state
        productTask = record.productTask
        outcome = record.outcome
    }

    init(
        activityID: UUID?,
        state: LocalAIState,
        productTask: LocalAIProductTask?,
        outcome: LocalAIOutcome?
    ) {
        self.activityID = activityID
        self.state = state
        self.productTask = productTask
        self.outcome = outcome
    }
}
