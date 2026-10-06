import Foundation

enum LocalAIActivityPresentation {
    static func activities(
        from snapshot: LocalAIActivityLedgerSnapshot,
        now: Date
    ) -> [WorkloadActivity] {
        snapshot.active.map { activity(from: $0, now: now) }
            + snapshot.recent.map { activity(from: $0, now: now) }
    }

    static func sourceAvailability(
        from state: LocalAIActivitySourceState
    ) -> SourceAvailability {
        switch state {
        case .notConfigured:
            .unsupported(message: "Activity source not configured.")
        case .disabled:
            .unsupported(message: "Activity sharing disabled.")
        case .unavailable:
            .failed(message: "Activity sharing unavailable.")
        case .available:
            .available
        }
    }

    private static func activity(
        from record: LocalAIActivityRecord,
        now: Date
    ) -> WorkloadActivity {
        WorkloadActivity(
            kind: .localAIActivity,
            title: "\(runtimeTitle(record.runtimeFamily)) · \(producerTitle(record.producerRole))",
            model: runtimeIdentifierTitle(record),
            operation: taskTitle(record),
            lifecycle: lifecycle(record),
            route: .local,
            routeDetail: routeTitle(record.route),
            lastActivity: record.endedAt ?? record.heartbeatAt,
            detailNote: detail(record, now: now),
            sourceID: record.activityID.uuidString,
            provenance: .appReported
        )
    }

    private static func runtimeIdentifierTitle(_ record: LocalAIActivityRecord) -> String? {
        guard record.runtimeFamily == .foundationModels,
              record.runtimeIdentifier == "SystemLanguageModel.default"
        else { return nil }
        return "Apple system language model"
    }

    private static func lifecycle(_ record: LocalAIActivityRecord) -> WorkloadActivityLifecycle {
        switch (record.state, record.outcome) {
        case (.active, _): .active
        case (.ended, .success): .completed(.success)
        case (.ended, .failure): .completed(.failure)
        case (.ended, .cancelled): .completed(.interrupted)
        case (.ended, nil): .unknown
        }
    }

    private static func runtimeTitle(_ runtime: LocalAIRuntimeFamily) -> String {
        switch runtime {
        case .foundationModels: "Apple Foundation Models"
        case .coreML: "Core ML"
        case .mlx: "MLX"
        case .localRuntime: "Local runtime"
        }
    }

    private static func producerTitle(_ role: LocalAIProducerRole) -> String {
        switch role {
        case .studio: "LocalOCR Studio"
        case .mcp: "LocalOCR MCP"
        case .cli: "LocalOCR CLI"
        case .iosApp: "Participating app"
        }
    }

    private static func detail(_ record: LocalAIActivityRecord, now: Date) -> String {
        var parts = [taskTitle(record), routeTitle(record.route)]
        switch record.state {
        case .active:
            parts.append("Active")
        case .ended:
            if let outcome = record.outcome, let outcomeTitle = outcomeTitle(outcome) {
                parts.append(outcomeTitle)
            }
            parts.append(completionTitle(endedAt: record.endedAt, now: now))
        }
        return parts.joined(separator: " · ")
    }

    private static func taskTitle(_ record: LocalAIActivityRecord) -> String {
        if let productTask = record.productTask {
            return switch productTask {
            case .summarize: "Summarizing"
            case .organize: "Organizing"
            case .extract: "Extracting"
            }
        }
        return switch record.operation {
        case .generation: "Generation"
        case .inference: "Inference"
        case .embedding: "Embedding"
        case .training: "Training"
        case .fineTuning: "Fine-tuning"
        }
    }

    private static func routeTitle(_ route: LocalAIRoute) -> String {
        switch route {
        case .onDevice: "On device"
        case .onDeviceLoopback: "On-device loopback"
        }
    }

    private static func outcomeTitle(_ outcome: LocalAIOutcome) -> String? {
        switch outcome {
        case .success: nil
        case .cancelled: "Cancelled"
        case .failure: "Ended with a reported failure"
        }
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
