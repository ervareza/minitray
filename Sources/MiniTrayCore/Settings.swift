import Foundation

public enum Metric: String, Codable, CaseIterable, Sendable {
    case network, cpu, memory, disk, battery, temperature
}

/// UI names: Text, Graph, Line, Icon.
public enum TrayStyle: String, Codable, CaseIterable, Sendable {
    case stacked, graph, inline, icon
}

public struct TrayItemConfig: Codable, Equatable, Sendable {
    public var metric: Metric
    public var enabled: Bool
    public var style: TrayStyle

    public init(metric: Metric, enabled: Bool, style: TrayStyle) {
        self.metric = metric
        self.enabled = enabled
        self.style = style
    }
}

public enum PanelTile: String, Codable, CaseIterable, Sendable {
    case network, cpu, memory, disk, battery, topApps, temperature
}

public enum SampleInterval: Int, Codable, CaseIterable, Sendable {
    case one = 1, two = 2, five = 5
}

public enum AppLanguage: String, Codable, CaseIterable, Sendable {
    case system, en, id
}

public struct AppSettings: Codable, Equatable, Sendable {
    /// Every `Metric` exactly once, in display order.
    public var trayItems: [TrayItemConfig]
    public var panelTiles: Set<PanelTile>
    public var interval: SampleInterval
    public var language: AppLanguage

    public init(trayItems: [TrayItemConfig], panelTiles: Set<PanelTile>, interval: SampleInterval, language: AppLanguage) {
        self.trayItems = trayItems
        self.panelTiles = panelTiles
        self.interval = interval
        self.language = language
    }

    public static let defaults = AppSettings(
        trayItems: Metric.allCases.map { metric in
            TrayItemConfig(metric: metric, enabled: [.network, .cpu, .memory].contains(metric), style: .stacked)
        },
        panelTiles: Set(PanelTile.allCases),
        interval: .two,
        language: .system
    )

    public var enabledTrayMetrics: [Metric] {
        trayItems.filter(\.enabled).map(\.metric)
    }

    /// Never fails: corrupt data gives the defaults, unknown or duplicate items are dropped,
    /// and metrics missing from stored data are appended disabled.
    public static func decode(_ data: Data?) -> AppSettings {
        guard let data, let stored = try? JSONDecoder().decode(StoredSettings.self, from: data) else {
            return .defaults
        }
        var items: [TrayItemConfig] = []
        for case let item? in (stored.trayItems ?? []).map(\.value) where !items.contains(where: { $0.metric == item.metric }) {
            items.append(item)
        }
        for metric in Metric.allCases where !items.contains(where: { $0.metric == metric }) {
            items.append(TrayItemConfig(metric: metric, enabled: false, style: .stacked))
        }
        return AppSettings(
            trayItems: items,
            panelTiles: Set((stored.panelTiles ?? []).compactMap(\.value)).union(stored.panelTiles == nil ? defaults.panelTiles : []),
            interval: stored.interval.flatMap(SampleInterval.init(rawValue:)) ?? defaults.interval,
            language: stored.language.flatMap(AppLanguage.init(rawValue:)) ?? defaults.language
        )
    }

    public func encoded() -> Data {
        (try? JSONEncoder().encode(self)) ?? Data()
    }
}

/// Lenient mirror of `AppSettings` used only for decoding.
private struct StoredSettings: Decodable {
    var trayItems: [Lenient<TrayItemConfig>]?
    var panelTiles: [Lenient<PanelTile>]?
    var interval: Int?
    var language: String?
}

/// Decodes to nil instead of failing the whole array.
private struct Lenient<T: Decodable>: Decodable {
    var value: T?
    init(from decoder: Decoder) throws {
        value = try? T(from: decoder)
    }
}
