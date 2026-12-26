import Darwin
import Foundation

/// Memory in use, counted like Activity Monitor: app memory + wired + compressed.
public final class MemoryReader {
    private let host = mach_host_self()
    private let total = ProcessInfo.processInfo.physicalMemory
    private let pageSize: UInt64

    public init() {
        if vm_kernel_page_size > 0 {
            self.pageSize = UInt64(vm_kernel_page_size)
        } else {
            var size: vm_size_t = 0
            if host_page_size(mach_host_self(), &size) == KERN_SUCCESS, size > 0 {
                self.pageSize = UInt64(size)
            } else {
                self.pageSize = UInt64(vm_page_size)
            }
        }
    }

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
        let purgeablePages = UInt64(stats.purgeable_count)
        let appPages = internalPages > purgeablePages ? internalPages - purgeablePages : 0
        let wiredPages = UInt64(stats.wire_count)
        let compressedPages = UInt64(stats.compressor_page_count)
        let cachedPages = UInt64(stats.external_page_count) + purgeablePages

        let appBytes = appPages * pageSize
        let wiredBytes = wiredPages * pageSize
        let compressedBytes = compressedPages * pageSize
        let cachedBytes = cachedPages * pageSize
        let usedBytes = min(appBytes + wiredBytes + compressedBytes, total)
        let swapUsedBytes = Self.swapUsedBytes()
        let pressure = sysctlInt("kern.memorystatus_vm_pressure_level").flatMap(MemoryPressure.init(rawValue:)) ?? .normal

        return MemorySample(
            usedBytes: usedBytes,
            totalBytes: total,
            pressure: pressure,
            appBytes: appBytes,
            wiredBytes: wiredBytes,
            compressedBytes: compressedBytes,
            cachedBytes: cachedBytes,
            swapUsedBytes: swapUsedBytes
        )
    }

    private static func swapUsedBytes() -> UInt64 {
        var swap = xsw_usage()
        var size = MemoryLayout<xsw_usage>.size
        guard sysctlbyname("vm.swapusage", &swap, &size, nil, 0) == 0 else { return 0 }
        return swap.xsu_used
    }
}
