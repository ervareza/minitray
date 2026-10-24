import Foundation
import IOKit

/// Free space of the startup volume (same number Finder shows) and total read/write throughput.
public final class DiskReader {
    private var read = CounterDelta()
    private var write = CounterDelta()

    public init() {}

    public func sample(at time: TimeInterval) -> DiskSample? {
        let keys: Set<URLResourceKey> = [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey]
        guard let values = try? URL(fileURLWithPath: "/").resourceValues(forKeys: keys),
              let free = values.volumeAvailableCapacityForImportantUsage,
              let total = values.volumeTotalCapacity else { return nil }
        let io = Self.ioBytes()
        let readRate = io.flatMap { read.rate(current: $0.read, at: time) } ?? 0
        let writeRate = io.flatMap { write.rate(current: $0.written, at: time) } ?? 0
        return DiskSample(freeBytes: UInt64(max(free, 0)), totalBytes: UInt64(max(total, 0)),
                          readBytesPerSecond: readRate, writeBytesPerSecond: writeRate)
    }

    private static func ioBytes() -> (read: UInt64, written: UInt64)? {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOBlockStorageDriver"), &iterator) == KERN_SUCCESS else {
            return nil
        }
        defer { IOObjectRelease(iterator) }
        var read: UInt64 = 0
        var written: UInt64 = 0
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            guard let stats = IORegistryEntryCreateCFProperty(service, "Statistics" as CFString, kCFAllocatorDefault, 0)?
                .takeRetainedValue() as? [String: Any] else { continue }
            read &+= (stats["Bytes (Read)"] as? NSNumber)?.uint64Value ?? 0
            written &+= (stats["Bytes (Write)"] as? NSNumber)?.uint64Value ?? 0
        }
        return (read, written)
    }
}
