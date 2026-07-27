import Darwin
import Foundation

public struct CoreTick: Equatable, Sendable {
    public let user: UInt64
    public let system: UInt64
    public let idle: UInt64
    public let nice: UInt64
    public init(user: UInt64, system: UInt64, idle: UInt64, nice: UInt64) {
        self.user = user; self.system = system; self.idle = idle; self.nice = nice
    }
}

public struct CoreUsage: Equatable, Identifiable, Sendable {
    public let coreID: Int
    public let usagePercent: Double
    public var id: Int { coreID }
    public init(coreID: Int, usagePercent: Double) { self.coreID = coreID; self.usagePercent = usagePercent }
}

public enum CoreUsageCalculator {
    public static func calculate(previous: [CoreTick]?, current: [CoreTick]) -> [CoreUsage] {
        guard let previous else { return current.indices.map { CoreUsage(coreID: $0, usagePercent: 0) } }
        return current.enumerated().map { index, currentTick in
            guard previous.indices.contains(index) else { return CoreUsage(coreID: index, usagePercent: 0) }
            let old = previous[index]
            let busy = currentTick.user.saturatingSubtract(old.user) + currentTick.system.saturatingSubtract(old.system) + currentTick.nice.saturatingSubtract(old.nice)
            let total = busy + currentTick.idle.saturatingSubtract(old.idle)
            return CoreUsage(coreID: index, usagePercent: total == 0 ? 0 : Double(busy) / Double(total) * 100)
        }
    }
}

public actor CoreUsageSampler {
    private var previousTicks: [CoreTick]?
    private var latestUsage: [CoreUsage] = []
    private let tickReader: @Sendable () -> SampleResult<[CoreTick]>

    public init() {
        tickReader = Self.readTicks
    }

    public init(tickReader: @escaping @Sendable () -> SampleResult<[CoreTick]>) {
        self.tickReader = tickReader
    }

    public func sample() -> [CoreUsage] { sampleResult().value }

    public func sampleResult() -> SampleResult<[CoreUsage]> {
        let tickResult = tickReader()
        guard case let .success(current) = tickResult else {
            guard case let .failure(source, message, _) = tickResult else {
                fatalError("Unhandled core tick result")
            }
            return .failure(source: source, message: message, fallback: latestUsage)
        }
        let usage = CoreUsageCalculator.calculate(previous: previousTicks, current: current)
        previousTicks = current
        latestUsage = usage
        return .success(usage)
    }

    private static func readTicks() -> SampleResult<[CoreTick]> {
        var processorInfo: processor_info_array_t?
        var messageCount: mach_msg_type_number_t = 0
        var processorCount: natural_t = 0
        guard host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &processorCount, &processorInfo, &messageCount) == KERN_SUCCESS,
              let processorInfo else {
            return .failure(source: .coreUsage, message: "Core usage sampling is unavailable.", fallback: [])
        }
        defer { vm_deallocate(mach_task_self_, vm_address_t(bitPattern: processorInfo), vm_size_t(messageCount) * vm_size_t(MemoryLayout<integer_t>.stride)) }
        return .success((0..<Int(processorCount)).map { index in
            let base = index * Int(CPU_STATE_MAX)
            return CoreTick(user: UInt64(bitPattern: Int64(processorInfo[base + Int(CPU_STATE_USER)])), system: UInt64(bitPattern: Int64(processorInfo[base + Int(CPU_STATE_SYSTEM)])), idle: UInt64(bitPattern: Int64(processorInfo[base + Int(CPU_STATE_IDLE)])), nice: UInt64(bitPattern: Int64(processorInfo[base + Int(CPU_STATE_NICE)])))
        })
    }
}

private extension UInt64 { func saturatingSubtract(_ other: UInt64) -> UInt64 { self >= other ? self - other : 0 } }
