import Combine
import Foundation
import MiniTrayCore

/// User settings, saved to UserDefaults on every change.
final class SettingsStore: ObservableObject {
    static let key = "settings.v1"

    @Published var settings: AppSettings {
        didSet {
            if settings != oldValue { defaults.set(settings.encoded(), forKey: Self.key) }
        }
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        settings = AppSettings.decode(defaults.data(forKey: Self.key))
    }
}
