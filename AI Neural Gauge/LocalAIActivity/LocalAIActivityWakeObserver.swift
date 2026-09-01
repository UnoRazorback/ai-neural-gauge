import Foundation

protocol LocalAIActivityNotificationCenter: AnyObject {
    func addObserver(
        forName name: Notification.Name,
        using handler: @escaping @Sendable (Notification) -> Void
    ) -> NSObjectProtocol
    func removeObserver(_ token: NSObjectProtocol)
}

final class DistributedLocalAIActivityNotificationCenter: LocalAIActivityNotificationCenter, @unchecked Sendable {
    private let center: DistributedNotificationCenter

    init(center: DistributedNotificationCenter = .default()) {
        self.center = center
    }

    func addObserver(
        forName name: Notification.Name,
        using handler: @escaping @Sendable (Notification) -> Void
    ) -> NSObjectProtocol {
        center.addObserver(
            forName: name,
            object: nil,
            queue: nil,
            using: handler
        )
    }

    func removeObserver(_ token: NSObjectProtocol) {
        center.removeObserver(token)
    }
}

protocol LocalAIActivityWakeObserving: AnyObject, Sendable {
    func start(onWake: @escaping @Sendable () -> Void)
    func stop()
}

final class LocalAIActivityWakeObserver: LocalAIActivityWakeObserving, @unchecked Sendable {
    private let center: any LocalAIActivityNotificationCenter
    private let name: Notification.Name?
    private let now: @Sendable () -> Date
    private let lock = NSLock()
    private var token: NSObjectProtocol?
    private var onWake: (@Sendable () -> Void)?
    private var generation: UInt = 0
    private var lastWakeAt: Date?

    init(
        center: any LocalAIActivityNotificationCenter,
        name: Notification.Name?,
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.center = center
        self.name = name
        self.now = now
    }

    func start(onWake: @escaping @Sendable () -> Void) {
        stop()
        guard let name else { return }
        let currentGeneration = lock.withLock { () -> UInt in
            generation &+= 1
            self.onWake = onWake
            return generation
        }
        let newToken = center.addObserver(forName: name) { [weak self] _ in
            self?.receiveWake(generation: currentGeneration)
        }
        let shouldRemove = lock.withLock { () -> Bool in
            guard generation == currentGeneration, self.onWake != nil else { return true }
            token = newToken
            return false
        }
        if shouldRemove {
            center.removeObserver(newToken)
        }
    }

    func stop() {
        let tokenToRemove = lock.withLock { () -> NSObjectProtocol? in
            generation &+= 1
            onWake = nil
            defer { token = nil }
            return token
        }
        if let tokenToRemove {
            center.removeObserver(tokenToRemove)
        }
    }

    private func receiveWake(generation expectedGeneration: UInt) {
        let callback = lock.withLock { () -> (@Sendable () -> Void)? in
            guard generation == expectedGeneration, let onWake else { return nil }
            let receivedAt = now()
            if let lastWakeAt,
               receivedAt.timeIntervalSince(lastWakeAt) < 1 {
                return nil
            }
            lastWakeAt = receivedAt
            return onWake
        }
        callback?()
    }

    deinit {
        stop()
    }
}
