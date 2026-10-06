import Foundation

enum AIActivityPresentation {
    static func activities(from snapshot: AIActivityLedgerSnapshot, now: Date) -> [WorkloadActivity] {
        snapshot.active.map { activity(from: $0, now: now) }
            + snapshot.recent.map { activity(from: $0, now: now) }
            + snapshot.expired.map { activity(from: $0, now: now, lifecycle: .reportingExpired) }
    }

    static func sourceAvailability(from state: AIActivitySourceState) -> SourceAvailability {
        switch state {
        case .notConfigured:
            .unsupported(message: "Roundtable activity source not configured.")
        case .disabled:
            .unsupported(message: "Roundtable activity sharing disabled.")
        case .unavailable:
            .failed(message: "Roundtable activity sharing unavailable.")
        case .available:
            .available
        }
    }

    private static func activity(
        from record: AIActivityRecord,
        now: Date,
        lifecycle lifecycleOverride: WorkloadActivityLifecycle? = nil
    ) -> WorkloadActivity {
        WorkloadActivity(
            kind: .aiActivity,
            title: participantTitle(record.participant),
            model: runtimeTitle(record.runtimeIdentifier),
            role: roleTitle(record.participantRole),
            operation: "\(phaseTitle(record.phase)) · \(stageTitle(record.stage))",
            lifecycle: lifecycleOverride ?? lifecycle(record),
            route: record.route == .cloud ? .cloud : .local,
            tokensIn: nil,
            tokensOut: nil,
            contextUsedTokens: nil,
            memoryBytes: nil,
            lastActivity: record.endedAt ?? record.heartbeatAt,
            detailNote: detail(record, now: now),
            sourceID: record.activityID.uuidString,
            provenance: .appReported
        )
    }

    private static func participantTitle(_ participant: RoundtableParticipant) -> String {
        switch participant {
        case .gemma: "Gemma"
        case .gptOSS: "GPT-OSS"
        case .fable: "Fable"
        }
    }

    private static func roleTitle(_ role: AIActivityParticipantRole) -> String {
        switch role {
        case .strategicArchitectSynthesizer: "Strategic architect & synthesizer"
        case .contrarianReasoningAnalyst: "Contrarian reasoning analyst"
        case .independentReviewer: "Independent reviewer"
        }
    }

    private static func runtimeTitle(_ runtime: AIActivityRuntimeIdentifier) -> String {
        switch runtime {
        case .gemma4_26BA4BQ8: "Gemma 4 26B A4B Q8"
        case .gptOSS120BMXFP4: "GPT-OSS 120B MXFP4"
        case .claudeFable5_1: "Claude Fable 5.1"
        }
    }

    private static func lifecycle(_ record: AIActivityRecord) -> WorkloadActivityLifecycle {
        guard record.state == .ended else { return .active }
        return switch record.outcome {
        case .success: .completed(.success)
        case .failure: .completed(.failure)
        case .cancelled: .completed(.interrupted)
        case .none: .unknown
        }
    }

    private static func phaseTitle(_ phase: AIActivityPhase) -> String {
        switch phase {
        case .answer: "Answer"
        case .critique: "Critique"
        case .synthesis: "Synthesis"
        }
    }

    private static func stageTitle(_ stage: AIActivityStage) -> String {
        switch stage {
        case .loading: "Loading"
        case .generation: "Generating"
        }
    }

    private static func detail(_ record: AIActivityRecord, now: Date) -> String {
        var parts = [roleTitle(record.participantRole), phaseTitle(record.phase), stageTitle(record.stage)]
        if record.route == .cloud { parts.append("Cloud") }
        if record.state == .active {
            parts.append("Active")
        } else {
            switch record.outcome {
            case .failure: parts.append("Reported failure")
            case .cancelled: parts.append("Cancelled")
            case .success, .none: break
            }
            parts.append(completionTitle(endedAt: record.endedAt, now: now))
        }
        return parts.joined(separator: " · ")
    }

    private static func completionTitle(endedAt: Date?, now: Date) -> String {
        guard let endedAt else { return "Completed recently" }
        let seconds = max(0, Int(now.timeIntervalSince(endedAt)))
        if seconds < 60 { return "Completed just now" }
        if seconds < 3_600 {
            let minutes = seconds / 60
            return "Completed \(minutes) minute\(minutes == 1 ? "" : "s") ago"
        }
        let hours = seconds / 3_600
        return "Completed \(hours) hour\(hours == 1 ? "" : "s") ago"
    }
}
