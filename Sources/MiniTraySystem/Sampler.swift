import Foundation

/// Drives a `MetricsSource` from one timer, reading only what is currently on screen.
public final class Sampler {
    public static let historyCapacity = 60

    public var onSnapshot: ((MetricsSnapshot) -> Void)?

    private let source: MetricsSource
    private let queue: DispatchQueue
    private let clock: () -> TimeInterval
    private var timer: DispatchSourceTimer?

    // Guarded by `lock`: written from the main thread, read on `queue`.
    private let lock = NSLock()
    private var metrics: Set<Metric> = []
    private var includeTopApps = false
    private var cpuHistory = RingBuffer<Double>(capacity: historyCapacity)
    private var downHistory = RingBuffer<Double>(capacity: historyCapacity)
    private var upHistory = RingBuffer<Double>(capacity: historyCapacity)

    public init(source: MetricsSource,
                queue: DispatchQueue = DispatchQueue(label: "minitray.sampler", qos: .utility),
                clock: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }) {
        self.source = source
        self.queue = queue
        self.clock = clock
    }

    deinit {
        timer?.cancel()
    }

    /// (Re)starts the timer; the first sample is taken immediately.
    public func start(interval: SampleInterval) {
        stop()
        let seconds = interval.rawValue
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now(), repeating: .seconds(seconds), leeway: .milliseconds(seconds * 100))
        timer.setEventHandler { [weak self] in self?.tick() }
        timer.resume()
        self.timer = timer
    }

    public func stop() {
        timer?.cancel()
        timer = nil
    }

    public func setDemand(trayMetrics: Set<Metric>, panelOpen: Bool, settingsOpen: Bool = false) {
        lock.lock()
        let previousMetrics = metrics
        let nextMetrics = (panelOpen || settingsOpen) ? Set(Metric.allCases) : trayMetrics
        metrics = nextMetrics
        includeTopApps = panelOpen
        let needsImmediateTick = panelOpen || !nextMetrics.isSubset(of: previousMetrics)
        lock.unlock()
        if needsImmediateTick, timer != nil {
            queue.async { [weak self] in self?.tick() }
        }
    }

    @discardableResult
    public func tick() -> MetricsSnapshot {
        lock.lock()
        let wanted = metrics
        let topApps = includeTopApps
        lock.unlock()

        var snapshot = source.read(metrics: wanted, includeTopApps: topApps, at: clock())

        lock.lock()
        if let cpu = snapshot.cpu { cpuHistory.append(cpu.usage) }
        if let network = snapshot.network {
            downHistory.append(network.downBytesPerSecond)
            upHistory.append(network.upBytesPerSecond)
        }
        snapshot.cpuHistory = cpuHistory.elements
        snapshot.downHistory = downHistory.elements
        snapshot.upHistory = upHistory.elements
        lock.unlock()

        if let onSnapshot {
            let delivered = snapshot
            DispatchQueue.main.async { onSnapshot(delivered) }
        }
        return snapshot
    }
}
