import Darwin
import Foundation

/// Chip temperature through the private, read-only IOHIDEventSystemClient API.
/// Resolved at runtime with dlsym so a missing symbol only disables the reading.
public final class TemperatureReader {
    private typealias CreateClient = @convention(c) (CFAllocator?) -> Unmanaged<CFTypeRef>?
    private typealias SetMatching = @convention(c) (CFTypeRef, CFDictionary) -> Int32
    private typealias CopyServices = @convention(c) (CFTypeRef) -> Unmanaged<CFArray>?
    private typealias CopyProperty = @convention(c) (CFTypeRef, CFString) -> Unmanaged<CFTypeRef>?
    private typealias CopyEvent = @convention(c) (CFTypeRef, Int64, Int32, Int64) -> Unmanaged<CFTypeRef>?
    private typealias GetFloatValue = @convention(c) (CFTypeRef, Int32) -> Double

    private static let temperatureEvent: Int64 = 15
    private static let temperatureField = Int32(15 << 16)

    private var client: CFTypeRef?
    private var sensors: [CFTypeRef] = []
    private var copyEvent: CopyEvent?
    private var getFloatValue: GetFloatValue?

    public init() {
        guard let create: CreateClient = Self.symbol("IOHIDEventSystemClientCreate"),
              let setMatching: SetMatching = Self.symbol("IOHIDEventSystemClientSetMatching"),
              let copyServices: CopyServices = Self.symbol("IOHIDEventSystemClientCopyServices"),
              let copyProperty: CopyProperty = Self.symbol("IOHIDServiceClientCopyProperty"),
              let copyEvent: CopyEvent = Self.symbol("IOHIDServiceClientCopyEvent"),
              let getFloatValue: GetFloatValue = Self.symbol("IOHIDEventGetFloatValue"),
              let client = create(kCFAllocatorDefault)?.takeRetainedValue() else { return }

        _ = setMatching(client, ["PrimaryUsagePage": 0xff00, "PrimaryUsage": 5] as CFDictionary)
        let services = copyServices(client)?.takeRetainedValue() as? [CFTypeRef] ?? []
        let named = services.map { service -> (CFTypeRef, String) in
            (service, copyProperty(service, "Product" as CFString)?.takeRetainedValue() as? String ?? "")
        }
        let dies = named.filter { $0.1.hasPrefix("PMU tdie") }
        let fallback = named.filter { $0.1.contains("MTR Temp") }
        self.client = client
        self.sensors = (dies.isEmpty ? fallback : dies).map(\.0)
        self.copyEvent = copyEvent
        self.getFloatValue = getFloatValue
    }

    /// Average of the chip die sensors, or nil when none can be read.
    public func celsius() -> Double? {
        guard let copyEvent, let getFloatValue else { return nil }
        let readings = sensors.compactMap { sensor -> Double? in
            guard let event = copyEvent(sensor, Self.temperatureEvent, 0, 0)?.takeRetainedValue() else { return nil }
            let value = getFloatValue(event, Self.temperatureField)
            return (1...150).contains(value) ? value : nil
        }
        guard !readings.isEmpty else { return nil }
        return readings.reduce(0, +) / Double(readings.count)
    }

    private static func symbol<T>(_ name: String) -> T? {
        guard let pointer = dlsym(UnsafeMutableRawPointer(bitPattern: -2), name) else { return nil }
        return unsafeBitCast(pointer, to: T.self)
    }
}
