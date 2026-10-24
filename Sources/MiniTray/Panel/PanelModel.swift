import Combine
import MiniTrayCore

/// Live data for the panel and the Settings preview.
final class PanelModel: ObservableObject {
    @Published var snapshot: MetricsSnapshot = .empty
    @Published var settings: AppSettings

    init(settings: AppSettings) {
        self.settings = settings
    }
}
