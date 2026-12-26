import Foundation
import IOKit
import IOKit.ps

/// Internal battery state. Returns nil on Macs without a battery.
public final class BatteryReader {
    public init() {}

    public func sample() -> BatterySample? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in sources {
            guard let description = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  description[kIOPSTypeKey] as? String == kIOPSInternalBatteryType else { continue }
            let current = description[kIOPSCurrentCapacityKey] as? Int ?? 0
            let maximum = description[kIOPSMaxCapacityKey] as? Int ?? 100
            let percent = maximum > 0 ? Int((Double(current) / Double(maximum) * 100).rounded()) : current
            let minutes = (description[kIOPSTimeToEmptyKey] as? Int).flatMap { $0 > 0 ? $0 : nil }
            let (health, cycles) = Self.health()
            return BatterySample(
                percent: min(max(percent, 0), 100),
                isCharging: description[kIOPSIsChargingKey] as? Bool ?? false,
                isPluggedIn: description[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue,
                minutesRemaining: minutes,
                healthPercent: health,
                cycleCount: cycles
            )
        }
        return nil
    }

    /// Maximum capacity relative to design capacity, and cycle count, from the battery's registry entry.
    private static func health() -> (Int?, Int?) {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return (nil, nil) }
        defer { IOObjectRelease(service) }
        func int(_ key: String) -> Int? {
            IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? Int
        }
        let batteryData = IORegistryEntryCreateCFProperty(service, "BatteryData" as CFString, kCFAllocatorDefault, 0)?
            .takeRetainedValue() as? [String: Any]
        func dataInt(_ key: String) -> Int? {
            (batteryData?[key] as? NSNumber)?.intValue
        }

        let maximum = int("AppleRawMaxCapacity") ?? dataInt("NominalChargeCapacity") ?? dataInt("FullChargeCapacity") ?? int("MaxCapacity")
        let design = int("DesignCapacity") ?? dataInt("DesignCapacity")
        var health: Int?
        if let maximum, let design, design > 0 {
            health = min(100, Int((Double(maximum) / Double(design) * 100).rounded()))
        }
        return (health, int("CycleCount"))
    }
}
