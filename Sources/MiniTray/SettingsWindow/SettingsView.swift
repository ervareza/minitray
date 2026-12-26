import MiniTrayCore
import MiniTraySystem
import SwiftUI

struct SettingsView: View {
    @ObservedObject var store: SettingsStore
    @ObservedObject var model: PanelModel
    @ObservedObject var theme: ThemeObserver
    @AppStorage("settings.lastTab") private var tab = "general"

    /// Checked once per window: the panel snapshot only holds metrics currently on screen.
    private let hasBattery = BatteryReader().sample() != nil
    private let hasTemperature = TemperatureReader().celsius() != nil
    private let generalState = GeneralTabState()

    var body: some View {
        TabView(selection: $tab) {
            GeneralTab(store: store, state: generalState)
                .tabItem { Label(L("General"), systemImage: "gearshape") }
                .tag("general")
            TrayTab(store: store, model: model, theme: theme, hasBattery: hasBattery, hasTemperature: hasTemperature)
                .tabItem { Label(L("Tray"), systemImage: "menubar.rectangle") }
                .tag("tray")
            PanelTab(store: store)
                .tabItem { Label(L("Panel"), systemImage: "rectangle.grid.2x2") }
                .tag("panel")
            AboutTab()
                .tabItem { Label(L("About"), systemImage: "info.circle") }
                .tag("about")
        }
        .frame(width: 480, height: 440)
        .preferredColorScheme(theme.colorScheme)
    }
}

func displayName(_ metric: Metric) -> String {
    switch metric {
    case .network: return L("Network")
    case .cpu: return L("CPU")
    case .memory: return L("Memory")
    case .disk: return L("Disk")
    case .battery: return L("Battery")
    case .temperature: return L("Temperature")
    }
}
