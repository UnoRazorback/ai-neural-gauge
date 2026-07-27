import Darwin
import Foundation
import IOKit.ps

public actor SystemHealthSampler {
    private var previousCPUTicks: [CPUTicks]?

    public init() {}

    public func sample(now: Date = .now) -> SystemHealthSnapshot {
        let memory = Self.memorySample()
        let cpu = Self.cpuTicks()
        let cpuUsage = cpu.flatMap { current -> (Double?, [Double]?) in
            defer { previousCPUTicks = current }
            guard let previousCPUTicks else { return (nil, nil) }
            return Self.cpuUsage(current: current, previous: previousCPUTicks)
        }

        if let cpu, previousCPUTicks == nil {
            previousCPUTicks = cpu
        }

        let power = Self.powerSample()
        return SystemHealthSnapshot(
            timestamp: now,
            systemCPUPercent: cpuUsage?.0,
            perCoreCPUPercent: cpuUsage?.1,
            availableMemoryBytes: memory.availableBytes,
            memoryPressure: memory.pressure,
            swapUsedBytes: Self.swapUsedBytes(),
            thermalState: Self.thermalState(from: ProcessInfo.processInfo.thermalState),
            powerSource: power.source,
            isLowPowerModeEnabled: ProcessInfo.processInfo.isLowPowerModeEnabled,
            batteryChargePercent: power.chargePercent
        )
    }

    public static func memoryPressureLevel(
        availableMemoryBytes: Int64,
        totalMemoryBytes: Int64
    ) -> MemoryPressureLevel {
        guard totalMemoryBytes > 0, availableMemoryBytes >= 0 else { return .unavailable }

        let availableRatio = Double(availableMemoryBytes) / Double(totalMemoryBytes)
        if availableRatio < 0.05 { return .critical }
        if availableRatio < 0.10 { return .warning }
        return .normal
    }

    public static func thermalState(from state: ProcessInfo.ThermalState) -> ThermalState {
        switch state {
        case .nominal: .nominal
        case .fair: .fair
        case .serious: .serious
        case .critical: .critical
        @unknown default: .unavailable
        }
    }

    private static func memorySample() -> (availableBytes: Int64?, pressure: MemoryPressureLevel) {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        var pageSize: vm_size_t = 0
        guard host_page_size(mach_host_self(), &pageSize) == KERN_SUCCESS else {
            return (nil, .unavailable)
        }
        let result = withUnsafeMutablePointer(to: &stats) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }

        guard result == KERN_SUCCESS else { return (nil, .unavailable) }

        let availablePages = Int64(stats.free_count) + Int64(stats.inactive_count) + Int64(stats.speculative_count)
        let availableBytes = availablePages.multipliedReportingOverflow(by: Int64(pageSize))
        guard !availableBytes.overflow else { return (nil, .unavailable) }

        let totalBytes = Int64(clamping: ProcessInfo.processInfo.physicalMemory)
        return (
            availableBytes.partialValue,
            memoryPressureLevel(availableMemoryBytes: availableBytes.partialValue, totalMemoryBytes: totalBytes)
        )
    }

    private static func swapUsedBytes() -> Int64? {
        var usage = xsw_usage()
        var size = MemoryLayout<xsw_usage>.size
        let result = sysctlbyname("vm.swapusage", &usage, &size, nil, 0)
        guard result == 0 else { return nil }
        return Int64(clamping: usage.xsu_used)
    }

    private static func powerSample() -> (source: PowerSource, chargePercent: Int?) {
        guard let powerSourceInfo = IOPSCopyPowerSourcesInfo() else {
            return (.unknown, nil)
        }
        let info = powerSourceInfo.takeRetainedValue()
        guard let powerSourceList = IOPSCopyPowerSourcesList(info) else {
            return (.unknown, nil)
        }
        let sourceList = powerSourceList.takeRetainedValue() as [CFTypeRef]

        return powerSample(powerSourceInfo: info, sourceList: sourceList)
    }

    static func powerSample(
        powerSourceInfo: CFTypeRef?,
        sourceList: [CFTypeRef]?
    ) -> (source: PowerSource, chargePercent: Int?) {
        guard let powerSourceInfo, let sourceList else {
            return (.unknown, nil)
        }

        for source in sourceList {
            guard let description = IOPSGetPowerSourceDescription(powerSourceInfo, source).takeUnretainedValue() as? [String: Any],
                  let state = description[kIOPSPowerSourceStateKey] as? String else {
                continue
            }

            let chargePercent = (description[kIOPSCurrentCapacityKey] as? NSNumber)?.intValue
            if state == kIOPSACPowerValue {
                return (.ac, chargePercent)
            }
            if state == kIOPSBatteryPowerValue {
                return (.battery, chargePercent)
            }
        }

        return (.unknown, nil)
    }

    private static func cpuTicks() -> [CPUTicks]? {
        var processorInfo: processor_info_array_t?
        var processorCount: natural_t = 0
        var infoCount: mach_msg_type_number_t = 0
        let result = host_processor_info(
            mach_host_self(),
            PROCESSOR_CPU_LOAD_INFO,
            &processorCount,
            &processorInfo,
            &infoCount
        )

        guard result == KERN_SUCCESS, let processorInfo else { return nil }
        defer {
            vm_deallocate(
                mach_task_self_,
                vm_address_t(UInt(bitPattern: processorInfo)),
                vm_size_t(infoCount) * vm_size_t(MemoryLayout<integer_t>.stride)
            )
        }

        let statesPerCPU = Int(CPU_STATE_MAX)
        return (0..<Int(processorCount)).map { index in
            let offset = index * statesPerCPU
            return CPUTicks(
                user: UInt64(processorInfo[offset + Int(CPU_STATE_USER)]),
                system: UInt64(processorInfo[offset + Int(CPU_STATE_SYSTEM)]),
                idle: UInt64(processorInfo[offset + Int(CPU_STATE_IDLE)]),
                nice: UInt64(processorInfo[offset + Int(CPU_STATE_NICE)])
            )
        }
    }

    private static func cpuUsage(
        current: [CPUTicks],
        previous: [CPUTicks]
    ) -> (Double?, [Double]?) {
        guard current.count == previous.count else { return (nil, nil) }

        let coreUsage = zip(current, previous).map { current, previous in
            let total = current.total - previous.total
            guard total > 0 else { return 0.0 }
            let active = current.active - previous.active
            return Double(active) / Double(total) * 100
        }
        guard !coreUsage.isEmpty else { return (nil, nil) }
        return (coreUsage.reduce(0, +) / Double(coreUsage.count), coreUsage)
    }
}

private struct CPUTicks: Sendable {
    let user: UInt64
    let system: UInt64
    let idle: UInt64
    let nice: UInt64

    var active: UInt64 { user + system + nice }
    var total: UInt64 { active + idle }
}
