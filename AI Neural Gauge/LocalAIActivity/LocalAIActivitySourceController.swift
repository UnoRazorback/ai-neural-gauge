import Foundation

public actor LocalAIActivitySourceController {
    private let reader: (any LocalAIActivityLedgerReading)?
    private var enabled: Bool

    init(reader: (any LocalAIActivityLedgerReading)?, enabled: Bool) {
        self.reader = reader
        self.enabled = enabled
    }

    func sample(now: Date) -> LocalAIActivityLedgerSnapshot {
        guard let reader else { return .notConfigured }
        guard enabled else { return .disabled }
        return reader.scan(now: now)
    }

    func setEnabled(_ enabled: Bool) {
        self.enabled = enabled
    }

    func clearRecent(now: Date) -> LocalAIActivityClearResult {
        guard let reader, enabled else {
            return .init(removedCount: 0, failedCount: 0)
        }
        return reader.clearRecent(now: now)
    }

    func isWakeObservationEnabled() -> Bool {
        reader != nil && enabled
    }
}
