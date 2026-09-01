import Combine
import Foundation

protocol AppSettingsStore: AnyObject {
    func object(forKey key: String) -> Any?
    func set(_ value: Any?, forKey key: String)
}

extension UserDefaults: AppSettingsStore {}

public enum MenuBarMetric: String, CaseIterable, Equatable, Sendable {
    case aiCPU
    case aiMemory

    var title: String {
        switch self {
        case .aiCPU: "AI CPU"
        case .aiMemory: "AI memory"
        }
    }
}

public enum MenuBarDisplayMode: String, CaseIterable, Equatable, Sendable {
    case minimal
    case compact
    case diagnostic

    var title: String {
        switch self {
        case .minimal: "Minimal"
        case .compact: "Compact"
        case .diagnostic: "Diagnostic"
        }
    }
}

@MainActor
final class AppSettings: ObservableObject {
    static let uiTestSettingsSuiteArgument = "--ui-test-settings-suite"
    static let uiTestSettingsSuitePrefix = "com.scottray.ai-neural-gauge.uitests."
    static let uiTestPhysicalMemoryBytes: Int64 = 16_000_000_000

    @Published var menuBarDisplayMode: MenuBarDisplayMode { didSet { persist(menuBarDisplayMode.rawValue, key: Keys.menuBarDisplayMode) } }
    @Published var menuBarMetric: MenuBarMetric { didSet { persist(menuBarMetric.rawValue, key: Keys.menuBarMetric) } }
    @Published var acRefreshSeconds: Int { didSet { persist(acRefreshSeconds, key: Keys.acRefreshSeconds) } }
    @Published var batteryRefreshSeconds: Int { didSet { persist(batteryRefreshSeconds, key: Keys.batteryRefreshSeconds) } }
    @Published var adaptOnBattery: Bool { didSet { persist(adaptOnBattery, key: Keys.adaptOnBattery) } }
    @Published var adaptForLowPowerMode: Bool { didSet { persist(adaptForLowPowerMode, key: Keys.adaptForLowPowerMode) } }
    @Published var notificationsEnabled: Bool { didSet { persist(notificationsEnabled, key: Keys.notificationsEnabled) } }
    @Published var localAIActivityEnabled: Bool { didSet { persist(localAIActivityEnabled, key: Keys.localAIActivityEnabled) } }
    @Published var aiCPUThresholdPercent: Double { didSet { persist(aiCPUThresholdPercent, key: Keys.aiCPUThresholdPercent) } }
    @Published var aiMemoryThresholdBytes: Int64 { didSet { persist(aiMemoryThresholdBytes, key: Keys.aiMemoryThresholdBytes) } }
    @Published var cpuSustainedSeconds: Int { didSet { persist(cpuSustainedSeconds, key: Keys.cpuSustainedSeconds) } }
    @Published var memorySustainedSeconds: Int { didSet { persist(memorySustainedSeconds, key: Keys.memorySustainedSeconds) } }
    @Published var notifySeriousThermal: Bool { didSet { persist(notifySeriousThermal, key: Keys.notifySeriousThermal) } }
    @Published var notifyCriticalMemoryPressure: Bool { didSet { persist(notifyCriticalMemoryPressure, key: Keys.notifyCriticalMemoryPressure) } }
    @Published var notificationCooldownSeconds: Int { didSet { persist(notificationCooldownSeconds, key: Keys.notificationCooldownSeconds) } }
    @Published private(set) var alertSuppressionExpirations: [GaugeAlertKind: Date]
    let physicalMemoryBytes: Int64

    var refreshSettings: RefreshSettings {
        RefreshSettings(
            acInterval: .seconds(acRefreshSeconds),
            batteryInterval: .seconds(batteryRefreshSeconds),
            adaptOnBattery: adaptOnBattery,
            adaptForLowPowerMode: adaptForLowPowerMode
        )
    }

    var alertThresholds: AlertThresholds {
        AlertThresholds(
            aiCPUPercent: aiCPUThresholdPercent,
            aiMemoryBytes: aiMemoryThresholdBytes,
            aiCPUSustainedSeconds: TimeInterval(cpuSustainedSeconds),
            aiMemorySustainedSeconds: TimeInterval(memorySustainedSeconds),
            notifySeriousThermal: notifySeriousThermal,
            notifyCriticalMemoryPressure: notifyCriticalMemoryPressure,
            cooldownSeconds: TimeInterval(notificationCooldownSeconds)
        )
    }

    private let store: any AppSettingsStore
    private let now: () -> Date

    init(
        store: (any AppSettingsStore)? = nil,
        now: @escaping () -> Date = Date.init
    ) {
        let store = store ?? Self.launchStore(
            arguments: ProcessInfo.processInfo.arguments,
            standardStore: UserDefaults.standard,
            suiteStore: { UserDefaults(suiteName: $0) }
        )
        self.store = store
        self.now = now
        physicalMemoryBytes = Self.physicalMemoryBytes(
            arguments: ProcessInfo.processInfo.arguments,
            productionValue: Int64(clamping: ProcessInfo.processInfo.physicalMemory)
        )
        menuBarDisplayMode = Self.menuBarDisplayMode(from: store.object(forKey: Keys.menuBarDisplayMode))
        menuBarMetric = Self.menuBarMetric(from: store.object(forKey: Keys.menuBarMetric))
        acRefreshSeconds = Self.interval(
            from: store.object(forKey: Keys.acRefreshSeconds),
            allowed: [5, 15, 30],
            defaultValue: 5
        )
        batteryRefreshSeconds = Self.interval(from: store.object(forKey: Keys.batteryRefreshSeconds), allowed: [5, 15, 30], defaultValue: 15)
        adaptOnBattery = Self.bool(from: store.object(forKey: Keys.adaptOnBattery), defaultValue: true)
        adaptForLowPowerMode = Self.bool(from: store.object(forKey: Keys.adaptForLowPowerMode), defaultValue: true)
        notificationsEnabled = Self.bool(from: store.object(forKey: Keys.notificationsEnabled), defaultValue: false)
        localAIActivityEnabled = Self.bool(
            from: store.object(forKey: Keys.localAIActivityEnabled),
            defaultValue: true
        )
        aiCPUThresholdPercent = Self.positiveDouble(from: store.object(forKey: Keys.aiCPUThresholdPercent), defaultValue: 80)
        aiMemoryThresholdBytes = Self.positiveInt64(from: store.object(forKey: Keys.aiMemoryThresholdBytes), defaultValue: 4_000_000_000)
        cpuSustainedSeconds = Self.positiveInt(from: store.object(forKey: Keys.cpuSustainedSeconds), defaultValue: 60)
        memorySustainedSeconds = Self.positiveInt(from: store.object(forKey: Keys.memorySustainedSeconds), defaultValue: 60)
        notifySeriousThermal = Self.bool(from: store.object(forKey: Keys.notifySeriousThermal), defaultValue: true)
        notifyCriticalMemoryPressure = Self.bool(from: store.object(forKey: Keys.notifyCriticalMemoryPressure), defaultValue: true)
        notificationCooldownSeconds = Self.positiveInt(from: store.object(forKey: Keys.notificationCooldownSeconds), defaultValue: 15 * 60)
        let loadedSuppressions = Self.alertSuppressions(from: store.object(forKey: Keys.alertSuppressionExpirations))
        let loadedAt = now()
        alertSuppressionExpirations = loadedSuppressions.values.filter { loadedAt < $0.value }
        if loadedSuppressions.discardedInvalidValue ||
            alertSuppressionExpirations.count != loadedSuppressions.values.count {
            persistAlertSuppressions()
        }
    }

    static func launchStore(
        arguments: [String],
        standardStore: any AppSettingsStore,
        suiteStore: (String) -> (any AppSettingsStore)?
    ) -> any AppSettingsStore {
        guard let suiteName = uiTestSettingsSuiteName(arguments: arguments),
              let store = suiteStore(suiteName)
        else {
            return standardStore
        }
        return store
    }

    static func physicalMemoryBytes(
        arguments: [String],
        productionValue: Int64
    ) -> Int64 {
        uiTestSettingsSuiteName(arguments: arguments) == nil
            ? productionValue
            : uiTestPhysicalMemoryBytes
    }

    private static func uiTestSettingsSuiteName(arguments: [String]) -> String? {
        guard let argumentIndex = arguments.firstIndex(of: uiTestSettingsSuiteArgument) else {
            return nil
        }
        let suiteIndex = arguments.index(after: argumentIndex)
        guard arguments.indices.contains(suiteIndex) else { return nil }
        let suiteName = arguments[suiteIndex]
        guard suiteName.hasPrefix(uiTestSettingsSuitePrefix),
              suiteName.count > uiTestSettingsSuitePrefix.count
        else {
            return nil
        }
        return suiteName
    }

    func muteAlert(_ kind: GaugeAlertKind, until expiration: Date) {
        let currentDate = now()
        removeExpiredSuppressions(at: currentDate)
        if currentDate < expiration {
            alertSuppressionExpirations[kind] = expiration
        } else {
            alertSuppressionExpirations.removeValue(forKey: kind)
        }
        persistAlertSuppressions()
    }

    func clearAlertSuppression(_ kind: GaugeAlertKind) {
        removeExpiredSuppressions(at: now())
        alertSuppressionExpirations.removeValue(forKey: kind)
        persistAlertSuppressions()
    }

    func isAlertSuppressed(_ kind: GaugeAlertKind, at now: Date) -> Bool {
        if removeExpiredSuppressions(at: now) {
            persistAlertSuppressions()
        }
        guard let expiration = alertSuppressionExpirations[kind] else { return false }
        return now < expiration
    }

    func activeAlertSuppressions(at now: Date) -> [(kind: GaugeAlertKind, expiration: Date)] {
        if removeExpiredSuppressions(at: now) {
            persistAlertSuppressions()
        }
        return alertSuppressionExpirations
            .map { (kind: $0.key, expiration: $0.value) }
            .sorted { $0.kind.rawValue < $1.kind.rawValue }
    }

    func apply(_ preset: AlertPreset, physicalMemoryBytes: Int64) {
        guard preset != .custom else { return }
        let values = AlertPresetCalculator.values(for: preset, physicalMemoryBytes: physicalMemoryBytes)

        aiCPUThresholdPercent = values.cpuPercent
        aiMemoryThresholdBytes = values.memoryBytes
        cpuSustainedSeconds = values.cpuSustainedSeconds
        memorySustainedSeconds = values.memorySustainedSeconds
        notifySeriousThermal = values.notifySeriousThermal
        notifyCriticalMemoryPressure = values.notifyCriticalMemoryPressure
        notificationCooldownSeconds = values.cooldownSeconds
    }

    private func persist(_ value: Any, key: String) {
        store.set(value, forKey: key)
    }

    @discardableResult
    private func removeExpiredSuppressions(at now: Date) -> Bool {
        let active = alertSuppressionExpirations.filter { now < $0.value }
        guard active.count != alertSuppressionExpirations.count else { return false }
        alertSuppressionExpirations = active
        return true
    }

    private func persistAlertSuppressions() {
        let stored = Dictionary(uniqueKeysWithValues: alertSuppressionExpirations.map {
            ($0.key.rawValue, $0.value.timeIntervalSince1970)
        })
        store.set(stored, forKey: Keys.alertSuppressionExpirations)
    }

    private static func menuBarMetric(from value: Any?) -> MenuBarMetric {
        guard let rawValue = value as? String else { return .aiMemory }
        guard rawValue != "state", let metric = MenuBarMetric(rawValue: rawValue) else { return .aiMemory }
        return metric
    }

    private static func menuBarDisplayMode(from value: Any?) -> MenuBarDisplayMode {
        guard let rawValue = value as? String, let mode = MenuBarDisplayMode(rawValue: rawValue) else { return .compact }
        return mode
    }

    private static func interval(from value: Any?, allowed: Set<Int>, defaultValue: Int) -> Int {
        guard let number = value as? NSNumber, allowed.contains(number.intValue) else { return defaultValue }
        return number.intValue
    }

    private static func bool(from value: Any?, defaultValue: Bool) -> Bool {
        value as? Bool ?? defaultValue
    }

    private static func positiveInt(from value: Any?, defaultValue: Int) -> Int {
        guard let number = value as? NSNumber, number.intValue > 0 else { return defaultValue }
        return number.intValue
    }

    private static func positiveInt64(from value: Any?, defaultValue: Int64) -> Int64 {
        guard let number = value as? NSNumber, number.int64Value > 0 else { return defaultValue }
        return number.int64Value
    }

    private static func positiveDouble(from value: Any?, defaultValue: Double) -> Double {
        guard let number = value as? NSNumber, number.doubleValue > 0 else { return defaultValue }
        return number.doubleValue
    }

    private static func alertSuppressions(
        from value: Any?
    ) -> (values: [GaugeAlertKind: Date], discardedInvalidValue: Bool) {
        guard let storedValues = value as? [String: Any] else {
            return ([:], value != nil)
        }

        var suppressions: [GaugeAlertKind: Date] = [:]
        var discardedInvalidValue = false
        for (rawKind, storedExpiration) in storedValues {
            guard let kind = GaugeAlertKind(rawValue: rawKind),
                  let seconds = (storedExpiration as? NSNumber)?.doubleValue,
                  seconds.isFinite
            else {
                discardedInvalidValue = true
                continue
            }
            suppressions[kind] = Date(timeIntervalSince1970: seconds)
        }
        return (suppressions, discardedInvalidValue)
    }

    private enum Keys {
        static let menuBarDisplayMode = "menuBarDisplayMode"
        static let menuBarMetric = "menuBarMetric"
        static let acRefreshSeconds = "acRefreshSeconds"
        static let batteryRefreshSeconds = "batteryRefreshSeconds"
        static let adaptOnBattery = "adaptOnBattery"
        static let adaptForLowPowerMode = "adaptForLowPowerMode"
        static let notificationsEnabled = "notificationsEnabled"
        static let localAIActivityEnabled = "localAIActivityEnabled"
        static let aiCPUThresholdPercent = "aiCPUThresholdPercent"
        static let aiMemoryThresholdBytes = "aiMemoryThresholdBytes"
        static let cpuSustainedSeconds = "cpuSustainedSeconds"
        static let memorySustainedSeconds = "memorySustainedSeconds"
        static let notifySeriousThermal = "notifySeriousThermal"
        static let notifyCriticalMemoryPressure = "notifyCriticalMemoryPressure"
        static let notificationCooldownSeconds = "notificationCooldownSeconds"
        static let alertSuppressionExpirations = "alertSuppressionExpirations"
    }
}
