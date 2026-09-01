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
    private let callbackQueue = DispatchQueue(label: "com.rayconsulting.ai-neural-gauge.local-ai-activity-wake")
    private let callbackQueueKey = DispatchSpecificKey<Bool>()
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
        callbackQueue.setSpecific(key: callbackQueueKey, value: true)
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
        waitForPriorCallbacks()
    }

    private func receiveWake(generation expectedGeneration: UInt) {
        executeOnCallbackQueue {
            let callback = self.lock.withLock { () -> (@Sendable () -> Void)? in
                guard self.generation == expectedGeneration, let onWake = self.onWake else { return nil }
                let receivedAt = self.now()
                if let lastWakeAt = self.lastWakeAt,
                   receivedAt.timeIntervalSince(lastWakeAt) < 1 {
                    return nil
                }
                self.lastWakeAt = receivedAt
                return onWake
            }
            callback?()
        }
    }

    private func executeOnCallbackQueue(_ operation: @escaping @Sendable () -> Void) {
        if DispatchQueue.getSpecific(key: callbackQueueKey) == true {
            operation()
        } else {
            callbackQueue.sync(execute: operation)
        }
    }

    private func waitForPriorCallbacks() {
        executeOnCallbackQueue {}
    }

    deinit {
        stop()
    }
}
