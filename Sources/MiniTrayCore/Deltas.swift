import Foundation

/// Turns a monotonically increasing byte counter into a per-second rate.
/// A counter that goes backwards (interface reset, sleep) yields 0 and becomes the new baseline.
public struct CounterDelta: Sendable {
    private var previous: (value: UInt64, time: TimeInterval)?

    public init() {}

    public mutating func rate(current: UInt64, at time: TimeInterval) -> Double? {
        defer { previous = (current, time) }
        guard let previous else { return nil }
        let elapsed = time - previous.time
        guard current >= previous.value, elapsed > 0 else { return 0 }
        return Double(current - previous.value) / elapsed
    }

    public mutating func reset() {
        previous = nil
    }
}

public struct CPUTicks: Equatable, Sendable {
    public var user: UInt64
    public var system: UInt64
    public var idle: UInt64
    public var nice: UInt64

    public init(user: UInt64, system: UInt64, idle: UInt64, nice: UInt64) {
        self.user = user
        self.system = system
        self.idle = idle
        self.nice = nice
    }
}

public enum CPUUsage {
    /// Busy fraction (0…1) between two tick readings; 0 if any counter went backwards.
    public static func usage(previous: CPUTicks, current: CPUTicks) -> Double {
        guard current.user >= previous.user, current.system >= previous.system,
              current.idle >= previous.idle, current.nice >= previous.nice else { return 0 }
        let busy = (current.user - previous.user) + (current.system - previous.system) + (current.nice - previous.nice)
        let total = busy + (current.idle - previous.idle)
        guard total > 0 else { return 0 }
        return min(max(Double(busy) / Double(total), 0), 1)
    }
}

/// Bytes counted for the current local day; resets when the day changes.
public struct DailyTotal: Codable, Equatable, Sendable {
    public private(set) var day: String
    public private(set) var bytes: UInt64

    public init(day: String = "", bytes: UInt64 = 0) {
        self.day = day
        self.bytes = bytes
    }

    public mutating func add(_ bytes: UInt64, now: Date, calendar: Calendar) {
        let parts = calendar.dateComponents([.year, .month, .day], from: now)
        let today = String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
        if today != day {
            day = today
            self.bytes = 0
        }
        self.bytes &+= bytes
    }
}

public struct RingBuffer<Element> {
    private let capacity: Int
    public private(set) var elements: [Element] = []

    public init(capacity: Int) {
        self.capacity = max(capacity, 1)
    }

    public mutating func append(_ element: Element) {
        elements.append(element)
        if elements.count > capacity {
            elements.removeFirst(elements.count - capacity)
        }
    }
}

extension RingBuffer: Sendable where Element: Sendable {}

/// Reuses an expensive reading until `interval` has passed (or the clock went backwards).
public struct Throttled<Value> {
    private let interval: TimeInterval
    private var cached: (value: Value, time: TimeInterval)?

    public init(every interval: TimeInterval) {
        self.interval = interval
    }

    public mutating func value(at time: TimeInterval, compute: () -> Value) -> Value {
        if let cached, time >= cached.time, time - cached.time < interval {
            return cached.value
        }
        let value = compute()
        cached = (value, time)
        return value
    }
}
