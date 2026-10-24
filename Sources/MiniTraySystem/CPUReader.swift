import Darwin

/// CPU load from Mach tick counters. The first call only records a baseline and returns nil.
public final class CPUReader {
    private let host = mach_host_self()
    private let performanceCores = sysctlInt("hw.perflevel0.physicalcpu") ?? 0
    private let efficiencyCores = sysctlInt("hw.perflevel1.physicalcpu") ?? 0
    private var previous: [CPUTicks]?

    public init() {}

    public func sample() -> CPUSample? {
        guard let current = readTicks() else { return nil }
        defer { previous = current }
        guard let previous, previous.count == current.count else { return nil }
        let perCore = zip(previous, current).map { CPUUsage.usage(previous: $0, current: $1) }
        let usage = CPUUsage.usage(previous: Self.sum(previous), current: Self.sum(current))
        return CPUSample(usage: usage, perCore: perCore, performanceCores: performanceCores, efficiencyCores: efficiencyCores)
    }

    private func readTicks() -> [CPUTicks]? {
        var cpuCount: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        guard host_processor_info(host, PROCESSOR_CPU_LOAD_INFO, &cpuCount, &info, &infoCount) == KERN_SUCCESS,
              let info else { return nil }
        defer {
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info),
                          vm_size_t(Int(infoCount) * MemoryLayout<integer_t>.stride))
        }
        return (0..<Int(cpuCount)).map { cpu in
            let base = cpu * Int(CPU_STATE_MAX)
            func ticks(_ state: Int32) -> UInt64 { UInt64(UInt32(bitPattern: info[base + Int(state)])) }
            return CPUTicks(user: ticks(CPU_STATE_USER), system: ticks(CPU_STATE_SYSTEM),
                            idle: ticks(CPU_STATE_IDLE), nice: ticks(CPU_STATE_NICE))
        }
    }

    private static func sum(_ ticks: [CPUTicks]) -> CPUTicks {
        ticks.reduce(CPUTicks(user: 0, system: 0, idle: 0, nice: 0)) {
            CPUTicks(user: $0.user + $1.user, system: $0.system + $1.system, idle: $0.idle + $1.idle, nice: $0.nice + $1.nice)
        }
    }
}
