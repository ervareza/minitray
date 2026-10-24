import Foundation
import Testing
@testable import MiniTrayCore

@Test func defaultsMatchSpec() {
    let s = AppSettings.defaults
    #expect(s.trayItems.map(\.metric) == [.network, .cpu, .memory, .disk, .battery, .temperature])
    #expect(s.enabledTrayMetrics == [.network, .cpu, .memory])
    #expect(s.trayItems.allSatisfy { $0.style == .stacked })
    #expect(s.panelTiles == Set(PanelTile.allCases))
    #expect(s.interval == .two)
    #expect(s.language == .system)
}

@Test func roundTrips() {
    var s = AppSettings.defaults
    s.trayItems.swapAt(0, 1)
    s.trayItems[0].style = .graph
    s.interval = .five
    #expect(AppSettings.decode(s.encoded()) == s)
}

@Test func corruptDataFallsBackToDefault() {
    #expect(AppSettings.decode(nil) == .defaults)
    #expect(AppSettings.decode(Data("{not json".utf8)) == .defaults)
}

@Test func missingMetricsAreAppendedDisabled() {
    let json = #"{"trayItems":[{"metric":"cpu","enabled":true,"style":"inline"},{"metric":"cpu","enabled":false,"style":"icon"}],"panelTiles":["cpu"],"interval":1,"language":"id"}"#
    let s = AppSettings.decode(Data(json.utf8))
    #expect(s.trayItems.first == TrayItemConfig(metric: .cpu, enabled: true, style: .inline))
    #expect(s.trayItems.count == Metric.allCases.count)
    #expect(s.trayItems.dropFirst().allSatisfy { !$0.enabled })
    #expect(s.interval == .one && s.language == .id)
}

@Test func unknownMetricIsIgnored() {
    let json = #"{"trayItems":[{"metric":"gpu","enabled":true,"style":"stacked"}],"panelTiles":[],"interval":2,"language":"system"}"#
    #expect(AppSettings.decode(Data(json.utf8)).trayItems.count == Metric.allCases.count)
}
