import Foundation

actor AIActivitySourceController {
    private let reader: (any AIActivityLedgerReading)?
    private var enabled: Bool

    init(reader: (any AIActivityLedgerReading)?, enabled: Bool) {
        self.reader = reader
        self.enabled = enabled
    }

    func sample(now: Date) async -> AIActivityLedgerSnapshot {
        guard let reader else { return .notConfigured }
        guard enabled else { return .disabled }
        return await reader.read(now: now)
    }

    func setEnabled(_ enabled: Bool) {
        self.enabled = enabled
    }
}
