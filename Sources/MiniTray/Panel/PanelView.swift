import AppKit
import MiniTrayCore
import MiniTraySystem
import SwiftUI

struct PanelView: View {
    @ObservedObject var model: PanelModel
    @ObservedObject var theme: ThemeObserver
    let onOpenSettings: () -> Void

    private var snapshot: MetricsSnapshot { model.snapshot }

    var body: some View {
        Group {
            if #available(macOS 26.0, *) {
                GlassEffectContainer(spacing: 12) {
                    panelStack
                }
            } else {
                panelStack
            }
        }
        .preferredColorScheme(model.isDarkGlass ? .dark : .light)
        .padding(.top, 12)
        .padding(.horizontal, 12)
        .padding(.bottom, 12)
        .frame(width: 320)
    }

    private var panelStack: some View {
        VStack(spacing: 12) {
            if shows(.network) { NetworkTile(snapshot: snapshot) }
            if !gridTiles.isEmpty {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(gridTiles, id: \.self) { tile in
                        gridTile(tile)
                    }
                }
            }
            if shows(.topApps) { TopAppsTile(apps: snapshot.topApps) }
            footer
        }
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
        HStack(spacing: 8) {
            if shows(.temperature), let celsius = snapshot.temperatureCelsius {
                Label("\(L("Chip")) \(Format.temperature(celsius))C", systemImage: "thermometer.medium")
                    .font(.system(size: 11.5, weight: .medium).monospacedDigit())
                    .foregroundStyle(.primary.opacity(0.78))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6.5)
                    .modifier(GlassPillModifier(interactive: false))
            }
            Spacer(minLength: 4)
            Button(action: onOpenSettings) {
                Label(L("Settings"), systemImage: "gearshape")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.primary.opacity(0.86))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6.5)
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .modifier(GlassPillModifier(interactive: true))

            Button {
                NSApp.terminate(nil)
            } label: {
                Label(L("Quit"), systemImage: "power")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.primary.opacity(0.86))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6.5)
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .modifier(GlassPillModifier(interactive: true))
        }
        .padding(.top, 4)
    }
}

// MARK: - Palette & Glass Surfaces

/// Muted, glass-friendly tints inspired by macOS Control Center & Liquid Glass design conventions:
/// colour identifies each module quietly instead of fighting the translucent glass surface.
private enum PanelPalette {
    static let network = Color(hue: 0.58, saturation: 0.68, brightness: 0.96)
    static let upload = Color(hue: 0.08, saturation: 0.72, brightness: 0.96)
    static let cpu = Color(hue: 0.56, saturation: 0.62, brightness: 0.94)
    static let memory = Color(hue: 0.75, saturation: 0.52, brightness: 0.94)
    static let disk = Color(hue: 0.50, saturation: 0.58, brightness: 0.88)
    static let battery = Color(hue: 0.37, saturation: 0.64, brightness: 0.88)
    static let apps = Color(hue: 0.09, saturation: 0.62, brightness: 0.94)

    static let calm = Color(hue: 0.37, saturation: 0.64, brightness: 0.86)
    static let elevatedDark = Color(hue: 0.11, saturation: 0.76, brightness: 0.95)
    static let elevatedLight = Color(hue: 0.08, saturation: 0.84, brightness: 0.88)
    static let critical = Color(hue: 0.0, saturation: 0.72, brightness: 0.94)
}

private struct GlassCardModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    private let cornerRadius: CGFloat = 24

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if #available(macOS 26.0, *) {
            // Regular Liquid Glass matches Apple Control Center's soft frosted diffusion and crisp
            // specular edge rim without clear-glass lensing distortion over text behind the card.
            content
                .glassEffect(.regular, in: shape)
        } else {
            content
                .background(.ultraThinMaterial, in: shape)
                .overlay(
                    shape.strokeBorder(
                        colorScheme == .dark ? Color.white.opacity(0.16) : Color.black.opacity(0.10),
                        lineWidth: 0.75
                    )
                )
                .shadow(color: .black.opacity(colorScheme == .dark ? 0.32 : 0.14), radius: 10, y: 4)
        }
    }
}

private struct GlassPillModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    let interactive: Bool

    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content
                .glassEffect(interactive ? .regular.interactive() : .regular, in: Capsule())
        } else {
            content
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(
                    Capsule().strokeBorder(
                        colorScheme == .dark ? Color.white.opacity(0.16) : Color.black.opacity(0.10),
                        lineWidth: 0.75
                    )
                )
                .shadow(color: .black.opacity(colorScheme == .dark ? 0.28 : 0.12), radius: 8, y: 3)
        }
    }
}

private struct NumericTextModifier: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 14.0, *) {
            content.contentTransition(.numericText())
        } else {
            content
        }
    }
}

// MARK: - Shared Components

private struct IconBadge: View {
    let symbol: String
    let tint: Color

    var body: some View {
        Circle()
            .fill(tint.opacity(0.22))
            .frame(width: 22, height: 22)
            .overlay {
                Image(systemName: symbol)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(tint)
            }
            .accessibilityHidden(true)
    }
}

private struct Tile<Content: View>: View {
    let title: String
    let symbol: String
    let tint: Color
    var trailing: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                IconBadge(symbol: symbol, tint: tint)
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.primary.opacity(0.84))
                    .lineLimit(1)
                Spacer(minLength: 4)
                if let trailing {
                    Text(trailing)
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            content
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 10.5)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .modifier(GlassCardModifier())
    }
}

private struct BigValue: View {
    let value: String
    var unit: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(value)
                .font(.system(size: 19, weight: .semibold).monospacedDigit())
                .modifier(NumericTextModifier())
            if let unit {
                Text(unit)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
    }
}

private struct UsageBar: View {
    @Environment(\.colorScheme) private var colorScheme
    let fraction: Double
    let color: Color

    var body: some View {
        GeometryReader { geometry in
            let clamped = min(max(fraction, 0), 1)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(colorScheme == .dark ? 0.16 : 0.11))
                Capsule()
                    .fill(color)
                    .frame(width: max(clamped > 0 ? 5 : 0, geometry.size.width * clamped))
            }
        }
        .frame(height: 5)
    }
}

/// Smooth quadratic curve with subtle area wash and midpoint reference line, spanning full width.
private struct NetworkSparkline: View {
    let down: [Double]
    let up: [Double]

    var body: some View {
        GeometryReader { geometry in
            let peak = max((down + up).max() ?? 0, 1)
            let size = geometry.size
            let downPts = points(down, peak: peak, in: size)
            let upPts = points(up, peak: peak, in: size)

            ZStack {
                Path { path in
                    path.move(to: CGPoint(x: 0, y: size.height * 0.5))
                    path.addLine(to: CGPoint(x: size.width, y: size.height * 0.5))
                }
                .stroke(Color.primary.opacity(0.10), style: StrokeStyle(lineWidth: 0.5, dash: [2, 3]))

                if upPts.count > 1 {
                    smoothCurve(upPts)
                        .stroke(PanelPalette.upload.opacity(0.78), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
                }

                if downPts.count > 1 {
                    filledCurve(downPts, height: size.height)
                        .fill(
                            LinearGradient(
                                colors: [PanelPalette.network.opacity(0.24), PanelPalette.network.opacity(0.0)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                    smoothCurve(downPts)
                        .stroke(PanelPalette.network, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                    if let last = downPts.last {
                        Circle()
                            .fill(PanelPalette.network)
                            .frame(width: 4.5, height: 4.5)
                            .position(last)
                    }
                }
            }
        }
        .frame(height: 26)
        .drawingGroup()
    }

    private func points(_ values: [Double], peak: Double, in size: CGSize) -> [CGPoint] {
        guard values.count > 1 else { return [] }
        let inset: CGFloat = 2.5
        let usableWidth = max(size.width - inset, 1)
        let usableHeight = max(size.height - inset * 2, 1)
        let step = usableWidth / CGFloat(values.count - 1)
        return values.enumerated().map { index, value in
            let normalized = min(max(value / peak, 0), 1)
            return CGPoint(
                x: CGFloat(index) * step,
                y: size.height - inset - CGFloat(normalized) * usableHeight
            )
        }
    }

    private func smoothCurve(_ pts: [CGPoint]) -> Path {
        Path { path in
            guard pts.count > 1 else { return }
            path.move(to: pts[0])
            for index in 1..<pts.count {
                let prev = pts[index - 1]
                let curr = pts[index]
                let mid = CGPoint(x: (prev.x + curr.x) / 2, y: (prev.y + curr.y) / 2)
                path.addQuadCurve(to: mid, control: prev)
            }
            path.addLine(to: pts[pts.count - 1])
        }
    }

    private func filledCurve(_ pts: [CGPoint], height: CGFloat) -> Path {
        var path = smoothCurve(pts)
        guard let first = pts.first, let last = pts.last else { return path }
        path.addLine(to: CGPoint(x: last.x, y: height))
        path.addLine(to: CGPoint(x: first.x, y: height))
        path.closeSubpath()
        return path
    }
}

// MARK: - Tiles

private struct NetworkTile: View {
    let snapshot: MetricsSnapshot

    var body: some View {
        let network = snapshot.network
        let title = network?.displayName ?? L("Network")
        let today = network.map { "\(L("Today")) \(Format.bytes($0.todayBytes, binary: false))" }
        Tile(title: title, symbol: "wifi", tint: PanelPalette.network, trailing: today) {
            HStack(alignment: .firstTextBaseline) {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.down")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(PanelPalette.network)
                    BigValue(value: network.map { Format.rate($0.downBytesPerSecond, compact: false) } ?? Format.placeholder)
                }
                Spacer()
                HStack(spacing: 4) {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(PanelPalette.upload.opacity(0.9))
                    BigValue(value: network.map { Format.rate($0.upBytesPerSecond, compact: false) } ?? Format.placeholder)
                        .opacity(0.84)
                }
            }
            NetworkSparkline(down: snapshot.downHistory, up: snapshot.upHistory)
        }
    }
}

private struct CPUTile: View {
    @Environment(\.colorScheme) private var colorScheme
    let sample: CPUSample?

    var body: some View {
        Tile(title: L("CPU"), symbol: "cpu", tint: PanelPalette.cpu) {
            BigValue(value: sample.map { Format.percent($0.usage) } ?? Format.placeholder)
            UsageBar(fraction: sample?.usage ?? 0, color: loadColor(sample?.usage ?? 0, colorScheme: colorScheme))
            Text(cores)
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
                .lineLimit(1)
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
    @Environment(\.colorScheme) private var colorScheme
    let sample: MemorySample?

    var body: some View {
        Tile(title: L("Memory"), symbol: "memorychip", tint: PanelPalette.memory) {
            BigValue(value: sample.map { Format.memory($0.usedBytes) } ?? Format.placeholder,
                     unit: sample.map { "/ \(Format.memory($0.totalBytes))" })
            UsageBar(fraction: fraction, color: pressureColor)
            HStack(spacing: 4) {
                Circle().fill(pressureColor).frame(width: 6, height: 6)
                Text(statusText)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            if let breakdown = breakdownText {
                Text(breakdown)
                    .font(.system(size: 9.5).monospacedDigit())
                    .foregroundStyle(.secondary.opacity(0.82))
                    .lineLimit(1)
                    .minimumScaleFactor(0.62)
            }
        }
        .help(tooltipText)
    }

    private var fraction: Double {
        guard let sample, sample.totalBytes > 0 else { return 0 }
        return Double(sample.usedBytes) / Double(sample.totalBytes)
    }

    private var pressureColor: Color {
        switch sample?.pressure ?? .normal {
        case .normal: return PanelPalette.calm
        case .warning: return colorScheme == .dark ? PanelPalette.elevatedDark : PanelPalette.elevatedLight
        case .critical: return PanelPalette.critical
        }
    }

    private var statusText: String {
        let base: String
        switch sample?.pressure ?? .normal {
        case .normal: base = L("Pressure normal")
        case .warning: base = L("Pressure elevated")
        case .critical: base = L("Pressure critical")
        }
        if let swap = sample?.swapUsedBytes, swap > 0 {
            return "\(base) · \(L("Swap")) \(Format.memory(swap, compact: true))"
        }
        return base
    }

    private var breakdownText: String? {
        guard let sample, sample.appBytes > 0 || sample.wiredBytes > 0 || sample.compressedBytes > 0 else { return nil }
        return "\(L("App")) \(Format.memory(sample.appBytes, compact: true)) · \(L("Wired")) \(Format.memory(sample.wiredBytes, compact: true)) · \(L("Comp")) \(Format.memory(sample.compressedBytes, compact: true))"
    }

    private var tooltipText: String {
        guard let sample else { return "" }
        var parts = [
            "\(L("App")): \(Format.memory(sample.appBytes))",
            "\(L("Wired")): \(Format.memory(sample.wiredBytes))",
            "\(L("Compressed")): \(Format.memory(sample.compressedBytes))",
            "\(L("Cached")): \(Format.memory(sample.cachedBytes))",
        ]
        if sample.swapUsedBytes > 0 {
            parts.append("\(L("Swap")): \(Format.memory(sample.swapUsedBytes))")
        }
        return parts.joined(separator: " · ")
    }
}

private struct DiskTile: View {
    let sample: DiskSample?

    var body: some View {
        Tile(title: L("Disk"), symbol: "internaldrive", tint: PanelPalette.disk) {
            BigValue(value: sample.map { Format.bytes($0.freeBytes, binary: false) } ?? Format.placeholder, unit: L("free"))
            Text(sample.map { "R \(Format.rate($0.readBytesPerSecond, compact: false)) · W \(Format.rate($0.writeBytesPerSecond, compact: false))" } ?? " ")
                .font(.system(size: 10.5).monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
    }
}

private struct BatteryTile: View {
    let sample: BatterySample?

    var body: some View {
        Tile(title: L("Battery"), symbol: symbolName, tint: PanelPalette.battery) {
            BigValue(value: sample.map { "\($0.percent)%" } ?? Format.placeholder)
            Text(status)
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(health)
                .font(.system(size: 10.5).monospacedDigit())
                .foregroundStyle(.secondary.opacity(0.85))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
    }

    private var symbolName: String {
        guard let sample else { return "battery.50percent" }
        if sample.isCharging { return "bolt.fill" }
        switch sample.percent {
        case 88...: return "battery.100percent"
        case 63...: return "battery.75percent"
        case 38...: return "battery.50percent"
        case 13...: return "battery.25percent"
        default: return "battery.0percent"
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
        Tile(title: L("Top apps"), symbol: "square.stack.3d.up.fill", tint: PanelPalette.apps) {
            if apps.isEmpty {
                Text(Format.placeholder)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 4) {
                    ForEach(Array(apps.enumerated()), id: \.element.name) { index, app in
                        if index > 0 {
                            Divider().opacity(0.24)
                        }
                        HStack(spacing: 6) {
                            Text(app.name)
                                .font(.system(size: 11.5, weight: .medium))
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer(minLength: 6)
                            Text(Format.memory(app.memoryBytes))
                                .font(.system(size: 11).monospacedDigit())
                                .foregroundStyle(.secondary)
                            Text(cpuText(app.cpuPercent))
                                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                                .foregroundStyle(.primary.opacity(0.88))
                                .frame(width: 42, alignment: .trailing)
                        }
                    }
                }
                .padding(.top, 1)
            }
        }
    }

    private func cpuText(_ percent: Double) -> String {
        percent < 10 ? String(format: "%.1f%%", percent) : "\(Int(percent.rounded()))%"
    }
}

private func loadColor(_ usage: Double, colorScheme: ColorScheme) -> Color {
    if usage < 0.7 { return PanelPalette.calm }
    if usage < 0.9 { return colorScheme == .dark ? PanelPalette.elevatedDark : PanelPalette.elevatedLight }
    return PanelPalette.critical
}
