import Foundation

public protocol MetricsSource: AnyObject {
    /// Reads only what is asked for. History fields are left empty; the `Sampler` fills them.
    func read(metrics: Set<Metric>, includeTopApps: Bool, at time: TimeInterval) -> MetricsSnapshot
}

/// The real readers, plus today's network total persisted across launches.
/// The network counter is read on every tick (≈0.2 ms) so today's total stays right even when
/// network is not on screen; slow readings (temperature) are refreshed less often.
public final class SystemMetricsSource: MetricsSource {
    static let dailyTotalKey = "network.dailyTotal"
    private static let saveInterval: TimeInterval = 60
    private static let topAppCount = 5
    private static let temperatureInterval: TimeInterval = 10

    private let cpu = CPUReader()
    private let memory = MemoryReader()
    private let network: NetworkReading
    private let disk = DiskReader()
    private let battery = BatteryReader()
    private lazy var temperature = TemperatureReader()
    private var temperatureValue = Throttled<Double?>(every: temperatureInterval)
    private let processes = ProcessReader()

    private let defaults: UserDefaults
    private let calendar: Calendar
    private var dailyTotal: DailyTotal
    private var lastSave: TimeInterval?

    public init(defaults: UserDefaults = .standard, calendar: Calendar = .current, network: NetworkReading = NetworkReader()) {
        self.network = network
        self.defaults = defaults
        self.calendar = calendar
        dailyTotal = defaults.data(forKey: Self.dailyTotalKey)
            .flatMap { try? JSONDecoder().decode(DailyTotal.self, from: $0) } ?? DailyTotal()
    }

    deinit {
        saveDailyTotal()
    }

    public func read(metrics: Set<Metric>, includeTopApps: Bool, at time: TimeInterval) -> MetricsSnapshot {
        var snapshot = MetricsSnapshot.empty
        if metrics.contains(.cpu) { snapshot.cpu = cpu.sample() }
        if metrics.contains(.memory) { snapshot.memory = memory.sample() }
        if let reading = network.sample(at: time) {
            dailyTotal.add(reading.deltaBytes, now: Date(), calendar: calendar)
            if metrics.contains(.network) {
                var sample = reading.sample
                sample.todayBytes = dailyTotal.bytes
                snapshot.network = sample
            }
            if lastSave.map({ time - $0 >= Self.saveInterval }) ?? true {
                saveDailyTotal()
                lastSave = time
            }
        }
        if metrics.contains(.disk) { snapshot.disk = disk.sample(at: time) }
        if metrics.contains(.battery) { snapshot.battery = battery.sample() }
        if metrics.contains(.temperature) {
            snapshot.temperatureCelsius = temperatureValue.value(at: time) { temperature.celsius() }
        }
        if includeTopApps { snapshot.topApps = processes.topApps(limit: Self.topAppCount) }
        return snapshot
    }

    private func saveDailyTotal() {
        if let data = try? JSONEncoder().encode(dailyTotal) {
            defaults.set(data, forKey: Self.dailyTotalKey)
        }
    }
}
