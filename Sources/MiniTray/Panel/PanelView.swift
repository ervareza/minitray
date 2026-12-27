import AppKit
import MiniTrayCore
import MiniTraySystem
import SwiftUI

/// Shared layout geometry between `PanelView` and `PanelController` (Apple Control Center margins).
enum PanelLayout {
    static let contentWidth: CGFloat = 296
    static let topPadding: CGFloat = 13
    static let trailingPadding: CGFloat = 15
    /// Extra transparent breathing room so Liquid Glass card shadows fade smoothly to zero
    /// instead of clipping into a hard rectangular edge against the panel bounds.
    static let leadingShadowPadding: CGFloat = 48
    static let bottomShadowPadding: CGFloat = 48
    static let totalWidth: CGFloat = leadingShadowPadding + contentWidth + trailingPadding
}

struct PanelView: View {
    @ObservedObject var model: PanelModel
    @ObservedObject var theme: ThemeObserver
    let onOpenSettings: () -> Void

    private var snapshot: MetricsSnapshot { model.snapshot }

    var body: some View {
        panelStack
            .frame(width: PanelLayout.contentWidth)
            .padding(.top, PanelLayout.topPadding)
            .padding(.trailing, PanelLayout.trailingPadding)
            .padding(.leading, PanelLayout.leadingShadowPadding)
            .padding(.bottom, PanelLayout.bottomShadowPadding)
            .frame(width: PanelLayout.totalWidth)
            .environment(\.colorScheme, .dark)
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
            shows(tile) && (tile != .battery || model.hasBattery)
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
            if shows(.temperature), model.hasTemperature {
                let tempText = snapshot.temperatureCelsius.map { "\(Format.temperature($0))C" } ?? Format.placeholder
                Label("\(L("Chip")) \(tempText)", systemImage: "thermometer.medium")
                    .font(.system(size: 11.5, weight: .medium).monospacedDigit())
                    .foregroundStyle(Color.white.opacity(0.86))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6.5)
                    .background { ControlCenterGlass(cornerRadius: nil, interactive: false) }
            }
            Spacer(minLength: 4)
            Button(action: onOpenSettings) {
                Label(L("Settings"), systemImage: "gearshape")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.92))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6.5)
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .background { ControlCenterGlass(cornerRadius: nil, interactive: true) }

            Button {
                NSApp.terminate(nil)
            } label: {
                Label(L("Quit"), systemImage: "power")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.92))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6.5)
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .background { ControlCenterGlass(cornerRadius: nil, interactive: true) }
        }
        .padding(.top, 4)
    }
}

// MARK: - Control Center Palette & Native Liquid Glass

/// Strict Apple Control Center palette: pure white + macOS system blue (accent) only —
/// no rainbow badges or neon green bars. Warning colors appear only on real pressure/high load.
private enum ControlCenterPalette {
    static let accentBlue = Color(nsColor: .systemBlue)
    static let textPrimary = Color.white
    static let textSecondary = Color.white.opacity(0.74)
    static let textTertiary = Color.white.opacity(0.58)
    static let track = Color.white.opacity(0.24)
    static let barNormal = Color.white
    static let warning = Color(nsColor: .systemYellow)
    static let critical = Color(nsColor: .systemRed)
}

/// Native macOS 26+ `NSGlassEffectView` using Apple's Control Center glass variant (`_variant = 9`)
/// when available, degrading cleanly to public glass and macOS 13–25 `NSVisualEffectView`.
private struct ControlCenterGlass: NSViewRepresentable {
    /// Fixed continuous corner radius; `nil` renders a dynamic Capsule (`height / 2`).
    let cornerRadius: CGFloat?
    let interactive: Bool

    func makeNSView(context: Context) -> NSView {
        if #available(macOS 26.0, *) {
            return ControlCenterGlassNSView(fixedRadius: cornerRadius, interactive: interactive)
        }
        return FallbackGlassNSView(fixedRadius: cornerRadius)
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        if #available(macOS 26.0, *), let view = nsView as? ControlCenterGlassNSView {
            view.fixedRadius = cornerRadius
            view.applyRadius()
        } else if let view = nsView as? FallbackGlassNSView {
            view.fixedRadius = cornerRadius
            view.applyRadius()
        }
    }
}

@available(macOS 26.0, *)
private final class ControlCenterGlassNSView: NSGlassEffectView {
    private static let backdropGroup = "MiniTrayControlCenter"
    private static let isMacOS26 = ProcessInfo.processInfo.operatingSystemVersion.majorVersion == 26

    var fixedRadius: CGFloat?
    private let interactive: Bool

    init(fixedRadius: CGFloat?, interactive: Bool) {
        self.fixedRadius = fixedRadius
        self.interactive = interactive
        super.init(frame: .zero)
        // Set initial cornerRadius immediately so the very first frame never draws a square backdrop.
        cornerRadius = fixedRadius ?? 14
        applyControlCenterParameters()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil else { return }
        applyControlCenterParameters()
        applyRadius()
    }

    override func layout() {
        super.layout()
        applyRadius()
    }

    func applyRadius() {
        let target = fixedRadius ?? max(bounds.height / 2, 1)
        if abs(cornerRadius - target) > 0.1 {
            cornerRadius = target
        }
    }

    /// Configures `NSGlassEffectView` with the same filter parameters as Apple's `_Glass.controlCenter`
    /// on macOS 27 (and calibrated 35% black tint on macOS 26 so white pages stay #BDBDBD silver):
    /// - `style = .regular`, `_variant = 9` (Control Center blur & specular rim)
    /// - `_adaptiveAppearance = 0` (automatic), `_scrimState = 0`, `_subduedState = 0`
    /// - `_useReducedShadowRadius = true` (clean tight shadow without rectangular clipping)
    /// - `_contentLensing = 0` + shared `_backdropGroupName` (never refracts sibling bars/borders inside cards)
    private func applyControlCenterParameters() {
        style = .regular
        tintColor = Self.isMacOS26 ? NSColor(calibratedWhite: 0, alpha: 0.35) : nil

        let options: [(String, Any)] = [
            ("_variant", 9),
            ("_scrimState", 0),
            ("_subduedState", 0),
            ("_adaptiveAppearance", 0),
            ("_useReducedShadowRadius", true),
            ("_contentLensing", 0),
            ("_backdropGroupName", Self.backdropGroup),
        ]
        for (key, value) in options {
            let selector = NSSelectorFromString("set\(key):")
            if responds(to: selector) {
                setValue(value, forKey: key)
            }
        }
        if interactive {
            let interactiveSelector = NSSelectorFromString("setEffectIsInteractive:")
            if responds(to: interactiveSelector) {
                setValue(true, forKey: "effectIsInteractive")
            }
        }
    }
}

private final class FallbackGlassNSView: NSVisualEffectView {
    var fixedRadius: CGFloat?

    init(fixedRadius: CGFloat?) {
        self.fixedRadius = fixedRadius
        super.init(frame: .zero)
        material = .hudWindow
        blendingMode = .behindWindow
        state = .active
        wantsLayer = true
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        layer?.borderWidth = 0.75
        layer?.borderColor = NSColor.white.withAlphaComponent(0.18).cgColor
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        applyRadius()
    }

    func applyRadius() {
        layer?.cornerRadius = fixedRadius ?? (bounds.height / 2)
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

// MARK: - Shared Control Center Components

/// Circular icon badge matching macOS Control Center:
/// - `.active`: solid white circle with macOS system blue icon (like Wi-Fi, Bluetooth, AirDrop).
/// - `.neutral`: translucent white circle with pure white icon (like Focus, AirPlay).
private struct ControlIconBadge: View {
    enum Style { case active, neutral }

    let symbol: String
    let size: CGFloat
    var style: Style = .active

    var body: some View {
        Circle()
            .fill(style == .active ? Color.white : Color.white.opacity(0.22))
            .frame(width: size, height: size)
            .overlay {
                Image(systemName: symbol)
                    .font(.system(size: size * 0.48, weight: .semibold))
                    .foregroundStyle(style == .active ? ControlCenterPalette.accentBlue : Color.white)
            }
            .accessibilityHidden(true)
    }
}

private struct Tile<Content: View>: View {
    let title: String
    let symbol: String
    var badgeStyle: ControlIconBadge.Style = .active
    var trailing: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                ControlIconBadge(symbol: symbol, size: 28, style: badgeStyle)
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(ControlCenterPalette.textPrimary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if let trailing {
                    Text(trailing)
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(ControlCenterPalette.textSecondary)
                        .lineLimit(1)
                }
            }
            content
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 11)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background { ControlCenterGlass(cornerRadius: 26, interactive: false) }
    }
}

private struct BigValue: View {
    let value: String
    var unit: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(value)
                .font(.system(size: 19, weight: .semibold).monospacedDigit())
                .foregroundStyle(ControlCenterPalette.textPrimary)
                .modifier(NumericTextModifier())
            if let unit {
                Text(unit)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(ControlCenterPalette.textSecondary)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
    }
}

/// Control Center-style pill bar (white fill on translucent white track, like Display & Sound sliders).
private struct UsageBar: View {
    let fraction: Double
    let color: Color

    var body: some View {
        GeometryReader { geometry in
            let clamped = min(max(fraction, 0), 1)
            ZStack(alignment: .leading) {
                Capsule().fill(ControlCenterPalette.track)
                Capsule()
                    .fill(color)
                    .frame(width: max(clamped > 0 ? 6 : 0, geometry.size.width * clamped))
            }
        }
        .frame(height: 6)
    }
}

/// Smooth full-width quadratic sparkline in pure white + soft translucent blue/white (no rainbow colors).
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
                .stroke(Color.white.opacity(0.14), style: StrokeStyle(lineWidth: 0.5, dash: [2, 3]))

                if upPts.count > 1 {
                    smoothCurve(upPts)
                        .stroke(Color.white.opacity(0.45), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
                }

                if downPts.count > 1 {
                    filledCurve(downPts, height: size.height)
                        .fill(
                            LinearGradient(
                                colors: [Color.white.opacity(0.24), Color.white.opacity(0.0)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                    smoothCurve(downPts)
                        .stroke(Color.white, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                    if let last = downPts.last {
                        Circle()
                            .fill(Color.white)
                            .frame(width: 4.5, height: 4.5)
                            .position(last)
                    }
                }
            }
        }
        .frame(height: 26)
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
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                ControlIconBadge(symbol: "wifi", size: 34, style: .active)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(ControlCenterPalette.textPrimary)
                    Text(today ?? " ")
                        .font(.system(size: 11, weight: .regular).monospacedDigit())
                        .foregroundStyle(ControlCenterPalette.textSecondary)
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 1) {
                    HStack(spacing: 3) {
                        Image(systemName: "arrow.down")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(ControlCenterPalette.textPrimary)
                        Text(network.map { Format.rate($0.downBytesPerSecond, compact: false) } ?? Format.placeholder)
                            .font(.system(size: 13.5, weight: .semibold).monospacedDigit())
                            .foregroundStyle(ControlCenterPalette.textPrimary)
                            .modifier(NumericTextModifier())
                    }
                    HStack(spacing: 3) {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(ControlCenterPalette.textSecondary)
                        Text(network.map { Format.rate($0.upBytesPerSecond, compact: false) } ?? Format.placeholder)
                            .font(.system(size: 11.5, weight: .medium).monospacedDigit())
                            .foregroundStyle(ControlCenterPalette.textSecondary)
                            .modifier(NumericTextModifier())
                    }
                }
            }
            NetworkSparkline(down: snapshot.downHistory, up: snapshot.upHistory)
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 11)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background { ControlCenterGlass(cornerRadius: 26, interactive: false) }
    }
}

private struct CPUTile: View {
    let sample: CPUSample?

    var body: some View {
        Tile(title: L("CPU"), symbol: "cpu", badgeStyle: .active) {
            BigValue(value: sample.map { Format.percent($0.usage) } ?? Format.placeholder)
            UsageBar(fraction: sample?.usage ?? 0, color: loadColor(sample?.usage ?? 0))
            Text(cores)
                .font(.system(size: 10.5))
                .foregroundStyle(ControlCenterPalette.textSecondary)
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
    let sample: MemorySample?

    var body: some View {
        Tile(title: L("Memory"), symbol: "memorychip", badgeStyle: .active) {
            BigValue(value: sample.map { Format.memory($0.usedBytes) } ?? Format.placeholder,
                     unit: sample.map { "/ \(Format.memory($0.totalBytes))" })
            UsageBar(fraction: fraction, color: pressureColor)
            HStack(spacing: 4) {
                Circle().fill(pressureDotColor).frame(width: 5.5, height: 5.5)
                Text(statusText)
                    .font(.system(size: 10.5))
                    .foregroundStyle(ControlCenterPalette.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Text(breakdownText ?? " ")
                .font(.system(size: 9.5).monospacedDigit())
                .foregroundStyle(ControlCenterPalette.textTertiary)
                .lineLimit(1)
                .minimumScaleFactor(0.62)
        }
        .help(tooltipText)
    }

    private var fraction: Double {
        guard let sample, sample.totalBytes > 0 else { return 0 }
        return Double(sample.usedBytes) / Double(sample.totalBytes)
    }

    private var pressureColor: Color {
        switch sample?.pressure ?? .normal {
        case .normal: return ControlCenterPalette.barNormal
        case .warning: return ControlCenterPalette.warning
        case .critical: return ControlCenterPalette.critical
        }
    }

    private var pressureDotColor: Color {
        switch sample?.pressure ?? .normal {
        case .normal: return ControlCenterPalette.accentBlue
        case .warning: return ControlCenterPalette.warning
        case .critical: return ControlCenterPalette.critical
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
        Tile(title: L("Disk"), symbol: "internaldrive", badgeStyle: .active) {
            BigValue(value: sample.map { Format.bytes($0.freeBytes, binary: false) } ?? Format.placeholder, unit: L("free"))
            Text(sample.map { "R \(Format.rate($0.readBytesPerSecond, compact: false)) · W \(Format.rate($0.writeBytesPerSecond, compact: false))" } ?? " ")
                .font(.system(size: 10.5).monospacedDigit())
                .foregroundStyle(ControlCenterPalette.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
    }
}

private struct BatteryTile: View {
    let sample: BatterySample?

    var body: some View {
        Tile(title: L("Battery"), symbol: symbolName, badgeStyle: .active) {
            BigValue(value: sample.map { "\($0.percent)%" } ?? Format.placeholder)
            Text(status)
                .font(.system(size: 10.5))
                .foregroundStyle(ControlCenterPalette.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(health)
                .font(.system(size: 10.5).monospacedDigit())
                .foregroundStyle(ControlCenterPalette.textTertiary)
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
        Tile(title: L("Top apps"), symbol: "square.stack.3d.up.fill", badgeStyle: .neutral) {
            VStack(alignment: .leading, spacing: 4) {
                if apps.isEmpty {
                    ForEach(0..<5, id: \.self) { index in
                        if index > 0 {
                            Divider().overlay(Color.white.opacity(0.16))
                        }
                        HStack {
                            Text(index == 0 ? Format.placeholder : " ")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(ControlCenterPalette.textSecondary)
                            Spacer()
                        }
                    }
                } else {
                    ForEach(Array(apps.enumerated()), id: \.element.name) { index, app in
                        if index > 0 {
                            Divider().overlay(Color.white.opacity(0.16))
                        }
                        HStack(spacing: 6) {
                            Text(app.name)
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(ControlCenterPalette.textPrimary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer(minLength: 6)
                            Text(Format.memory(app.memoryBytes))
                                .font(.system(size: 11).monospacedDigit())
                                .foregroundStyle(ControlCenterPalette.textSecondary)
                            Text(cpuText(app.cpuPercent))
                                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                                .foregroundStyle(ControlCenterPalette.textPrimary.opacity(0.92))
                                .frame(width: 42, alignment: .trailing)
                        }
                    }
                }
            }
            .padding(.top, 1)
        }
    }

    private func cpuText(_ percent: Double) -> String {
        percent < 10 ? String(format: "%.1f%%", percent) : "\(Int(percent.rounded()))%"
    }
}

private func loadColor(_ usage: Double) -> Color {
    if usage < 0.80 { return ControlCenterPalette.barNormal }
    if usage < 0.92 { return ControlCenterPalette.warning }
    return ControlCenterPalette.critical
}
