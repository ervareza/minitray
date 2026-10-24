import MiniTrayCore
import SwiftUI

struct PanelTab: View {
    @ObservedObject var store: SettingsStore

    var body: some View {
        Form {
            Section(L("Shown in the panel")) {
                ForEach(PanelTile.allCases, id: \.self) { tile in
                    Toggle(name(tile), isOn: Binding(
                        get: { store.settings.panelTiles.contains(tile) },
                        set: { on in
                            if on { store.settings.panelTiles.insert(tile) } else { store.settings.panelTiles.remove(tile) }
                        }
                    ))
                }
            }
        }
        .formStyle(.grouped)
    }

    private func name(_ tile: PanelTile) -> String {
        switch tile {
        case .network: return L("Network")
        case .cpu: return L("CPU")
        case .memory: return L("Memory")
        case .disk: return L("Disk")
        case .battery: return L("Battery")
        case .topApps: return L("Top apps")
        case .temperature: return L("Temperature")
        }
    }
}
