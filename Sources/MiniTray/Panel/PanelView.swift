import AppKit
import MiniTrayCore
import MiniTraySystem
import SwiftUI

struct PanelView: View {
    @ObservedObject var model: PanelModel
    let onOpenSettings: () -> Void

    private var snapshot: MetricsSnapshot { model.snapshot }

    var body: some View {
        VStack(spacing: 8) {
            if shows(.network) { NetworkTile(snapshot: snapshot) }
            if !gridTiles.isEmpty {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    ForEach(gridTiles, id: \.self) { tile in
                        gridTile(tile)
                    }
                }
            }
            if shows(.topApps) { TopAppsTile(apps: snapshot.topApps) }
            footer
        }
        .padding(12)
        .frame(width: 320)
    }

    private func shows(_ tile: PanelTile) -> Bool {
        model.settings.panelTiles.contains(tile)
    }

    private var gridTiles: [PanelTile] {
        [.cpu, .memory, .disk, .battery].filter { tile in
            shows(tile) && (tile != .battery || snapshot.battery != nil)
        }
    }

    @ViewBuilder
    private func gridTile(_ tile: PanelTile) -> some View {
        switch tile {
        case .cpu: CPUTile(sample: snapshot.cpu)
        case .memory: MemoryTile(sample: snapshot.memory)
        case .disk: DiskTile(sample: snapshot.disk)
        case .battery: BatteryTile(sample: snapshot.battery)
        default: EmptyView()
        }
    }

    private var footer: some View {
        HStack(spacing: 12) {
            if shows(.temperature), let celsius = snapshot.temperatureCelsius {
                Label("\(L("Chip")) \(Format.temperature(celsius))C", systemImage: "thermometer.medium")
            }
            Spacer()
            Button(action: onOpenSettings) {
                Label(L("Settings"), systemImage: "gearshape")
            }
            Button {
                NSApp.terminate(nil)
            } label: {
                Label(L("Quit"), systemImage: "power")
            }
        }
        .buttonStyle(.borderless)
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 2)
        .padding(.top, 2)
    }
}

// MARK: - Tiles

private struct Tile<Content: View>: View {
    let title: String
    var trailing: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Spacer(minLength: 4)
                if let trailing { Text(trailing).font(.caption).foregroundStyle(.secondary) }
            }
            content
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Color.primary.opacity(0.06)))
    }
}

private struct BigValue: View {
    let value: String
    var unit: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(value).font(.system(size: 20, weight: .semibold).monospacedDigit())
            if let unit { Text(unit).font(.caption).foregroundStyle(.secondary) }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }
}

private struct UsageBar: View {
    let fraction: Double
    let color: Color

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.12))
                Capsule().fill(color).frame(width: geometry.size.width * min(max(fraction, 0), 1))
            }
        }
        .frame(height: 5)
    }
}

private struct Sparkline: View {
    let down: [Double]
    let up: [Double]

    var body: some View {
        GeometryReader { geometry in
            let peak = max((down + up).max() ?? 0, 1)
            ZStack {
                line(up, peak: peak, size: geometry.size).stroke(Color.orange.opacity(0.8), lineWidth: 1.5)
                line(down, peak: peak, size: geometry.size).stroke(Color.accentColor, style: StrokeStyle(lineWidth: 2, lineJoin: .round))
            }
        }
        .frame(height: 34)
    }

    private func line(_ values: [Double], peak: Double, size: CGSize) -> Path {
        Path { path in
            guard values.count > 1 else { return }
            let step = size.width / CGFloat(Sampler.historyCapacity - 1)
            let start = size.width - step * CGFloat(values.count - 1)
            for (index, value) in values.enumerated() {
                let point = CGPoint(x: start + step * CGFloat(index), y: size.height - size.height * CGFloat(value / peak))
                index == 0 ? path.move(to: point) : path.addLine(to: point)
            }
        }
    }
}

private struct NetworkTile: View {
    let snapshot: MetricsSnapshot

    var body: some View {
        let network = snapshot.network
        let title = network?.displayName.map { "\(L("Network")) · \($0)" } ?? L("Network")
        let today = network.map { "\(L("Today")) \(Format.bytes($0.todayBytes, binary: false))" }
        Tile(title: title, trailing: today) {
            HStack {
                BigValue(value: "↓ " + (network.map { Format.rate($0.downBytesPerSecond, compact: false) } ?? Format.placeholder))
                Spacer()
                BigValue(value: "↑ " + (network.map { Format.rate($0.upBytesPerSecond, compact: false) } ?? Format.placeholder))
                    .opacity(0.75)
            }
            Sparkline(down: snapshot.downHistory, up: snapshot.upHistory)
        }
    }
}

private struct CPUTile: View {
    let sample: CPUSample?

    var body: some View {
        Tile(title: L("CPU")) {
            BigValue(value: sample.map { Format.percent($0.usage) } ?? Format.placeholder)
            UsageBar(fraction: sample?.usage ?? 0, color: loadColor(sample?.usage ?? 0))
            Text(cores).font(.caption).foregroundStyle(.secondary)
        }
    }

    private var cores: String {
        guard let sample else { return " " }
        let count = sample.perCore.count
        if sample.performanceCores > 0, sample.efficiencyCores > 0 {
            return "\(count) \(L("cores")) · \(sample.performanceCores)P + \(sample.efficiencyCores)E"
        }
        return "\(count) \(L("cores"))"
    }
}

private struct MemoryTile: View {
    let sample: MemorySample?

    var body: some View {
        Tile(title: L("Memory")) {
            BigValue(value: sample.map { Format.bytes($0.usedBytes, binary: true) } ?? Format.placeholder,
                     unit: sample.map { "/ \(Format.bytes($0.totalBytes, binary: true))" })
            UsageBar(fraction: fraction, color: pressureColor)
            HStack(spacing: 4) {
                Circle().fill(pressureColor).frame(width: 7, height: 7)
                Text(pressureText).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var fraction: Double {
        guard let sample, sample.totalBytes > 0 else { return 0 }
        return Double(sample.usedBytes) / Double(sample.totalBytes)
    }

    private var pressureColor: Color {
        switch sample?.pressure ?? .normal {
        case .normal: return .green
        case .warning: return .yellow
        case .critical: return .red
        }
    }

    private var pressureText: String {
        switch sample?.pressure ?? .normal {
        case .normal: return L("Pressure normal")
        case .warning: return L("Pressure elevated")
        case .critical: return L("Pressure critical")
        }
    }
}

private struct DiskTile: View {
    let sample: DiskSample?

    var body: some View {
        Tile(title: L("Disk")) {
            BigValue(value: sample.map { Format.bytes($0.freeBytes, binary: false) } ?? Format.placeholder, unit: L("free"))
            Text(sample.map { "R \(Format.rate($0.readBytesPerSecond, compact: false)) · W \(Format.rate($0.writeBytesPerSecond, compact: false))" } ?? " ")
                .font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
        }
    }
}

private struct BatteryTile: View {
    let sample: BatterySample?

    var body: some View {
        Tile(title: L("Battery")) {
            BigValue(value: sample.map { "\($0.percent)%" } ?? Format.placeholder)
            Text(status).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
            Text(health).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
        }
    }

    private var status: String {
        guard let sample else { return " " }
        if sample.isCharging { return L("Charging") }
        if sample.isPluggedIn { return L("Plugged in") }
        if let minutes = sample.minutesRemaining { return "\(Format.duration(minutes: minutes)) \(L("left"))" }
        return L("On battery")
    }

    private var health: String {
        guard let sample else { return " " }
        var parts: [String] = []
        if let health = sample.healthPercent { parts.append("\(health)% \(L("health"))") }
        if let cycles = sample.cycleCount { parts.append("\(cycles) \(L("cycles"))") }
        return parts.isEmpty ? " " : parts.joined(separator: " · ")
    }
}

private struct TopAppsTile: View {
    let apps: [AppUsage]

    var body: some View {
        Tile(title: L("Top apps")) {
            if apps.isEmpty {
                Text(Format.placeholder).font(.callout).foregroundStyle(.secondary)
            }
            ForEach(apps, id: \.name) { app in
                HStack {
                    Text(app.name).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    Text("\(cpuText(app.cpuPercent)) · \(Format.bytes(app.memoryBytes, binary: true))")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                .font(.callout)
            }
        }
    }

    private func cpuText(_ percent: Double) -> String {
        percent < 10 ? String(format: "%.1f%%", percent) : "\(Int(percent.rounded()))%"
    }
}

private func loadColor(_ usage: Double) -> Color {
    usage < 0.7 ? .green : (usage < 0.9 ? .yellow : .red)
}
