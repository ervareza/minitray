import Combine
import MiniTrayCore
import MiniTraySystem

/// Live data for the panel and the Settings preview.
final class PanelModel: ObservableObject {
    @Published var snapshot: MetricsSnapshot = .empty
    @Published var settings: AppSettings
    @Published var isDarkGlass: Bool = false

    /// Probed once so the panel keeps a stable, jump-free geometry from frame 0.
    let hasBattery: Bool
    let hasTemperature: Bool

    init(settings: AppSettings) {
        self.settings = settings
        self.hasBattery = BatteryReader().sample() != nil
        self.hasTemperature = TemperatureReader().celsius() != nil
    }

    /// Merges incoming samples while retaining the most recent panel-only readings
    /// (`disk`, `battery`, `temperature`, `topApps`) when the panel is closed, so reopening
    /// never flashes empty cards or resizes mid-presentation.
    func apply(snapshot incoming: MetricsSnapshot) {
        var merged = incoming
        if merged.disk == nil { merged.disk = snapshot.disk }
        if merged.battery == nil { merged.battery = snapshot.battery }
        if merged.temperatureCelsius == nil { merged.temperatureCelsius = snapshot.temperatureCelsius }
        if merged.topApps.isEmpty { merged.topApps = snapshot.topApps }
        snapshot = merged
    }
}
