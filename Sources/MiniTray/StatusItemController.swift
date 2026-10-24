import AppKit
import MiniTrayCore

/// The single menu bar item that shows every enabled metric.
final class StatusItemController: NSObject {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let store: SettingsStore
    private let onClick: (NSStatusBarButton) -> Void
    private var lastSegments: [TraySegment]?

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
        }
    }

    /// Redraws only when what the tray shows actually changed.
    func update(snapshot: MetricsSnapshot) {
        let segments = TrayLayout.segments(settings: store.settings, snapshot: snapshot)
        guard segments != lastSegments else { return }
        lastSegments = segments
        item.button?.image = TrayRenderer.image(for: segments)
    }

    @objc private func clicked(_ sender: NSStatusBarButton) {
        onClick(sender)
    }
}
