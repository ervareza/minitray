import Testing
@testable import MiniTrayCore

private func snap() -> MetricsSnapshot {
    var s = MetricsSnapshot.empty
    s.network = NetworkSample(interfaceName: "en0", displayName: "Wi-Fi", downBytesPerSecond: 1_400_000, upBytesPerSecond: 12_000, todayBytes: 0)
    s.cpu = CPUSample(usage: 0.12, perCore: [], performanceCores: 4, efficiencyCores: 4)
    s.cpuHistory = Array(repeating: 0.1, count: 20)
    return s
}

@Test func defaultTraySegments() {
    let segs = TrayLayout.segments(settings: .defaults, snapshot: snap())
    #expect(segs.map(\.metric) == [.network, .cpu, .memory])
    #expect(segs[0].lines == ["↑ 12 KB/s", "↓ 1.4 MB/s"])
    #expect(segs[1].lines == ["CPU", "12%"])
    #expect(segs[1].reservedLines == ["CPU", "100%"])
    #expect(segs[2].lines == ["RAM", "—"])
}

@Test func inlineAndGraphStyles() {
    var s = AppSettings.defaults
    s.trayItems[0].style = .inline
    s.trayItems[1].style = .graph
    let segs = TrayLayout.segments(settings: s, snapshot: snap())
    #expect(segs[0].lines == ["↓1.4M ↑12K"])
    #expect(segs[1].lines.isEmpty && segs[1].graphValues.count == 8)
}

@Test func emptyTrayShowsPlaceholder() {
    var s = AppSettings.defaults
    for i in s.trayItems.indices { s.trayItems[i].enabled = s.trayItems[i].metric == .battery }
    let segs = TrayLayout.segments(settings: s, snapshot: snap())
    #expect(segs == [TraySegment(metric: nil, style: .icon, lines: [], reservedLines: [], graphValues: [], symbolName: TrayLayout.placeholderSymbol)])
}

@Test func reservedWidthCoversExtremes() {
    var x = snap()
    x.network!.downBytesPerSecond = 1_250_000_000
    x.network!.upBytesPerSecond = 300
    let seg = TrayLayout.segments(settings: .defaults, snapshot: x)[0]
    for (line, reserved) in zip(seg.lines, seg.reservedLines) { #expect(line.count <= reserved.count) }
}

@Test func cpuGraphKeepsFixedBarCountFromStart() {
    var s = AppSettings.defaults
    s.trayItems[1].style = .graph
    var x = snap()
    x.cpuHistory = [0.4, 0.6]
    let cpu = TrayLayout.segments(settings: s, snapshot: x)[1]
    #expect(cpu.graphValues == [0, 0, 0, 0, 0, 0, 0.4, 0.6])
}

@Test func batteryAndTemperatureReserveWidthWhenHardwarePresent() {
    var s = AppSettings.defaults
    for i in s.trayItems.indices {
        s.trayItems[i].enabled = s.trayItems[i].metric == .battery || s.trayItems[i].metric == .temperature
    }
    let segs = TrayLayout.segments(settings: s, snapshot: .empty, hasBattery: true, hasTemperature: true)
    #expect(segs.map(\.metric) == [.battery, .temperature])
    #expect(segs[0].lines == ["BAT", "—"])
    #expect(segs[0].reservedLines == ["BAT", "100%"])
    #expect(segs[1].lines == ["TEMP", "—"])
    #expect(segs[1].reservedLines == ["TEMP", "100°"])
}

@Test func networkReservedLinesUseMegabytesForMaxWidth() {
    let seg = TrayLayout.segments(settings: .defaults, snapshot: snap())[0]
    #expect(seg.reservedLines == ["↑ 999 MB/s", "↓ 999 MB/s"])
}
