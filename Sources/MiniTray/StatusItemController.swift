import AppKit
import MiniTrayCore
import MiniTraySystem

/// The single menu bar item that shows every enabled metric.
final class StatusItemController: NSObject {
    /// AppKit already adds 8 pt left and right padding outside `item.length`, so matching
    /// `ceil(image.size.width)` gives standard native menu bar spacing without extra right-side gap.
    private static let horizontalPadding: CGFloat = 0

    private let item: NSStatusItem
    private let store: SettingsStore
    private let onClick: (NSStatusBarButton) -> Void
    private let hasBattery: Bool
    private let hasTemperature: Bool

    private var lastSegments: [TraySegment]?
    private var lastSnapshot = MetricsSnapshot.empty
    private var lastLength: CGFloat = 0
    private var isHighlighted = false
    private var screenObserver: NSObjectProtocol?

    var button: NSStatusBarButton? { item.button }

    init(store: SettingsStore, onClick: @escaping (NSStatusBarButton) -> Void) {
        self.store = store
        self.onClick = onClick

        // Probe optional sensors once at startup so battery/temperature reserve their exact
        // menu bar width from frame 0 and never jump wider 2 seconds later.
        let initialBattery = BatteryReader().sample()
        let initialTemp = TemperatureReader().celsius()
        self.hasBattery = initialBattery != nil
        self.hasTemperature = initialTemp != nil
        var seed = MetricsSnapshot.empty
        seed.battery = initialBattery
        seed.temperatureCelsius = initialTemp
        self.lastSnapshot = seed

        let initialSegments = TrayLayout.segments(
            settings: store.settings,
            snapshot: seed,
            hasBattery: hasBattery,
            hasTemperature: hasTemperature
        )
        let initialImage = TrayRenderer.image(
            for: initialSegments,
            scale: Self.maxBackingScale()
        )
        let initialLength = ceil(initialImage.size.width) + Self.horizontalPadding
        self.item = NSStatusBar.system.statusItem(withLength: initialLength)
        self.lastLength = initialLength
        super.init()

        item.autosaveName = "MiniTray"
        if let button = item.button {
            button.title = ""
            button.imagePosition = .imageOnly
            button.imageScaling = .scaleNone
            button.target = self
            button.action = #selector(clicked(_:))
            button.setAccessibilityLabel("MiniTray")
        }
        // Note: Do NOT KVO-observe `button.effectiveAppearance`. On dual-display Macs, AppKit's
        // `-[NSStatusItem _redrawReplicantSnapshot:sourceView:]` temporarily mutates the button's
        // appearance for the secondary screen; re-assigning `button.image` from that callback
        // triggers an infinite replicant-redraw CPU loop. Because `TrayRenderer.image` is always a
        // template mask (`isTemplate = true`), AppKit re-tints it automatically on every display.
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.refreshAppearance()
        }
        render(snapshot: lastSnapshot, force: true)
    }

    deinit {
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
    }

    /// Redraws only when what the tray shows actually changed.
    func update(snapshot: MetricsSnapshot) {
        var merged = snapshot
        // Preserve last known battery/temperature across transient nil reads so the status item
        // never collapses and re-expands in macOS 26/27 MenuBarAgent.
        if merged.battery == nil { merged.battery = lastSnapshot.battery }
        if merged.temperatureCelsius == nil { merged.temperatureCelsius = lastSnapshot.temperatureCelsius }
        lastSnapshot = merged
        render(snapshot: merged, force: false)
    }

    /// Forces the status bar button to redraw at the current display scale and theme.
    func refreshAppearance() {
        render(snapshot: lastSnapshot, force: true)
    }

    /// Shows or hides the native menu bar selection capsule while the panel is open,
    /// matching Apple's Control Center menu bar item highlight behavior.
    func setHighlighted(_ highlighted: Bool) {
        isHighlighted = highlighted
        item.button?.highlight(highlighted)
        if highlighted {
            // Re-assert after the current mouse-up tracking cycle finishes so AppKit does not clear it.
            DispatchQueue.main.async { [weak self] in
                guard let self, self.isHighlighted else { return }
                self.item.button?.highlight(true)
            }
        }
    }

    private func render(snapshot: MetricsSnapshot, force: Bool) {
        let segments = TrayLayout.segments(
            settings: store.settings,
            snapshot: snapshot,
            hasBattery: hasBattery,
            hasTemperature: hasTemperature
        )
        guard force || segments != lastSegments else { return }
        lastSegments = segments
        guard let button = item.button else { return }

        let image = TrayRenderer.image(for: segments, scale: Self.maxBackingScale())
        let targetLength = ceil(image.size.width) + Self.horizontalPadding
        let lengthChanged = abs(targetLength - lastLength) > 0.5

        if lengthChanged && targetLength > lastLength {
            // Widen the MenuBarAgent slot BEFORE installing a wider image so it never draws over neighbors.
            item.length = targetLength
            lastLength = targetLength
        }
        button.image = image
        if lengthChanged && targetLength < lastLength {
            item.length = targetLength
            lastLength = targetLength
        }
        if isHighlighted {
            button.highlight(true)
        }
        button.needsDisplay = true
    }

    private static func maxBackingScale() -> CGFloat {
        max(NSScreen.screens.map(\.backingScaleFactor).max() ?? 2, 1)
    }

    @objc private func clicked(_ sender: NSStatusBarButton) {
        onClick(sender)
    }
}
