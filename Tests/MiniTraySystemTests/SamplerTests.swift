import Foundation
import Testing
@testable import MiniTraySystem

private final class FakeSource: MetricsSource {
    struct Call { var metrics: Set<Metric>; var includeTopApps: Bool }
    private let lock = NSLock()
    private var recorded: [Call] = []

    var calls: [Call] {
        lock.lock(); defer { lock.unlock() }
        return recorded
    }

    func read(metrics: Set<Metric>, includeTopApps: Bool, at time: TimeInterval) -> MetricsSnapshot {
        lock.lock()
        recorded.append(Call(metrics: metrics, includeTopApps: includeTopApps))
        lock.unlock()
        var s = MetricsSnapshot.empty
        if metrics.contains(.cpu) { s.cpu = CPUSample(usage: 0.5, perCore: [], performanceCores: 0, efficiencyCores: 0) }
        if metrics.contains(.network) {
            s.network = NetworkSample(interfaceName: "en0", displayName: "Wi-Fi", downBytesPerSecond: 100, upBytesPerSecond: 10, todayBytes: 0)
        }
        return s
    }
}

@Test func closedPanelReadsOnlyTrayMetrics() {
    let fake = FakeSource()
    let s = Sampler(source: fake, clock: { 0 })
    s.setDemand(trayMetrics: [.cpu], panelOpen: false)
    s.tick()
    #expect(fake.calls.last?.metrics == [.cpu])
    #expect(fake.calls.last?.includeTopApps == false)
}

@Test func openPanelReadsEverything() {
    let fake = FakeSource()
    let s = Sampler(source: fake, clock: { 0 })
    s.setDemand(trayMetrics: [.cpu], panelOpen: true)
    s.tick()
    #expect(fake.calls.last?.metrics == Set(Metric.allCases))
    #expect(fake.calls.last?.includeTopApps == true)
}

@Test func openSettingsReadsAllMetricsWithoutTopApps() {
    let fake = FakeSource()
    let s = Sampler(source: fake, clock: { 0 })
    s.setDemand(trayMetrics: [.cpu], panelOpen: false, settingsOpen: true)
    s.tick()
    #expect(fake.calls.last?.metrics == Set(Metric.allCases))
    #expect(fake.calls.last?.includeTopApps == false)
}

@Test func historyIsCapped() {
    let fake = FakeSource()
    let s = Sampler(source: fake, clock: { 0 })
    s.setDemand(trayMetrics: [.cpu, .network], panelOpen: false)
    var last = MetricsSnapshot.empty
    for _ in 0..<61 { last = s.tick() }
    #expect(last.cpuHistory.count == Sampler.historyCapacity)
    #expect(last.downHistory.count == Sampler.historyCapacity)
}

@Test func dailyTotalPersists() {
    let d = UserDefaults(suiteName: "minitray.test.\(UUID())")!
    do {
        let src = SystemMetricsSource(defaults: d)
        _ = src.read(metrics: [.network], includeTopApps: false, at: 0)
    }
    #expect(d.data(forKey: "network.dailyTotal") != nil)
}

private final class FakeNetwork: NetworkReading {
    func sample(at time: TimeInterval) -> (sample: NetworkSample, deltaBytes: UInt64)? {
        (NetworkSample(interfaceName: "en0", displayName: "Wi-Fi", downBytesPerSecond: 1, upBytesPerSecond: 1, todayBytes: 0), 100)
    }
}

@Test func dailyTotalCountsWhileNetworkIsHidden() {
    let d = UserDefaults(suiteName: "minitray.test.\(UUID())")!
    let src = SystemMetricsSource(defaults: d, network: FakeNetwork())
    let hidden = src.read(metrics: [.cpu], includeTopApps: false, at: 0)
    _ = src.read(metrics: [.cpu], includeTopApps: false, at: 2)
    let shown = src.read(metrics: [.network], includeTopApps: false, at: 4)
    #expect(hidden.network == nil)
    #expect(shown.network?.todayBytes == 300)
}
