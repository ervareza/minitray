import Foundation

public struct NetworkSample: Equatable, Sendable {
    public var interfaceName: String?
    public var displayName: String?
    public var downBytesPerSecond: Double
    public var upBytesPerSecond: Double
    public var todayBytes: UInt64

    public init(interfaceName: String?, displayName: String?, downBytesPerSecond: Double, upBytesPerSecond: Double, todayBytes: UInt64) {
        self.interfaceName = interfaceName
        self.displayName = displayName
        self.downBytesPerSecond = downBytesPerSecond
        self.upBytesPerSecond = upBytesPerSecond
        self.todayBytes = todayBytes
    }
}

public struct CPUSample: Equatable, Sendable {
    /// 0…1
    public var usage: Double
    public var perCore: [Double]
    public var performanceCores: Int
    public var efficiencyCores: Int

    public init(usage: Double, perCore: [Double], performanceCores: Int, efficiencyCores: Int) {
        self.usage = usage
        self.perCore = perCore
        self.performanceCores = performanceCores
        self.efficiencyCores = efficiencyCores
    }
}

public enum MemoryPressure: Int, Equatable, Sendable {
    case normal = 1, warning = 2, critical = 4
}

public struct MemorySample: Equatable, Sendable {
    public var usedBytes: UInt64
    public var totalBytes: UInt64
    public var pressure: MemoryPressure
    public var appBytes: UInt64
    public var wiredBytes: UInt64
    public var compressedBytes: UInt64
    public var cachedBytes: UInt64
    public var swapUsedBytes: UInt64

    public init(usedBytes: UInt64, totalBytes: UInt64, pressure: MemoryPressure,
                appBytes: UInt64 = 0, wiredBytes: UInt64 = 0, compressedBytes: UInt64 = 0,
                cachedBytes: UInt64 = 0, swapUsedBytes: UInt64 = 0) {
        self.usedBytes = usedBytes
        self.totalBytes = totalBytes
        self.pressure = pressure
        self.appBytes = appBytes
        self.wiredBytes = wiredBytes
        self.compressedBytes = compressedBytes
        self.cachedBytes = cachedBytes
        self.swapUsedBytes = swapUsedBytes
    }
}

public struct DiskSample: Equatable, Sendable {
    public var freeBytes: UInt64
    public var totalBytes: UInt64
    public var readBytesPerSecond: Double
    public var writeBytesPerSecond: Double

    public init(freeBytes: UInt64, totalBytes: UInt64, readBytesPerSecond: Double, writeBytesPerSecond: Double) {
        self.freeBytes = freeBytes
        self.totalBytes = totalBytes
        self.readBytesPerSecond = readBytesPerSecond
        self.writeBytesPerSecond = writeBytesPerSecond
    }
}

public struct BatterySample: Equatable, Sendable {
    public var percent: Int
    public var isCharging: Bool
    public var isPluggedIn: Bool
    public var minutesRemaining: Int?
    public var healthPercent: Int?
    public var cycleCount: Int?

    public init(percent: Int, isCharging: Bool, isPluggedIn: Bool, minutesRemaining: Int?, healthPercent: Int?, cycleCount: Int?) {
        self.percent = percent
        self.isCharging = isCharging
        self.isPluggedIn = isPluggedIn
        self.minutesRemaining = minutesRemaining
        self.healthPercent = healthPercent
        self.cycleCount = cycleCount
    }
}

public struct AppUsage: Equatable, Sendable {
    public var name: String
    public var cpuPercent: Double
    public var memoryBytes: UInt64

    public init(name: String, cpuPercent: Double, memoryBytes: UInt64) {
        self.name = name
        self.cpuPercent = cpuPercent
        self.memoryBytes = memoryBytes
    }
}

public struct MetricsSnapshot: Equatable, Sendable {
    public var network: NetworkSample?
    public var cpu: CPUSample?
    public var memory: MemorySample?
    public var disk: DiskSample?
    public var battery: BatterySample?
    public var temperatureCelsius: Double?
    public var topApps: [AppUsage]
    public var cpuHistory: [Double]
    public var downHistory: [Double]
    public var upHistory: [Double]

    public init(network: NetworkSample? = nil, cpu: CPUSample? = nil, memory: MemorySample? = nil, disk: DiskSample? = nil,
                battery: BatterySample? = nil, temperatureCelsius: Double? = nil, topApps: [AppUsage] = [],
                cpuHistory: [Double] = [], downHistory: [Double] = [], upHistory: [Double] = []) {
        self.network = network
        self.cpu = cpu
        self.memory = memory
        self.disk = disk
        self.battery = battery
        self.temperatureCelsius = temperatureCelsius
        self.topApps = topApps
        self.cpuHistory = cpuHistory
        self.downHistory = downHistory
        self.upHistory = upHistory
    }

    public static let empty = MetricsSnapshot()
}
