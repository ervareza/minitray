import Darwin
import Foundation

/// Memory in use, counted like Activity Monitor: app memory + wired + compressed.
public final class MemoryReader {
    private let host = mach_host_self()
    private let total = ProcessInfo.processInfo.physicalMemory

    public init() {}

    public func sample() -> MemorySample? {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        let internalPages = UInt64(stats.internal_page_count)
        let purgeable = UInt64(stats.purgeable_count)
        let appPages = internalPages > purgeable ? internalPages - purgeable : 0
        let pages = appPages + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)
        let used = pages * UInt64(vm_kernel_page_size)
        let pressure = sysctlInt("kern.memorystatus_vm_pressure_level").flatMap(MemoryPressure.init(rawValue:)) ?? .normal
        return MemorySample(usedBytes: min(used, total), totalBytes: total, pressure: pressure)
    }
}
