import Foundation

/// What one metric looks like in the menu bar, independent of drawing.
public struct TraySegment: Equatable, Sendable {
    /// nil only for the placeholder shown when nothing else can be displayed.
    public var metric: Metric?
    public var style: TrayStyle
    public var lines: [String]
    /// Widest text each line can reach; the renderer reserves this width so the item never jumps.
    public var reservedLines: [String]
    /// 0…1 values for the graph style.
    public var graphValues: [Double]
    public var symbolName: String?

    public init(metric: Metric?, style: TrayStyle, lines: [String], reservedLines: [String], graphValues: [Double], symbolName: String?) {
        self.metric = metric
        self.style = style
        self.lines = lines
        self.reservedLines = reservedLines
        self.graphValues = graphValues
        self.symbolName = symbolName
    }
}

public enum TrayLayout {
    public static let placeholderSymbol = "gauge.with.dots.needle.33percent"
    static let graphBarCount = 8

    public static func segments(
        settings: AppSettings,
        snapshot: MetricsSnapshot,
        hasBattery: Bool = false,
        hasTemperature: Bool = false
    ) -> [TraySegment] {
        let segments = settings.trayItems.filter(\.enabled).compactMap {
            segment(for: $0, snapshot: snapshot, hasBattery: hasBattery, hasTemperature: hasTemperature)
        }
        if segments.isEmpty {
            return [TraySegment(metric: nil, style: .icon, lines: [], reservedLines: [], graphValues: [], symbolName: placeholderSymbol)]
        }
        return segments
    }

    private static func segment(
        for item: TrayItemConfig,
        snapshot s: MetricsSnapshot,
        hasBattery: Bool,
        hasTemperature: Bool
    ) -> TraySegment? {
        let p = Format.placeholder
        switch item.metric {
        case .network:
            let down = s.network.map { Format.rate($0.downBytesPerSecond, compact: false) } ?? p
            let up = s.network.map { Format.rate($0.upBytesPerSecond, compact: false) } ?? p
            let stacked = ["↑ \(up)", "↓ \(down)"]
            // Reserve with "MB/s" ("M" is wider than "K" in SF Pro) so width never jumps on fast transfers.
            let stackedReserved = ["↑ 999 MB/s", "↓ 999 MB/s"]
            switch item.style {
            case .stacked:
                return make(item, lines: stacked, reserved: stackedReserved)
            case .inline:
                let downC = s.network.map { Format.rate($0.downBytesPerSecond, compact: true) } ?? p
                let upC = s.network.map { Format.rate($0.upBytesPerSecond, compact: true) } ?? p
                return make(item, lines: ["↓\(downC) ↑\(upC)"], reserved: ["↓999M ↑999M"])
            case .graph:
                let values = [
                    relative(s.network?.downBytesPerSecond, history: s.downHistory),
                    relative(s.network?.upBytesPerSecond, history: s.upHistory),
                ]
                return make(item, lines: stacked, reserved: stackedReserved, graph: values)
            case .icon:
                return make(item, symbol: "arrow.up.arrow.down")
            }

        case .cpu:
            let value = s.cpu.map { Format.percent($0.usage) } ?? p
            var history = Array(s.cpuHistory.suffix(graphBarCount))
            if history.isEmpty, let usage = s.cpu?.usage { history = [usage] }
            // Always the same number of bars, so the tray width is fixed from the first sample.
            history = Array(repeating: 0, count: graphBarCount - history.count) + history
            return labelled(item, label: "CPU", value: value, reserved: "100%", graph: history, symbol: "cpu")

        case .memory:
            let fraction = s.memory.flatMap { $0.totalBytes > 0 ? Double($0.usedBytes) / Double($0.totalBytes) : nil }
            return labelled(item, label: "RAM", value: fraction.map(Format.percent) ?? p, reserved: "100%",
                            graph: fraction.map { [$0] } ?? [], symbol: "memorychip")

        case .disk:
            let used = s.disk.flatMap { $0.totalBytes > 0 ? 1 - Double($0.freeBytes) / Double($0.totalBytes) : nil }
            let free = s.disk.map { Format.bytes($0.freeBytes, binary: false) } ?? p
            return labelled(item, label: "SSD", value: free, reserved: "999 GB",
                            graph: used.map { [$0] } ?? [], symbol: "internaldrive")

        case .battery:
            guard let battery = s.battery else {
                guard hasBattery else { return nil }
                return labelled(item, label: "BAT", value: p, reserved: "100%", graph: [0], symbol: "battery.50percent")
            }
            return labelled(item, label: "BAT", value: "\(battery.percent)%", reserved: "100%",
                            graph: [Double(battery.percent) / 100], symbol: batterySymbol(battery))

        case .temperature:
            guard let celsius = s.temperatureCelsius else {
                guard hasTemperature else { return nil }
                if item.style == .inline {
                    return make(item, lines: [p], reserved: ["100°"])
                }
                return labelled(item, label: "TEMP", value: p, reserved: "100°", graph: [0], symbol: "thermometer.medium")
            }
            let value = Format.temperature(celsius)
            let graph = [min(max((celsius - 30) / 70, 0), 1)]
            if item.style == .inline {
                return make(item, lines: [value], reserved: ["100°"])
            }
            return labelled(item, label: "TEMP", value: value, reserved: "100°", graph: graph, symbol: "thermometer.medium")
        }
    }

    /// Shared shape for metrics shown as "LABEL value".
    private static func labelled(_ item: TrayItemConfig, label: String, value: String, reserved: String,
                                 graph: [Double], symbol: String) -> TraySegment {
        switch item.style {
        case .stacked: return make(item, lines: [label, value], reserved: [label, reserved])
        case .inline: return make(item, lines: ["\(label) \(value)"], reserved: ["\(label) \(reserved)"])
        case .graph: return make(item, graph: graph)
        case .icon: return make(item, symbol: symbol)
        }
    }

    private static func make(_ item: TrayItemConfig, lines: [String] = [], reserved: [String] = [],
                             graph: [Double] = [], symbol: String? = nil) -> TraySegment {
        TraySegment(metric: item.metric, style: item.style, lines: lines, reservedLines: reserved,
                    graphValues: graph, symbolName: symbol)
    }

    private static func relative(_ value: Double?, history: [Double]) -> Double {
        guard let value else { return 0 }
        let peak = max(history.max() ?? 0, value)
        return peak > 0 ? min(value / peak, 1) : 0
    }

    private static func batterySymbol(_ b: BatterySample) -> String {
        if b.isCharging { return "battery.100percent.bolt" }
        switch b.percent {
        case 88...: return "battery.100percent"
        case 63...: return "battery.75percent"
        case 38...: return "battery.50percent"
        case 13...: return "battery.25percent"
        default: return "battery.0percent"
        }
    }
}
