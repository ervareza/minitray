import AppKit
import MiniTrayCore

/// The single menu bar item that shows every enabled metric.
final class StatusItemController: NSObject {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let store: SettingsStore
    private let onClick: (NSStatusBarButton) -> Void
    var onAppearanceChange: (() -> Void)?
    private var lastSegments: [TraySegment]?
    private var lastSnapshot = MetricsSnapshot.empty
    private var appearanceObservation: NSKeyValueObservation?
    private var screenObserver: NSObjectProtocol?

    var button: NSStatusBarButton? { item.button }

    init(store: SettingsStore, onClick: @escaping (NSStatusBarButton) -> Void) {
        self.store = store
        self.onClick = onClick
        super.init()
        item.autosaveName = "MiniTray"
        if let button = item.button {
            button.imagePosition = .imageOnly
            button.target = self
            button.action = #selector(clicked(_:))
            button.setAccessibilityLabel("MiniTray")
            appearanceObservation = button.observe(\.effectiveAppearance, options: [.new]) { [weak self] _, _ in
                DispatchQueue.main.async {
                    self?.refreshAppearance()
                    self?.onAppearanceChange?()
                }
            }
        }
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
        appearanceObservation?.invalidate()
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
    }

    /// Redraws only when what the tray shows actually changed.
    func update(snapshot: MetricsSnapshot) {
        lastSnapshot = snapshot
        render(snapshot: snapshot, force: false)
    }

    /// Forces the status bar button to re-tint its template image immediately on theme, wallpaper,
    /// Liquid Glass, or display scale changes without waiting for the user to click the item.
    func refreshAppearance() {
        render(snapshot: lastSnapshot, force: true)
    }

    private func render(snapshot: MetricsSnapshot, force: Bool) {
        let segments = TrayLayout.segments(settings: store.settings, snapshot: snapshot)
        guard force || segments != lastSegments else { return }
        lastSegments = segments
        guard let button = item.button else { return }
        let image = TrayRenderer.image(for: segments, scale: button.window?.backingScaleFactor)
        if force {
            button.image = nil
        }
        button.image = image
        button.needsLayout = true
        button.needsDisplay = true
    }

    @objc private func clicked(_ sender: NSStatusBarButton) {
        onClick(sender)
    }
}
