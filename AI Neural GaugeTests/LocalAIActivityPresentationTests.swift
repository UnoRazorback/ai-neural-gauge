import XCTest
@testable import AI_Neural_Gauge

final class LocalAIActivityPresentationTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 2_000_000_000)
    private let firstID = UUID(uuidString: "11111111-1111-4111-8111-111111111111")!
    private let secondID = UUID(uuidString: "22222222-2222-4222-8222-222222222222")!

    func testMapsActiveFoundationModelsRecordWithAppReportedProvenance() throws {
        let snapshot = ledgerSnapshot(
            active: [record(activityID: firstID, productTask: .summarize)]
        )

        let activity = try XCTUnwrap(
            LocalAIActivityPresentation.activities(from: snapshot, now: now).first
        )

        XCTAssertEqual(activity.sourceID, firstID.uuidString)
        XCTAssertEqual(activity.id, firstID.uuidString)
        XCTAssertEqual(activity.kind, .localAIActivity)
        XCTAssertEqual(activity.title, "Apple Foundation Models · LocalOCR Studio")
        XCTAssertEqual(activity.detailNote, "Summarizing · On device · Active")
        XCTAssertEqual(activity.provenance, .appReported)
        XCTAssertNil(activity.model)
        XCTAssertNil(activity.memoryBytes)
        XCTAssertNil(activity.tokensIn)
        XCTAssertNil(activity.tokensOut)
    }

    func testCarriesStructuredOperationAndExplicitLifecycle() throws {
        let active = try XCTUnwrap(
            LocalAIActivityPresentation.activities(
                from: ledgerSnapshot(active: [record(productTask: .summarize)]),
                now: now
            ).first
        )
        XCTAssertEqual(active.operation, "Summarizing")
        XCTAssertEqual(active.lifecycle, .active)

        let outcomes: [(LocalAIOutcome, WorkloadActivityLifecycle)] = [
            (.success, .completed(.success)),
            (.failure, .completed(.failure)),
            (.cancelled, .completed(.interrupted))
        ]
        for (outcome, expectedLifecycle) in outcomes {
            let ended = try XCTUnwrap(
                LocalAIActivityPresentation.activities(
                    from: ledgerSnapshot(recent: [
                        record(
                            productTask: .extract,
                            state: .ended,
                            endedAt: now.addingTimeInterval(-60),
                            outcome: outcome
                        )
                    ]),
                    now: now
                ).first
            )
            XCTAssertEqual(ended.operation, "Extracting")
            XCTAssertEqual(ended.lifecycle, expectedLifecycle)
        }
    }

    func testMapsValidatedFoundationRuntimeToReviewedPublicLabel() throws {
        let snapshot = ledgerSnapshot(active: [
            record(runtimeIdentifier: "SystemLanguageModel.default")
        ])

        let activity = try XCTUnwrap(
            LocalAIActivityPresentation.activities(from: snapshot, now: now).first
        )

        XCTAssertEqual(activity.model, "Apple system language model")
        XCTAssertFalse(activity.detailDisplay(now: now).contains("SystemLanguageModel.default"))
    }

    func testRecentFailureUsesPastTenseWithoutErrorOrRuntimeContent() throws {
        let privateRuntime = "SystemLanguageModel.default"
        let snapshot = ledgerSnapshot(
            recent: [
                record(
                    activityID: firstID,
                    runtimeIdentifier: privateRuntime,
                    productTask: .summarize,
                    state: .ended,
                    endedAt: now.addingTimeInterval(-12 * 60),
                    outcome: .failure
                )
            ],
            validationCounts: [.forbiddenValue: 3]
        )

        let activity = try XCTUnwrap(
            LocalAIActivityPresentation.activities(from: snapshot, now: now).first
        )

        XCTAssertEqual(
            activity.detailNote,
            "Summarizing · On device · Ended with a reported failure · Completed 12 minutes ago"
        )
        let copiedPresentation = [
            activity.title,
            activity.detailNote ?? "",
            activity.model ?? "",
            activity.sourceID ?? ""
        ].joined(separator: "\n")
        XCTAssertFalse(copiedPresentation.contains(privateRuntime))
        XCTAssertFalse(copiedPresentation.contains("forbiddenValue"))
        XCTAssertFalse(copiedPresentation.contains("/"))
        XCTAssertFalse(copiedPresentation.localizedCaseInsensitiveContains("error"))
    }

    func testMapsEveryRuntimeFamilyAndProducerRoleToFixedSafeTitles() {
        let cases: [(LocalAIRuntimeFamily, LocalAIProducerRole, String)] = [
            (.foundationModels, .studio, "Apple Foundation Models · LocalOCR Studio"),
            (.coreML, .mcp, "Core ML · LocalOCR MCP"),
            (.mlx, .cli, "MLX · LocalOCR CLI"),
            (.localRuntime, .iosApp, "Local runtime · Participating app")
        ]

        for (index, testCase) in cases.enumerated() {
            let activityID = UUID(uuidString: String(format: "00000000-0000-4000-8000-%012d", index + 1))!
            let snapshot = ledgerSnapshot(
                active: [
                    record(
                        activityID: activityID,
                        producerRole: testCase.1,
                        runtimeFamily: testCase.0,
                        productTask: nil
                    )
                ]
            )

            XCTAssertEqual(
                LocalAIActivityPresentation.activities(from: snapshot, now: now).first?.title,
                testCase.2
            )
        }
    }

    func testMapsEveryProductTaskAndOperationToFixedSafeWording() {
        let productTasks: [(LocalAIProductTask, String)] = [
            (.summarize, "Summarizing"),
            (.organize, "Organizing"),
            (.extract, "Extracting")
        ]
        for (productTask, expected) in productTasks {
            let snapshot = ledgerSnapshot(active: [record(productTask: productTask)])
            XCTAssertEqual(
                LocalAIActivityPresentation.activities(from: snapshot, now: now).first?.detailNote,
                "\(expected) · On device · Active"
            )
        }

        let operations: [(LocalAIOperation, String)] = [
            (.generation, "Generation"),
            (.inference, "Inference"),
            (.embedding, "Embedding"),
            (.training, "Training"),
            (.fineTuning, "Fine-tuning")
        ]
        for (operation, expected) in operations {
            let snapshot = ledgerSnapshot(
                active: [record(operation: operation, productTask: nil)]
            )
            XCTAssertEqual(
                LocalAIActivityPresentation.activities(from: snapshot, now: now).first?.detailNote,
                "\(expected) · On device · Active"
            )
        }
    }

    func testMapsRoutesOutcomesAndRecentTimingWithoutInventedDetails() {
        let cases: [(LocalAIRoute, LocalAIOutcome, TimeInterval, String)] = [
            (.onDevice, .success, -30, "Inference · On device · Completed just now"),
            (.onDeviceLoopback, .cancelled, -60, "Inference · On-device loopback · Cancelled · Completed 1 minute ago"),
            (.onDevice, .failure, -7_200, "Inference · On device · Ended with a reported failure · Completed 2 hours ago")
        ]

        for testCase in cases {
            let snapshot = ledgerSnapshot(
                recent: [
                    record(
                        route: testCase.0,
                        operation: .inference,
                        productTask: nil,
                        state: .ended,
                        endedAt: now.addingTimeInterval(testCase.2),
                        outcome: testCase.1
                    )
                ]
            )

            XCTAssertEqual(
                LocalAIActivityPresentation.activities(from: snapshot, now: now).first?.detailNote,
                testCase.3
            )
        }
    }

    func testConcurrentRecordsWithSamePresentationRemainDistinctByUUID() {
        let snapshot = ledgerSnapshot(
            active: [
                record(activityID: firstID, productTask: .extract),
                record(activityID: secondID, productTask: .extract)
            ]
        )

        let activities = LocalAIActivityPresentation.activities(from: snapshot, now: now)

        XCTAssertEqual(activities.map(\.id), [firstID.uuidString, secondID.uuidString])
        XCTAssertEqual(Set(activities.map(\.id)).count, 2)
        XCTAssertEqual(Set(activities.map(\.title)).count, 1)
    }

    func testSourceAvailabilityPreservesNotConfiguredDisabledUnavailableAndAvailable() {
        XCTAssertEqual(
            LocalAIActivityPresentation.sourceAvailability(from: .notConfigured),
            .unsupported(message: "Activity source not configured.")
        )
        XCTAssertEqual(
            LocalAIActivityPresentation.sourceAvailability(from: .disabled),
            .unsupported(message: "Activity sharing disabled.")
        )
        XCTAssertEqual(
            LocalAIActivityPresentation.sourceAvailability(from: .unavailable),
            .failed(message: "Activity sharing unavailable.")
        )
        XCTAssertEqual(
            LocalAIActivityPresentation.sourceAvailability(
                from: .available(activeCount: 0, recentCount: 0, rejectedCount: 0)
            ),
            .available
        )
        XCTAssertNotEqual(
            LocalAIActivityPresentation.sourceAvailability(from: .notConfigured),
            .available
        )
    }

    private func ledgerSnapshot(
        active: [LocalAIActivityRecord] = [],
        recent: [LocalAIActivityRecord] = [],
        validationCounts: [LocalAIActivityValidationError.Category: Int] = [:]
    ) -> LocalAIActivityLedgerSnapshot {
        LocalAIActivityLedgerSnapshot(
            active: active,
            recent: recent,
            state: .available(
                activeCount: active.count,
                recentCount: recent.count,
                rejectedCount: validationCounts.values.reduce(0, +)
            ),
            validationCounts: validationCounts
        )
    }

    private func record(
        activityID: UUID = UUID(uuidString: "33333333-3333-4333-8333-333333333333")!,
        producerRole: LocalAIProducerRole = .studio,
        runtimeFamily: LocalAIRuntimeFamily = .foundationModels,
        runtimeIdentifier: String? = nil,
        route: LocalAIRoute = .onDevice,
        operation: LocalAIOperation = .generation,
        productTask: LocalAIProductTask? = .summarize,
        state: LocalAIState = .active,
        endedAt: Date? = nil,
        outcome: LocalAIOutcome? = nil
    ) -> LocalAIActivityRecord {
        LocalAIActivityRecord(
            schemaVersion: 1,
            activityID: activityID,
            producerID: "com.rayconsulting.localocr",
            producerRole: producerRole,
            platform: .macos,
            runtimeFamily: runtimeFamily,
            runtimeIdentifier: runtimeIdentifier,
            route: route,
            operation: operation,
            productTask: productTask,
            state: state,
            startedAt: now.addingTimeInterval(-900),
            heartbeatAt: now.addingTimeInterval(-10),
            expiresAt: state == .active ? now.addingTimeInterval(35) : now.addingTimeInterval(86_400),
            endedAt: endedAt,
            outcome: outcome,
            evidence: .participatingAppReported
        )
    }
}
