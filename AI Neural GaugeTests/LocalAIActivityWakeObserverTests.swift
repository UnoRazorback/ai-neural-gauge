import Foundation
import XCTest
@testable import AI_Neural_Gauge

final class LocalAIActivityWakeObserverTests: XCTestCase {
    func testForgedPayloadAndPayloadFreeDuplicateRequestOnlyOneBoundedRescan() {
        let center = TestLocalAIActivityNotificationCenter()
        let clock = TestLocalAIActivityWakeClock(now: Date(timeIntervalSince1970: 100))
        let observer = LocalAIActivityWakeObserver(
            center: center,
            name: Notification.Name("test.local-ai-activity.rescan"),
            now: clock.read
        )
        let rescans = LockedWakeCounter()

        observer.start { rescans.increment() }
        center.post(object: "forged-record", userInfo: ["activity": "forged"])
        center.post(object: nil, userInfo: nil)

        XCTAssertEqual(rescans.value, 1)
        XCTAssertEqual(center.registeredNames, [Notification.Name("test.local-ai-activity.rescan")])
    }

    func testWakeRescanRequiresAtLeastOneSecondBetweenCallbacks() {
        let center = TestLocalAIActivityNotificationCenter()
        let clock = TestLocalAIActivityWakeClock(now: Date(timeIntervalSince1970: 100))
        let observer = LocalAIActivityWakeObserver(
            center: center,
            name: Notification.Name("test.local-ai-activity.rescan"),
            now: clock.read
        )
        let rescans = LockedWakeCounter()
        observer.start { rescans.increment() }

        center.post()
        clock.now = Date(timeIntervalSince1970: 100.999)
        center.post()
        clock.now = Date(timeIntervalSince1970: 101)
        center.post()

        XCTAssertEqual(rescans.value, 2)
    }

    func testStopRemovesRegistrationAndRestartKeepsConfiguredName() {
        let center = TestLocalAIActivityNotificationCenter()
        let clock = TestLocalAIActivityWakeClock(now: Date(timeIntervalSince1970: 100))
        let name = Notification.Name("test.local-ai-activity.rescan")
        let observer = LocalAIActivityWakeObserver(center: center, name: name, now: clock.read)
        let rescans = LockedWakeCounter()
        observer.start { rescans.increment() }

        observer.stop()
        center.post()
        clock.now = Date(timeIntervalSince1970: 101)
        observer.start { rescans.increment() }
        center.post()

        XCTAssertEqual(rescans.value, 1)
        XCTAssertEqual(center.registeredNames, [name, name])
        XCTAssertEqual(center.removalCount, 1)
    }

    func testMissingNameNeverRegistersOrInvokesCallback() {
        let center = TestLocalAIActivityNotificationCenter()
        let observer = LocalAIActivityWakeObserver(center: center, name: nil)
        let rescans = LockedWakeCounter()

        observer.start { rescans.increment() }
        center.post(object: "forged", userInfo: ["activity": "forged"])

        XCTAssertEqual(rescans.value, 0)
        XCTAssertTrue(center.registeredNames.isEmpty)
        XCTAssertEqual(center.removalCount, 0)
    }

    func testDeinitRemovesRegistration() {
        let center = TestLocalAIActivityNotificationCenter()
        let rescans = LockedWakeCounter()
        var observer: LocalAIActivityWakeObserver? = LocalAIActivityWakeObserver(
            center: center,
            name: Notification.Name("test.local-ai-activity.rescan")
        )
        observer?.start { rescans.increment() }

        observer = nil
        center.post()

        XCTAssertEqual(rescans.value, 0)
        XCTAssertEqual(center.removalCount, 1)
    }
}

private final class TestLocalAIActivityNotificationCenter: LocalAIActivityNotificationCenter, @unchecked Sendable {
    private final class Token: NSObject {}

    private let lock = NSLock()
    private var registrations: [(token: Token, name: Notification.Name, handler: @Sendable (Notification) -> Void)] = []
    private var storedRegisteredNames: [Notification.Name] = []
    private var storedRemovalCount = 0

    var registeredNames: [Notification.Name] { lock.withLock { storedRegisteredNames } }
    var removalCount: Int { lock.withLock { storedRemovalCount } }

    func addObserver(
        forName name: Notification.Name,
        using handler: @escaping @Sendable (Notification) -> Void
    ) -> NSObjectProtocol {
        lock.withLock {
            let token = Token()
            registrations.append((token, name, handler))
            storedRegisteredNames.append(name)
            return token
        }
    }

    func removeObserver(_ token: NSObjectProtocol) {
        lock.withLock {
            registrations.removeAll { $0.token === token }
            storedRemovalCount += 1
        }
    }

    func post(object: Any? = nil, userInfo: [AnyHashable: Any]? = nil) {
        let handlers = lock.withLock { registrations.map(\.handler) }
        let notification = Notification(
            name: Notification.Name("attacker-controlled-name-is-not-read"),
            object: object,
            userInfo: userInfo
        )
        handlers.forEach { $0(notification) }
    }
}

private final class TestLocalAIActivityWakeClock: @unchecked Sendable {
    private let lock = NSLock()
    private var storedNow: Date

    init(now: Date) {
        storedNow = now
    }

    var now: Date {
        get { lock.withLock { storedNow } }
        set { lock.withLock { storedNow = newValue } }
    }

    func read() -> Date { now }
}

private final class LockedWakeCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0

    var value: Int { lock.withLock { count } }
    func increment() { lock.withLock { count += 1 } }
}
